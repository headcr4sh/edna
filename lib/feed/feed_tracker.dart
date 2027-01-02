import 'package:edna/chat/chat_model.dart' show cleanCommanderName;
import 'package:edna/commander/ranks.dart' show RankKind;
import 'package:edna/feed/feed_model.dart';
import 'package:edna/station/landing_pad.dart' show landingPadPosition;
import 'package:edna/missions/mission_model.dart' show Mission, MissionState;
import 'package:edna/powerplay/faction_watch.dart' show FactionChange;

/// Turns the journal - and the flags of Status.json, and the missions running
/// out - into the entries of the feed: the visual counterpart of what EDDI
/// says out loud. Keeps the newest [capacity] entries.
class FeedTracker {
  FeedTracker({this.capacity = 200});

  final int capacity;

  final List<FeedEntry> _entries = [];
  int _nextId = 1;

  /// Kinds which repeat quickly (`UnderAttack`, heat): the last time of each,
  /// so that a fight is one entry, not fifty.
  final Map<String, DateTime> _lastOf = {};
  static const Duration repeatGap = Duration(seconds: 30);

  double? _fuelCapacity;
  ({int? address, String? name})? _announcedSurvey;
  bool _inDanger = false, _interdicting = false, _lowFuel = false;
  final Set<int> _expiryWarned = {};
  final Map<int, int> _goalTiers = {};

  /// The entries, oldest first.
  List<FeedEntry> get entries => List.unmodifiable(_entries);

  void clear() {
    _entries.clear();
    _lastOf.clear();
    _fuelCapacity = null;
    _announcedSurvey = null;
    _inDanger = _interdicting = _lowFuel = false;
    _expiryWarned.clear();
    _goalTiers.clear();
    // The ids go on: a client compares them with the last it saw.
  }

  Map<String, Object?> toJson() => {
    'entries': [
      for (final e in _entries)
        // A conversion ends with the app.
        e.isConvertingScreenshot
            ? {
                ...e.toJson(),
                'args': {...e.args}..remove('converting'),
              }
            : e.toJson(),
    ],
    'nextId': _nextId,
    'lastOf': {
      for (final e in _lastOf.entries) e.key: e.value.toIso8601String(),
    },
    'fuelCapacity': ?_fuelCapacity,
    if (_announcedSurvey case final survey?)
      'survey': {'address': ?survey.address, 'name': ?survey.name},
    'expiryWarned': [..._expiryWarned],
    'goalTiers': {for (final e in _goalTiers.entries) '${e.key}': e.value},
    'warned': {
      'danger': _inDanger,
      'interdiction': _interdicting,
      'lowFuel': _lowFuel,
    },
  };

  /// Goes on from [toJson].
  void restore(final Object? json) {
    clear();
    final saved = json! as Map;
    _entries.addAll(FeedEntry.listFromJson(saved['entries']));
    final next = saved['nextId'] as int;
    if (next > _nextId) _nextId = next;
    for (final e in (saved['lastOf'] as Map).entries) {
      _lastOf['${e.key}'] = DateTime.parse('${e.value}');
    }
    _fuelCapacity = (saved['fuelCapacity'] as num?)?.toDouble();
    if (saved['survey'] case final Map<Object?, Object?> survey) {
      _announcedSurvey = (
        address: survey['address'] as int?,
        name: survey['name'] as String?,
      );
    }
    _expiryWarned.addAll((saved['expiryWarned'] as List).cast());
    for (final e in (saved['goalTiers'] as Map).entries) {
      _goalTiers[int.parse('${e.key}')] = e.value as int;
    }
    final warned = saved['warned'] as Map;
    _inDanger = warned['danger'] as bool;
    _interdicting = warned['interdiction'] as bool;
    _lowFuel = warned['lowFuel'] as bool;
  }

  /// Takes the journal event [json] into account; returns whether an entry
  /// was added.
  bool apply(
    final Map<String, dynamic> json, {
    final bool replayed = false,
    final bool convertingScreenshot = false,
  }) {
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    String? s(final String key) {
      final v = json['${key}_Localised'] ?? json[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    int? n(final String key) =>
        json[key] is num ? (json[key] as num).toInt() : null;

    bool add(
      final String kind,
      final FeedCategory category,
      final FeedSeverity severity, [
      final Map<String, Object?> args = const {},
    ]) => _add(at, kind, category, severity, args);

    switch (json['event']) {
      case 'Loadout':
        final fuel = json['FuelCapacity'];
        if (fuel is Map && fuel['Main'] is num) {
          _fuelCapacity = (fuel['Main'] as num).toDouble();
        }
        return false;
      case 'Interdicted':
        return add(
          json['Submitted'] == true ? 'submitted' : 'interdicted',
          FeedCategory.combat,
          FeedSeverity.danger,
          {
            'by': ?s('Interdictor'),
            if (json['IsPlayer'] == true) 'player': true,
          },
        );
      case 'UnderAttack':
        if (_repeats('UnderAttack', at)) return false;
        return add('underAttack', FeedCategory.combat, FeedSeverity.danger, {
          'target': ?s('Target'),
        });
      case 'HullDamage':
        if (json['PlayerPilot'] == false || json['Fighter'] == true) {
          return false;
        }
        final health = json['Health'];
        if (health is! num) return false;
        final percent = (health * 100).round();
        return add(
          'hull',
          FeedCategory.ship,
          percent < 30 ? FeedSeverity.danger : FeedSeverity.warning,
          {'percent': percent},
        );
      case 'ShieldState':
        return json['ShieldsUp'] == true
            ? add('shieldsUp', FeedCategory.ship, FeedSeverity.success)
            : add('shieldsDown', FeedCategory.ship, FeedSeverity.danger);
      case 'HeatWarning':
        if (_repeats('HeatWarning', at)) return false;
        return add('heatWarning', FeedCategory.ship, FeedSeverity.warning);
      case 'HeatDamage':
        if (_repeats('HeatDamage', at)) return false;
        return add('heatDamage', FeedCategory.ship, FeedSeverity.danger);
      case 'CockpitBreached':
        return add('cockpitBreached', FeedCategory.ship, FeedSeverity.danger);
      case 'Died':
        final killers = json['Killers'];
        final killer =
            s('KillerName') ??
            (killers is List && killers.isNotEmpty && killers.first is Map
                ? (killers.first as Map)['Name'] as String?
                : null);
        return add('died', FeedCategory.ship, FeedSeverity.danger, {
          'killer': ?killer,
        });
      case 'FuelScoop':
        final total = json['Total'];
        final capacity = _fuelCapacity;
        if (total is! num || capacity == null || total < capacity - 0.05) {
          return false;
        }
        return add('fuelFull', FeedCategory.ship, FeedSeverity.success);
      case 'DockingGranted':
        final pad = n('LandingPad');
        final where = pad == null
            ? null
            : landingPadPosition(s('StationType'), pad);
        return add(
          'dockingGranted',
          FeedCategory.docking,
          FeedSeverity.success,
          {
            'station': ?s('StationName'),
            'pad': ?pad,
            'clock': ?where?.clock,
            'distance': ?where?.distance.name,
          },
        );
      case 'DockingDenied':
        return add(
          'dockingDenied',
          FeedCategory.docking,
          FeedSeverity.warning,
          {'station': ?s('StationName'), 'reason': ?s('Reason')},
        );
      case 'DockingTimeout':
        return add(
          'dockingTimeout',
          FeedCategory.docking,
          FeedSeverity.warning,
          {'station': ?s('StationName')},
        );
      case 'MissionAccepted':
        return add(
          'missionAccepted',
          FeedCategory.missions,
          FeedSeverity.info,
          {'title': ?s('LocalisedName') ?? s('Name'), 'reward': ?n('Reward')},
        );
      case 'MissionCompleted':
        _expiryWarned.remove(n('MissionID'));
        return add(
          'missionCompleted',
          FeedCategory.missions,
          FeedSeverity.success,
          {'title': ?s('LocalisedName') ?? s('Name'), 'reward': ?n('Reward')},
        );
      case 'MissionFailed':
        return add(
          'missionFailed',
          FeedCategory.missions,
          FeedSeverity.warning,
          {'title': ?s('LocalisedName') ?? s('Name')},
        );
      case 'MissionRedirected':
        return add(
          'missionRedirected',
          FeedCategory.missions,
          FeedSeverity.info,
          {
            'station': ?s('NewDestinationStation'),
            'system': ?s('NewDestinationSystem'),
          },
        );
      case 'Bounty':
        return add('bounty', FeedCategory.combat, FeedSeverity.success, {
          'target': ?s('Target') ?? s('PilotName'),
          'reward': ?n('TotalReward') ?? n('Reward'),
        });
      case 'CommitCrime':
        return add('crime', FeedCategory.crime, FeedSeverity.warning, {
          'crime': ?s('CrimeType'),
          'fine': ?n('Fine') ?? _jurisdictionSum(json, 'Fine'),
          'bounty': ?n('Bounty') ?? _jurisdictionSum(json, 'Bounty'),
        });
      case 'RedeemVoucher':
        return add('redeemed', FeedCategory.crime, FeedSeverity.success, {
          'type': ?s('Type'),
          'reward': ?n('Amount'),
        });
      case 'PayFines' || 'PayLegacyFines':
        return add('finesPaid', FeedCategory.crime, FeedSeverity.info, {
          'reward': ?n('Amount'),
        });
      case 'PayBounties':
        return add('bountiesPaid', FeedCategory.crime, FeedSeverity.info, {
          'reward': ?n('Amount'),
        });
      case 'CrimeBountyPayoff':
        final paid =
            (_jurisdictionSum(json, 'Bounty') ?? 0) +
            (_jurisdictionSum(json, 'Fine') ?? 0);
        return add('bountiesPaid', FeedCategory.crime, FeedSeverity.info, {
          if (paid > 0) 'reward': paid,
        });
      case 'Promotion':
        var added = false;
        for (final e in json.entries) {
          final kind = RankKind.fromJournalKey(e.key);
          if (kind == null || e.value is! num) continue;
          final rank = kind.nameOf((e.value as num).toInt());
          if (rank == null) continue;
          added =
              add('promotion', FeedCategory.commander, FeedSeverity.success, {
                'discipline': kind.journalKey,
                'rank': rank,
              }) ||
              added;
        }
        return added;
      case 'EngineerProgress':
        // The list at startup is the state, not news.
        if (json['Engineers'] != null) return false;
        return add('engineer', FeedCategory.commander, FeedSeverity.info, {
          'engineer': ?s('Engineer'),
          'progress': ?s('Progress'),
          'rank': ?n('Rank'),
        });
      case 'Location' || 'FSDJump' || 'CarrierJump':
        final address = n('SystemAddress');
        final name = s('StarSystem');
        if ((address != null || name != null) &&
            !_announcedHere(address, name)) {
          _announcedSurvey = null;
        }
        return false;
      case 'FSSAllBodiesFound':
        // The game can repeat this after individual scans in the same visit.
        final address = n('SystemAddress');
        final name = s('SystemName');
        if (_announcedHere(address, name)) return false;
        _announcedSurvey = (address: address, name: name);
        return add(
          'allBodiesFound',
          FeedCategory.exploration,
          FeedSeverity.success,
          {'system': ?name, 'count': ?n('Count')},
        );
      case 'SAAScanComplete':
        final probes = n('ProbesUsed'), target = n('EfficiencyTarget');
        return add('mapped', FeedCategory.exploration, FeedSeverity.success, {
          'body': ?s('BodyName'),
          'probes': ?probes,
          if (probes != null && target != null && probes <= target)
            'efficient': true,
        });
      case 'Screenshot' when !replayed:
        return add('screenshot', FeedCategory.camera, FeedSeverity.success, {
          'location': ?s('Body') ?? s('System'),
          if (convertingScreenshot) 'converting': true,
        });
      case 'ReceiveText':
        if (json['Channel'] != 'player') return false;
        return add('directMessage', FeedCategory.comms, FeedSeverity.info, {
          'from': ?(s('From') == null
              ? null
              : cleanCommanderName(json['From'] as String)),
          'text': ?s('Message'),
        });
      case 'ProspectedAsteroid':
        final motherlode =
            s('MotherlodeMaterial_Localised') ?? s('MotherlodeMaterial');
        if (motherlode == null) return false;
        return add('motherlode', FeedCategory.mining, FeedSeverity.success, {
          'material': motherlode,
          'content': ?s('Content_Localised'),
        });
      case 'CarrierJumpRequest':
        return add('carrierJump', FeedCategory.carrier, FeedSeverity.info, {
          'system': ?s('SystemName'),
          'body': ?s('Body'),
          'departure': ?s('DepartureTime'),
        });
      case 'CommunityGoal':
        final goals = json['CurrentGoals'];
        if (goals is! List) return false;
        var added = false;
        for (final g in goals) {
          if (g is! Map || g['CGID'] is! num) continue;
          final id = (g['CGID'] as num).toInt();
          final tier = _tierOf(g['TierReached']);
          final before = _goalTiers[id];
          if (tier == null) continue;
          _goalTiers[id] = tier;
          if (before == null || tier <= before) continue;
          added =
              add(
                'communityGoal',
                FeedCategory.commander,
                FeedSeverity.success,
                {
                  'title': ?(g['Title'] is String
                      ? g['Title'] as String
                      : null),
                  'tier': tier,
                },
              ) ||
              added;
        }
        return added;
    }
    return false;
  }

  /// The flags of Status.json: an entry when danger, an interdiction or low
  /// fuel begins. Returns whether one was added.
  bool applyStatus({
    required final bool inDanger,
    required final bool beingInterdicted,
    required final bool lowFuel,
    final DateTime? now,
  }) {
    final at = (now ?? DateTime.now()).toUtc();
    var added = false;
    if (inDanger && !_inDanger) {
      added =
          _add(
            at,
            'danger',
            FeedCategory.combat,
            FeedSeverity.danger,
            const {},
          ) ||
          added;
    }
    if (beingInterdicted && !_interdicting) {
      added =
          _add(
            at,
            'interdiction',
            FeedCategory.combat,
            FeedSeverity.danger,
            const {},
          ) ||
          added;
    }
    if (lowFuel && !_lowFuel) {
      added =
          _add(
            at,
            'lowFuel',
            FeedCategory.ship,
            FeedSeverity.warning,
            const {},
          ) ||
          added;
    }
    _inDanger = inDanger;
    _interdicting = beingInterdicted;
    _lowFuel = lowFuel;
    return added;
  }

  /// States which bring trouble to a system: their start is a warning.
  static const _troubles = {
    'Blight',
    'Bust',
    'CivilUnrest',
    'CivilWar',
    'Drought',
    'Famine',
    'InfrastructureFailure',
    'Lockdown',
    'NaturalDisaster',
    'Outbreak',
    'PirateAttack',
    'Retreat',
    'TerroristAttack',
    'War',
  };

  /// An entry for a faction whose states changed since the last visit, see
  /// `FactionWatch`.
  bool factionStateChanged(final FactionChange change) => _add(
    change.at,
    'factionState',
    FeedCategory.factions,
    change.started.any(_troubles.contains)
        ? FeedSeverity.warning
        : FeedSeverity.info,
    {
      'system': change.system,
      'faction': change.faction,
      if (change.started.isNotEmpty) 'started': change.started,
      if (change.ended.isNotEmpty) 'ended': change.ended,
    },
  );

  /// One entry per mission which has less than an hour left at [now].
  bool checkMissions(final List<Mission> missions, final DateTime now) {
    var added = false;
    for (final m in missions) {
      final left = m.remaining(now);
      if (m.state != MissionState.active ||
          m.redirected ||
          left == null ||
          left.isNegative ||
          left > const Duration(hours: 1) ||
          !_expiryWarned.add(m.id)) {
        continue;
      }
      added =
          _add(
            now.toUtc(),
            'missionExpiring',
            FeedCategory.missions,
            FeedSeverity.warning,
            {'title': m.title, 'minutes': left.inMinutes},
          ) ||
          added;
    }
    return added;
  }

  /// Complete the existing notice without adding another feed entry.
  bool finishScreenshot(int id) {
    final index = _entries.lastIndexWhere((e) => e.id == id);
    if (index < 0 || !_entries[index].isConvertingScreenshot) return false;
    final entry = _entries[index];
    _entries[index] = FeedEntry(
      id: entry.id,
      at: entry.at,
      kind: entry.kind,
      category: entry.category,
      severity: entry.severity,
      args: {...entry.args}..remove('converting'),
    );
    return true;
  }

  bool _announcedHere(int? address, String? name) {
    final last = _announcedSurvey;
    if (last == null) return false;
    if (address != null && last.address != null) return address == last.address;
    return name != null && name == last.name;
  }

  bool _repeats(final String kind, final DateTime at) {
    final last = _lastOf[kind];
    _lastOf[kind] = at;
    return last != null && at.difference(last).abs() < repeatGap;
  }

  bool _add(
    final DateTime at,
    final String kind,
    final FeedCategory category,
    final FeedSeverity severity,
    final Map<String, Object?> args,
  ) {
    _entries.add(
      FeedEntry(
        id: _nextId++,
        at: at,
        kind: kind,
        category: category,
        severity: severity,
        args: args,
      ),
    );
    if (_entries.length > capacity) _entries.removeAt(0);
    return true;
  }

  /// The sum of [key] over the `Jurisdictions` of [json] (game 4.5), `null`
  /// if none has it.
  static int? _jurisdictionSum(
    final Map<String, dynamic> json,
    final String key,
  ) {
    final list = json['Jurisdictions'];
    if (list is! List) return null;
    int? sum;
    for (final j in list) {
      if (j is Map && j[key] is num) sum = (sum ?? 0) + (j[key] as num).toInt();
    }
    return sum;
  }

  static int? _tierOf(final Object? v) {
    if (v is num) return v.toInt();
    if (v is! String) return null;
    // "Tier 3".
    return int.tryParse(RegExp(r'\d+').firstMatch(v)?.group(0) ?? '');
  }
}
