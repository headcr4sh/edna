import 'dart:convert' show jsonEncode;

import '../cargo/cargo_model.dart' show CargoTracker;
import '../player_journal/journal_game.dart' show JournalGame;
import '../player_journal/player_journal.dart'
    show
        PlayerJournalCarrierJumpEventRecord,
        PlayerJournalDockedEventRecord,
        PlayerJournalEventRecord,
        PlayerJournalFSDJumpEventRecord,
        JournalFields,
        PlayerJournalFileheaderEventRecord,
        PlayerJournalLocationEventRecord,
        PlayerJournalProgressEventRecord,
        PlayerJournalPromotionEventRecord,
        PlayerJournalRankEventRecord,
        PlayerJournalStatisticsEventRecord,
        PlayerJournalSupercruiseEntryEventRecord;
import '../materials/material_tracker.dart' show MaterialTracker;
import 'inara_api.dart' show InaraEvent;

/// Turns the journal into Inara's events, one journal event after the
/// other: some need what came before (the ranks for their progress, the
/// station the player is known to be at).
///
/// Only what E.D.N.A. reads out of the journal anyway is handed over: where the
/// commander is, where they jumped, docked and landed, how far they got and
/// what they achieved, whom they befriended or unfriended, and what they
/// have: credits (once per session, as Inara asks), ships, their loadouts
/// and the fleet, stored modules, cargo, materials, the ship locker, suit
/// loadouts, permits, the standing with engineers, powers and factions;
/// their missions, their combat and their part in community goals. Which of
/// it goes is the player's choice, see `InaraTopic`. Only of the live galaxy: nothing of a
/// beta, of the legacy game (Inara takes live data only since Update 14), of
/// an Operation or of CQC. The events and their fields follow the API
/// documentation and EDMarketConnector's Inara plugin (`plugins/inara.py`).
final class InaraJournal {
  final JournalGame _game = JournalGame();

  /// The pilot ranks, as `Rank` and `Promotion` told them, by Inara's name.
  final Map<String, int> _ranks = {};

  /// The station Inara was last told the player is docked at: docking there
  /// again - the `Docked` after a docked `Location` or a `CarrierJump`, or
  /// after undocking without leaving - is no new visit.
  int? _dockedAt;

  /// The player's own ship: its type as the journal names it, in lower case
  /// (`anaconda`), and its id; `null` until `Loadout` told them.
  String? _shipType;
  int? _shipId;

  /// Whether the player travels in a taxi (Apex shuttle), and whether that is
  /// a dropship (Vertical frontline); `null` when not known.
  bool? _taxi;
  bool? _dropship;

  /// Whether the player is crew in the ship of another commander: then the
  /// ship, its loadout and its hold are not theirs.
  bool _crew = false;

  /// The system the player is in, where a fight or a mission happens.
  String? _system;

  /// The station the player is docked at, where a ship they swap is left.
  ({String system, String station, int? market})? _station;

  /// The power the player is pledged to and their rank with it, as far as
  /// known: `PowerplayMerits` names no rank.
  String? _power;
  int? _powerRank;

  final CargoTracker _cargo = CargoTracker();
  final MaterialTracker _materials = MaterialTracker();

  /// What the last event of each kind of state carried, see [_changed].
  final Map<String, String> _last = {};

  Map<String, Object?> toJson() => {
    'game': _game.toJson(),
    'ranks': _ranks,
    'dockedAt': ?_dockedAt,
    'shipType': ?_shipType,
    'shipId': ?_shipId,
    'taxi': ?_taxi,
    'dropship': ?_dropship,
    'crew': _crew,
    'system': ?_system,
    if (_station case final at?)
      'station': {
        'system': at.system,
        'station': at.station,
        'market': ?at.market,
      },
    'power': ?_power,
    'powerRank': ?_powerRank,
    'cargo': _cargo.toJson(),
    'materials': _materials.toJson(),
    'last': _last,
  };

  void restore(final Object? json) {
    final saved = json! as Map;
    _game.restore(saved['game']);
    _ranks
      ..clear()
      ..addAll((saved['ranks'] as Map).cast());
    _dockedAt = saved['dockedAt'] as int?;
    _shipType = saved['shipType'] as String?;
    _shipId = saved['shipId'] as int?;
    _taxi = saved['taxi'] as bool?;
    _dropship = saved['dropship'] as bool?;
    _crew = saved['crew'] as bool;
    _system = saved['system'] as String?;
    _station = switch (saved['station']) {
      final Map<Object?, Object?> at => (
        system: at['system']! as String,
        station: at['station']! as String,
        market: at['market'] as int?,
      ),
      _ => null,
    };
    _power = saved['power'] as String?;
    _powerRank = saved['powerRank'] as int?;
    _cargo.restore(saved['cargo']);
    _materials.restore(saved['materials']);
    _last
      ..clear()
      ..addAll((saved['last'] as Map).cast());
  }

  /// What [record] becomes at Inara: mostly one event or none, a few at
  /// once for a jump (with the reputation of the factions there) or a
  /// ship swap (the old ship left, the new one taken).
  List<InaraEvent> eventsOf(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    if (_game.track(json)) _dockedAt = null;
    _trackCraft(record.fields, json['event']);
    final events = json['event'] == 'Friends'
        ? [?_friend(record)]
        : [?_translate(record), ..._state(record)];
    return _game.isLive ? events : const [];
  }

  /// Whether [data] differs from what the last event of [kind] carried: the
  /// game writes `Cargo`, `Loadout` and the like over and over, Inara needs
  /// to hear only of a change. What was handed over before E.D.N.A. started
  /// counts too: the replay of the journal tells it.
  bool _changed(final String kind, final Object? data) {
    final encoded = jsonEncode(data);
    if (_last[kind] == encoded) return false;
    _last[kind] = encoded;
    return true;
  }

  /// The state of the commander as Inara keeps it, see the class comment.
  List<InaraEvent> _state(final PlayerJournalEventRecord record) => [
    ..._stateOf(record),
    // The materials change with many events, a mission reward among them.
    if (_materials.apply(record.rawJson)) ?_materialsOf(record.timestamp),
  ];

  InaraEvent? _materialsOf(final DateTime at) {
    final data = <Map<String, Object?>>[
      for (final m in _materials.stacks)
        {'itemName': m.name, 'itemCount': m.count},
    ];
    if (!_changed('materials', data)) return null;
    return InaraEvent('setCommanderInventoryMaterials', data, timestamp: at);
  }

  List<InaraEvent> _stateOf(final PlayerJournalEventRecord record) {
    final f = record.fields;
    final json = record.rawJson;
    InaraEvent event(final String name, final Object? data) =>
        InaraEvent(name, data, timestamp: record.timestamp);
    switch (json['event']) {
      case 'Fileheader':
        _crew = false;
        _station = null;
        _system = null;
      case 'JoinACrew':
        _crew = true;
      case 'QuitACrew':
        _crew = false;
      case 'Docked':
        _station = _stationOf(f, docked: true);
      case 'Location' || 'CarrierJump':
        _system = f.string('StarSystem');
        _station = _stationOf(f, docked: f.boolean('Docked') == true);
        return [?_minorFactions(f, event)];
      case 'FSDJump':
        _system = f.string('StarSystem');
        _station = null;
        return [?_minorFactions(f, event)];
      case 'Undocked' || 'SupercruiseEntry':
        _station = null;
      // Credits only at the start of a session: the journal knows no crew
      // wages, and Inara asks not to fill the log of the player with every
      // change.
      case 'LoadGame':
        _crew = false;
        final credits = f.integer('Credits');
        if (credits == null) break;
        return [
          event('setCommanderCredits', <String, Object?>{
            'commanderCredits': credits,
            'commanderLoan': f.integer('Loan') ?? 0,
          }),
        ];
      case 'Reputation':
        final data = <Map<String, Object?>>[
          for (final name in const [
            'Empire',
            'Federation',
            'Independent',
            'Alliance',
          ])
            if (f.decimal(name) case final value?)
              {
                'majorfactionName': name.toLowerCase(),
                'majorfactionReputation': value / 100,
              },
        ];
        if (data.isEmpty || !_changed('reputation', data)) break;
        return [event('setCommanderReputationMajorFaction', data)];
      case 'EngineerProgress':
        final data = <Map<String, Object?>>[
          for (final e in [
            if (f.list('Engineers') case final list?) ...list else json,
          ])
            if (e is Map && e['Engineer'] is String)
              {
                'engineerName': e['Engineer'],
                if (e['Progress'] is String) 'rankStage': e['Progress'],
                if (e['Rank'] is num) 'rankValue': (e['Rank'] as num).toInt(),
              },
        ].where((final e) => e.length > 1).toList();
        if (data.isEmpty) break;
        return [
          event('setCommanderRankEngineer', data.length == 1 ? data[0] : data),
        ];
      case 'Powerplay' ||
          'PowerplayJoin' ||
          'PowerplayLeave' ||
          'PowerplayDefect' ||
          'PowerplayRank' ||
          'PowerplayMerits':
        return [?_powerplay(f, json['event'], event)];
      case 'MissionCompleted':
        final id = f.integer('MissionID');
        return [
          for (final system in f.list('PermitsAwarded') ?? const [])
            if (system is String && system.isNotEmpty)
              event('addCommanderPermit', {'starsystemName': system}),
          if (id != null)
            event('setCommanderMissionCompleted', _missionCompleted(f, id)),
        ];
      case 'MissionAccepted':
        return [?_mission(f, event)];
      case 'MissionAbandoned' || 'MissionFailed':
        final id = f.integer('MissionID');
        if (id == null) break;
        return [
          event(
            json['event'] == 'MissionFailed'
                ? 'setCommanderMissionFailed'
                : 'setCommanderMissionAbandoned',
            {'missionGameID': id},
          ),
        ];
      case 'Died' ||
          'Interdicted' ||
          'Interdiction' ||
          'EscapeInterdiction' ||
          'PVPKill':
        return [?_combat(f, json['event'], event)];
      case 'CommunityGoal':
        return [
          for (final goal in f.list('CurrentGoals') ?? const [])
            if (goal is Map &&
                goal['CGID'] is num &&
                goal['PlayerContribution'] is num)
              if (<String, Object?>{
                    'communitygoalGameID': (goal['CGID'] as num).toInt(),
                    'contribution': (goal['PlayerContribution'] as num).toInt(),
                    if (goal['PlayerPercentileBand'] is num)
                      'percentileBand': (goal['PlayerPercentileBand'] as num)
                          .toInt(),
                    if (goal['Bonus'] is num)
                      'percentileBandReward': (goal['Bonus'] as num).toInt(),
                    if (goal['PlayerInTopRank'] is bool)
                      'isTopRank': goal['PlayerInTopRank'],
                  }
                  case final data when _changed('goal ${goal['CGID']}', data))
                event('setCommanderCommunityGoalProgress', data),
        ];
      case 'SuitLoadout' || 'CreateSuitLoadout':
        final id = f.integer('LoadoutID');
        if (id == null) break;
        final data = <String, Object?>{
          'loadoutGameID': id,
          'loadoutName': ?f.string('LoadoutName'),
          'suitGameID': ?f.integer('SuitID'),
          'suitType': ?f.string('SuitName'),
          'suitMods': [
            for (final mod in f.list('SuitMods') ?? const [])
              if (mod is String) mod,
          ],
          'suitLoadout': [
            for (final m in f.list('Modules') ?? const [])
              if (m is Map) ?_suitModule(m),
          ],
        };
        if (!_changed('suit $id', data)) break;
        return [event('setCommanderSuitLoadout', data)];
      case 'RenameSuitLoadout':
        final id = f.integer('LoadoutID');
        final name = f.string('LoadoutName');
        if (id == null || name == null) break;
        return [
          event('updateCommanderSuitLoadout', {
            'loadoutGameID': id,
            'loadoutName': name,
          }),
        ];
      case 'LoadoutEquipModule':
        final id = f.integer('LoadoutID');
        final module = _suitModule(json);
        if (id == null || module == null) break;
        // The next `SuitLoadout` of it is news again.
        _last.remove('suit $id');
        return [
          event('updateCommanderSuitLoadout', <String, Object?>{
            'loadoutGameID': id,
            'loadoutName': ?f.string('LoadoutName'),
            'suitGameID': ?f.integer('SuitID'),
            'suitType': ?f.string('SuitName'),
            'suitLoadout': [module],
          }),
        ];
      case 'DeleteSuitLoadout':
        final id = f.integer('LoadoutID');
        if (id == null) break;
        _last.remove('suit $id');
        return [
          event('delCommanderSuitLoadout', {'loadoutGameID': id}),
        ];
      case 'ShipLocker':
        return _shipLocker(record, event);
      case 'StoredShips':
        return _fleet(f, event);
      case 'ShipyardTransfer':
        final type = f.string('ShipType')?.toLowerCase();
        final id = f.integer('ShipID');
        final station = _station;
        if (type == null || id == null || station == null) break;
        return [
          event('setCommanderShipTransfer', <String, Object?>{
            'shipType': type,
            'shipGameID': id,
            'starsystemName': station.system,
            'stationName': station.station,
            'marketID': ?station.market,
            'transferTime': ?f.integer('TransferTime'),
          }),
        ];
      case 'Touchdown':
        final system = f.string('StarSystem');
        final body = f.string('Body');
        final latitude = f.decimal('Latitude');
        final longitude = f.decimal('Longitude');
        // Not a ship recalled to the surface without its pilot.
        if (f.boolean('PlayerControlled') != true ||
            f.boolean('OnPlanet') == false ||
            _isFake(system) ||
            body == null) {
          break;
        }
        return [
          event('addCommanderTravelLand', <String, Object?>{
            'starsystemName': system,
            'starsystemBodyName': body,
            if (latitude != null && longitude != null)
              'starsystemBodyCoords': <num>[latitude, longitude],
            ..._craft(f.boolean('Taxi')),
          }),
        ];
      case 'DropshipDeploy':
        final system = f.string('StarSystem');
        final body = f.string('Body');
        if (_isFake(system) || body == null) break;
        return [
          event('addCommanderTravelLand', <String, Object?>{
            'starsystemName': system,
            'starsystemBodyName': body,
            'isTaxiDropship': true,
          }),
        ];
      case 'Cargo' when !_crew:
        if (!_cargo.apply(json, companion: record.companion)) break;
        final data = <Map<String, Object?>>[
          for (final item in _cargo.items) ...[
            if (item.count > item.stolen)
              {
                'itemName': item.symbol,
                'itemCount': item.count - item.stolen,
                'missionGameID': ?item.missionId,
              },
            if (item.stolen > 0)
              {
                'itemName': item.symbol,
                'itemCount': item.stolen,
                'isStolen': true,
                'missionGameID': ?item.missionId,
              },
          ],
        ];
        if (!_changed('cargo', data)) break;
        return [event('setCommanderInventoryCargo', data)];
      case 'StoredModules':
        return [?_storedModules(f, event)];
      case 'Loadout' when !_crew:
        return _ship(record, event);
      case 'ShipyardNew' || 'ShipRedeemed' when !_crew:
        final type = f.string('ShipType')?.toLowerCase();
        final id = f.integer('NewShipID');
        if (type == null || id == null) break;
        return [
          event('addCommanderShip', {'shipType': type, 'shipGameID': id}),
        ];
      case 'ShipyardBuy' || 'ShipyardSwap' when !_crew:
        final type = f.string('ShipType')?.toLowerCase();
        final id = f.integer('ShipID');
        return [
          ?_oldShip(f, event),
          if (json['event'] == 'ShipyardSwap' && type != null && id != null)
            event('setCommanderShip', <String, Object?>{
              'shipType': type,
              'shipGameID': id,
              'isCurrentShip': true,
            }),
        ];
      case 'ShipyardSell' || 'SellShipOnRebuy':
        final type = f.string('ShipType')?.toLowerCase();
        final id = f.integer('SellShipID') ?? f.integer('SellShipId');
        if (type == null || id == null) break;
        return [
          event('delCommanderShip', {'shipType': type, 'shipGameID': id}),
        ];
      case 'SetUserShipName' when !_crew:
        final type = f.string('Ship')?.toLowerCase();
        final id = f.integer('ShipID');
        if (type == null || id == null) break;
        return [
          event('setCommanderShip', <String, Object?>{
            'shipType': type,
            'shipGameID': id,
            'shipName': f.string('UserShipName') ?? '',
            'shipIdent': f.string('UserShipId') ?? '',
          }),
        ];
    }
    return const [];
  }

  /// A mission the player took, where they are docked.
  InaraEvent? _mission(
    final JournalFields f,
    final InaraEvent Function(String, Object?) event,
  ) {
    final name = f.string('Name');
    final id = f.integer('MissionID');
    if (name == null || id == null) return null;
    final json = f.json;
    final station = _station;
    return event('addCommanderMission', <String, Object?>{
      'missionName': name,
      'missionGameID': id,
      'starsystemNameOrigin': ?(station?.system ?? _system),
      'stationNameOrigin': ?station?.station,
      for (final (inara, journal) in const [
        ('missionExpiry', 'Expiry'),
        ('influenceGain', 'Influence'),
        ('reputationGain', 'Reputation'),
        ('minorfactionNameOrigin', 'Faction'),
        ('starsystemNameTarget', 'DestinationSystem'),
        ('stationNameTarget', 'DestinationStation'),
        ('minorfactionNameTarget', 'TargetFaction'),
        ('commodityName', 'Commodity'),
        ('commodityCount', 'Count'),
        ('targetName', 'Target'),
        ('targetType', 'TargetType'),
        ('killCount', 'KillCount'),
        ('passengerType', 'PassengerType'),
        ('passengerCount', 'PassengerCount'),
        ('passengerIsVIP', 'PassengerVIPs'),
        ('passengerIsWanted', 'PassengerWanted'),
      ])
        if (json[journal] case final value?
            when value is! Map && value is! List)
          inara: value,
    });
  }

  static Map<String, Object?> _missionCompleted(
    final JournalFields f,
    final int id,
  ) {
    List<Map<String, Object?>> items(final String key) => [
      for (final i in f.list(key) ?? const [])
        if (i is Map && i['Name'] is String && i['Count'] is num)
          {'itemName': i['Name'], 'itemCount': (i['Count'] as num).toInt()},
    ];
    final permits = [
      for (final system in f.list('PermitsAwarded') ?? const [])
        if (system is String && system.isNotEmpty) {'starsystemName': system},
    ];
    final commodities = items('CommodityReward');
    final materials = items('MaterialsReward');
    final effects = [
      for (final e in f.list('FactionEffects') ?? const [])
        if (e is Map && e['Faction'] is String && e['Faction'] != '')
          <String, Object?>{
            'minorfactionName': e['Faction'],
            // The strongest of the systems it was felt in.
            'influenceGain': ?_strongest([
              for (final i
                  in e['Influence'] is List ? e['Influence'] as List : const [])
                if (i is Map) i['Influence'],
            ]),
            if (e['Reputation'] is String && e['Reputation'] != '')
              'reputationGain': e['Reputation'],
          },
    ];
    return <String, Object?>{
      'missionGameID': id,
      'donationCredits': ?f.integer('Donated') ?? f.integer('Donation'),
      'rewardCredits': ?f.integer('Reward'),
      if (permits.isNotEmpty) 'rewardPermits': permits,
      if (commodities.isNotEmpty) 'rewardCommodities': commodities,
      if (materials.isNotEmpty) 'rewardMaterials': materials,
      if (effects.isNotEmpty) 'minorfactionEffects': effects,
    };
  }

  static String? _strongest(final List<Object?> gains) {
    String? best;
    for (final g in gains.whereType<String>()) {
      if (g.isNotEmpty && g.length > (best?.length ?? 0)) best = g;
    }
    return best;
  }

  /// A fight of the player, for their combat log: with the names of the
  /// other commanders or NPCs as the journal writes them. Nothing without a
  /// name (a collision, say): Inara would not log it.
  InaraEvent? _combat(
    final JournalFields f,
    final Object? kind,
    final InaraEvent Function(String, Object?) event,
  ) {
    final system = _system;
    if (_isFake(system)) return null;
    String? opponent(final String key) =>
        f.string(key) ??
        f.string('Faction') ??
        f.string('Power') ??
        ((f.boolean('IsThargoid') ?? f.boolean('isThargoid')) == true
            ? 'Thargoid'
            : null);
    switch (kind) {
      case 'Died':
        final wing = [
          for (final k in f.list('Killers') ?? const [])
            if (k is Map && k['Name'] is String && k['Name'] != '') k['Name'],
        ];
        final single = f.string('KillerName') ?? f.string('KillerShip');
        if (wing.isEmpty && single == null) return null;
        return event('addCommanderCombatDeath', <String, Object?>{
          'starsystemName': system,
          if (wing.isNotEmpty)
            'wingOpponentNames': wing
          else
            'opponentName': single,
        });
      case 'Interdicted':
        final name = opponent('Interdictor');
        if (name == null) return null;
        return event('addCommanderCombatInterdicted', <String, Object?>{
          'starsystemName': system,
          'opponentName': name,
          'isPlayer': ?f.boolean('IsPlayer'),
          'isSubmit': ?f.boolean('Submitted'),
        });
      case 'Interdiction':
        final name = opponent('Interdicted');
        if (name == null) return null;
        return event('addCommanderCombatInterdiction', <String, Object?>{
          'starsystemName': system,
          'opponentName': name,
          'isPlayer': ?f.boolean('IsPlayer'),
          'isSuccess': ?f.boolean('Success'),
        });
      case 'EscapeInterdiction':
        final name = opponent('Interdictor');
        if (name == null) return null;
        return event('addCommanderCombatInterdictionEscape', <String, Object?>{
          'starsystemName': system,
          'opponentName': name,
          'isPlayer': ?f.boolean('IsPlayer'),
        });
      // Inara logs only kills of commanders: `PVPKill`.
      case _:
        final victim = f.string('Victim');
        if (victim == null) return null;
        return event('addCommanderCombatKill', {
          'starsystemName': system,
          'opponentName': victim,
        });
    }
  }

  /// A weapon or tool in a slot of a suit loadout.
  static Map<String, Object?>? _suitModule(final Map<Object?, Object?> m) {
    if (m['SlotName'] is! String || m['ModuleName'] is! String) return null;
    return <String, Object?>{
      'slotName': m['SlotName'],
      'itemName': m['ModuleName'],
      if (m['Class'] is num) 'itemClass': (m['Class'] as num).toInt(),
      if (m['SuitModuleID'] is num) 'itemGameID': m['SuitModuleID'],
      'engineering': [
        for (final mod
            in m['WeaponMods'] is List ? m['WeaponMods'] as List : const [])
          if (mod is String) {'blueprintName': mod},
      ],
    };
  }

  static const _lockerTypes = ['Items', 'Components', 'Data', 'Consumables'];

  /// What the ship locker holds, all of it: `ShipLocker` brings it, or the
  /// `ShipLocker.json` the source attaches. Emptied first, as Inara asks,
  /// so that an empty kind is emptied at Inara too.
  List<InaraEvent> _shipLocker(
    final PlayerJournalEventRecord record,
    final InaraEvent Function(String, Object?) event,
  ) {
    final json = record.rawJson;
    final source = _lockerTypes.every((t) => json[t] is List)
        ? json
        : record.companion;
    if (source == null || !_lockerTypes.every((t) => source[t] is List)) {
      return const [];
    }
    final data = <Map<String, Object?>>[
      for (final type in _lockerTypes)
        for (final item in source[type] as List)
          if (item is Map && item['Name'] is String && item['Count'] is num)
            <String, Object?>{
              'itemName': item['Name'],
              'itemCount': (item['Count'] as num).toInt(),
              'itemType': type,
              'itemLocation': 'ShipLocker',
              if (item['MissionID'] is num) 'missionGameID': item['MissionID'],
            },
    ];
    if (!_changed('ship locker', data)) return const [];
    return [
      event('resetCommanderInventory', [
        for (final type in _lockerTypes)
          {'itemType': type, 'itemLocation': 'ShipLocker'},
      ]),
      if (data.isNotEmpty) event('setCommanderInventory', data),
    ];
  }

  /// Every ship the player has, where it is: `StoredShips` at a shipyard.
  List<InaraEvent> _fleet(
    final JournalFields f,
    final InaraEvent Function(String, Object?) event,
  ) {
    final here = (
      system: f.string('StarSystem'),
      station: f.string('StationName'),
      market: f.integer('MarketID'),
    );
    final ships = <Map<String, Object?>>[
      for (final s in f.list('ShipsHere') ?? const [])
        if (s is Map && s['ShipType'] is String && s['ShipID'] is num)
          <String, Object?>{
            'shipType': (s['ShipType'] as String).toLowerCase(),
            'shipGameID': (s['ShipID'] as num).toInt(),
            if (s['Name'] is String) 'shipName': s['Name'],
            if (s['Hot'] is bool) 'isHot': s['Hot'],
            'starsystemName': ?here.system,
            'stationName': ?here.station,
            'marketID': ?here.market,
          },
      for (final s in f.list('ShipsRemote') ?? const [])
        if (s is Map && s['ShipType'] is String && s['ShipID'] is num)
          <String, Object?>{
            'shipType': (s['ShipType'] as String).toLowerCase(),
            'shipGameID': (s['ShipID'] as num).toInt(),
            if (s['Name'] is String) 'shipName': s['Name'],
            if (s['Hot'] is bool) 'isHot': s['Hot'],
            // None while the ship is in transit.
            if (s['StarSystem'] is String) 'starsystemName': s['StarSystem'],
            if (s['ShipMarketID'] is num) 'marketID': s['ShipMarketID'],
          },
    ];
    return [
      for (final ship in ships)
        if (_changed('fleet ${ship['shipGameID']}', ship))
          event('setCommanderShip', ship),
    ];
  }

  static ({String system, String station, int? market})? _stationOf(
    final JournalFields f, {
    required final bool docked,
  }) {
    final system = f.string('StarSystem');
    final station = f.string('StationName');
    if (!docked || system == null || !_isStation(station)) return null;
    return (system: system, station: station!, market: f.integer('MarketID'));
  }

  /// The player's reputation with the factions of the system they arrived
  /// in or started in: `MyReputation`, -100 to 100.
  static InaraEvent? _minorFactions(
    final JournalFields f,
    final InaraEvent Function(String, Object?) event,
  ) {
    final data = <Map<String, Object?>>[
      for (final faction in f.list('Factions') ?? const [])
        if (faction is Map &&
            faction['Name'] is String &&
            faction['MyReputation'] is num)
          {
            'minorfactionName': faction['Name'],
            'minorfactionReputation': (faction['MyReputation'] as num) / 100,
          },
    ];
    return data.isEmpty
        ? null
        : event('setCommanderReputationMinorFaction', data);
  }

  /// The rank with the power the player is pledged to. Inara takes -1 for
  /// leaving a power; a defection needs no leaving first.
  InaraEvent? _powerplay(
    final JournalFields f,
    final Object? kind,
    final InaraEvent Function(String, Object?) event,
  ) {
    final (power, rank, merits) = switch (kind) {
      'Powerplay' => (
        f.string('Power'),
        f.integer('Rank'),
        f.integer('Merits'),
      ),
      'PowerplayJoin' => (f.string('Power'), 1, null),
      'PowerplayLeave' => (f.string('Power'), -1, null),
      'PowerplayDefect' => (f.string('ToPower'), 1, null),
      'PowerplayRank' => (f.string('Power'), f.integer('Rank'), null),
      _ => (
        f.string('Power'),
        f.string('Power') == _power ? _powerRank : null,
        f.integer('TotalMerits'),
      ),
    };
    if (power == null || rank == null) return null;
    _power = rank < 0 ? null : power;
    _powerRank = rank < 0 ? null : rank;
    return event('setCommanderRankPower', <String, Object?>{
      'powerName': power,
      'rankValue': rank,
      'meritsValue': ?merits,
    });
  }

  /// The ship the player leaves at the shipyard for a new one: stored at
  /// the station, or sold.
  InaraEvent? _oldShip(
    final JournalFields f,
    final InaraEvent Function(String, Object?) event,
  ) {
    final stored = f.integer('StoreShipID');
    final sold = f.integer('SellShipID');
    final type = (f.string('StoreOldShip') ?? f.string('SellOldShip'))
        ?.toLowerCase();
    if (type == null) return null;
    if (stored != null) {
      final station = _station;
      return event('setCommanderShip', <String, Object?>{
        'shipType': type,
        'shipGameID': stored,
        if (station != null) ...{
          'starsystemName': station.system,
          'stationName': station.station,
          'marketID': ?station.market,
        },
      });
    }
    if (sold == null) return null;
    return event('delCommanderShip', {'shipType': type, 'shipGameID': sold});
  }

  /// The player's own ship, with everything fitted to it, as `Loadout`
  /// tells: not the fighter or the SRV they sit in, see [_trackCraft].
  List<InaraEvent> _ship(
    final PlayerJournalEventRecord record,
    final InaraEvent Function(String, Object?) event,
  ) {
    final f = record.fields;
    final type = f.string('Ship')?.toLowerCase();
    final id = f.integer('ShipID');
    if (type == null || id == null || type != _shipType || id != _shipId) {
      return const [];
    }
    final ship = <String, Object?>{
      'shipType': type,
      'shipGameID': id,
      'shipName': f.string('ShipName') ?? '',
      'shipIdent': f.string('ShipIdent') ?? '',
      'isCurrentShip': true,
      'shipHullValue': ?f.integer('HullValue'),
      'shipModulesValue': ?f.integer('ModulesValue'),
      'shipRebuyCost': ?f.integer('Rebuy'),
      'shipMaxJumpRange': ?f.decimal('MaxJumpRange'),
      'shipCargoCapacity': ?f.integer('CargoCapacity'),
    };
    final loadout = <String, Object?>{
      'shipType': type,
      'shipGameID': id,
      'shipLoadout': [
        for (final m in f.list('Modules') ?? const [])
          if (m is Map && m['Slot'] is String && m['Item'] is String)
            _module(m),
      ],
    };
    return [
      if (_changed('ship:$id', ship)) event('setCommanderShip', ship),
      if (_changed('loadout:$id', loadout))
        event('setCommanderShipLoadout', loadout),
    ];
  }

  static Map<String, Object?> _module(final Map<Object?, Object?> m) {
    final engineering = m['Engineering'];
    return <String, Object?>{
      'slotName': m['Slot'],
      'itemName': m['Item'],
      if (m['Value'] is num) 'itemValue': m['Value'],
      if (m['Health'] is num) 'itemHealth': m['Health'],
      if (m['On'] is bool) 'isOn': m['On'],
      if (m['Hot'] is bool) 'isHot': m['Hot'],
      if (m['Priority'] is num) 'itemPriority': m['Priority'],
      if (m['AmmoInClip'] is num) 'itemAmmoClip': m['AmmoInClip'],
      if (m['AmmoInHopper'] is num) 'itemAmmoHopper': m['AmmoInHopper'],
      if (engineering is Map && engineering['BlueprintName'] is String)
        'engineering': <String, Object?>{
          'blueprintName': engineering['BlueprintName'],
          if (engineering['Level'] is num)
            'blueprintLevel': engineering['Level'],
          if (engineering['Quality'] is num)
            'blueprintQuality': engineering['Quality'],
          if (engineering['ExperimentalEffect'] is String)
            'experimentalEffect': engineering['ExperimentalEffect'],
          'modifiers': [
            for (final mod
                in engineering['Modifiers'] is List
                    ? engineering['Modifiers'] as List
                    : const [])
              if (mod is Map && mod['Label'] is String)
                mod['Value'] is num
                    ? <String, Object?>{
                        'name': mod['Label'],
                        'value': mod['Value'],
                        if (mod['OriginalValue'] is num)
                          'originalValue': mod['OriginalValue'],
                        if (mod['LessIsGood'] != null)
                          'lessIsGood':
                              mod['LessIsGood'] == true ||
                              mod['LessIsGood'] == 1,
                      }
                    : <String, Object?>{
                        'name': mod['Label'],
                        'value': mod['ValueStr'],
                      },
          ],
        },
    };
  }

  /// The modules the player keeps at stations, all of them: Inara replaces
  /// what it had.
  InaraEvent? _storedModules(
    final JournalFields f,
    final InaraEvent Function(String, Object?) event,
  ) {
    final items = f.list('Items');
    if (items == null) return null;
    final here = f.integer('MarketID');
    final data = <Map<String, Object?>>[
      for (final item in items)
        if (item is Map && item['Name'] is String)
          <String, Object?>{
            'itemName': item['Name'],
            if (item['BuyPrice'] is num) 'itemValue': item['BuyPrice'],
            if (item['Hot'] is bool) 'isHot': item['Hot'],
            // None while the module is in transit.
            if (item['StarSystem'] is String)
              'starsystemName': item['StarSystem'],
            if (item['MarketID'] is num) 'marketID': item['MarketID'],
            if (here != null && item['MarketID'] == here)
              'stationName': ?f.string('StationName'),
            if (item['EngineerModifications'] is String)
              'engineering': <String, Object?>{
                'blueprintName': item['EngineerModifications'],
                if (item['Level'] is num) 'blueprintLevel': item['Level'],
                if (item['Quality'] is num) 'blueprintQuality': item['Quality'],
              },
          },
    ];
    if (!_changed('stored modules', data)) return null;
    return event('setCommanderStorageModules', data);
  }

  /// A friendship made or ended in the game, for the player's friends at
  /// Inara: only `Added` and `Lost`. `addCommanderFriend` sends the other
  /// commander a friend request at Inara, so not for every `Online` (as
  /// EDMarketConnector does), nor for a request of the game still open. The
  /// journal is of the PC game: consoles write none.
  static InaraEvent? _friend(final PlayerJournalEventRecord record) {
    final name = record.fields.string('Name')?.trim();
    if (name == null || name.isEmpty) return null;
    final event = switch (record.fields.string('Status')) {
      'Added' => 'addCommanderFriend',
      'Lost' => 'delCommanderFriend',
      _ => null,
    };
    if (event == null) return null;
    return InaraEvent(event, <String, Object?>{
      'commanderName': name,
      'gamePlatform': 'pc',
    }, timestamp: record.timestamp);
  }

  /// Keeps the ship and the taxi of the player up to date.
  void _trackCraft(final JournalFields f, final Object? event) {
    switch (event) {
      case 'Fileheader':
        _shipType = _shipId = _taxi = _dropship = null;
      case 'Loadout':
        final ship = f.string('Ship')?.toLowerCase();
        // Not the fighter or the SRV the player sits in.
        if (ship == null ||
            ship.contains('fighter') ||
            ship.contains('buggy')) {
          break;
        }
        _shipType = ship;
        _shipId = f.integer('ShipID');
      case 'ShipyardSwap':
        _shipType = f.string('ShipType')?.toLowerCase();
        _shipId = f.integer('ShipID');
      case 'ShipyardNew':
        _shipType = f.string('ShipType')?.toLowerCase();
        _shipId = f.integer('NewShipID');
      case 'Embark' || 'Location' || 'FSDJump' || 'CarrierJump':
        _taxi = f.boolean('Taxi');
        if (_taxi != true && event != 'Embark') _dropship = null;
      case 'BookDropship':
        _dropship = true;
      case 'CancelDropship':
        _taxi = _dropship = false;
      case 'CancelTaxi':
        _taxi = false;
      case 'Disembark' || 'DropshipDeploy':
        _taxi = _dropship = false;
    }
  }

  /// What a journey went in - [taxi] is what its event says: the taxi, or
  /// else the player's own ship as far as known.
  Map<String, Object?> _craft(final bool? taxi) => (taxi ?? _taxi) == true
      ? _dropship == true
            ? const {'isTaxiDropship': true}
            : const {'isTaxiShuttle': true}
      : {'shipType': ?_shipType, 'shipGameID': ?_shipId};

  InaraEvent? _translate(final PlayerJournalEventRecord record) {
    switch (record) {
      case PlayerJournalFileheaderEventRecord():
        _ranks.clear();
        _dockedAt = null;
      case final PlayerJournalRankEventRecord rank:
        _ranks
          ..clear()
          ..addAll({
            'combat': rank.combat,
            'trade': rank.trade,
            'explore': rank.explore,
            'soldier': ?rank.soldier,
            'exobiologist': ?rank.exobiologist,
            'empire': rank.empire,
            'federation': rank.federation,
            'cqc': rank.cqc,
          });
      // The game writes `Progress` right after `Rank`: both go as one.
      case final PlayerJournalProgressEventRecord progress
          when _ranks.isNotEmpty:
        final percent = <String, int?>{
          'combat': progress.combat,
          'trade': progress.trade,
          'explore': progress.explore,
          'soldier': progress.soldier,
          'exobiologist': progress.exobiologist,
          'empire': progress.empire,
          'federation': progress.federation,
          'cqc': progress.cqc,
        };
        return InaraEvent('setCommanderRankPilot', <Map<String, Object?>>[
          for (final MapEntry(:key, :value) in _ranks.entries)
            <String, Object?>{
              'rankName': key,
              'rankValue': value,
              if (percent[key] case final p?) 'rankProgress': p / 100,
            },
        ], timestamp: progress.timestamp);
      case final PlayerJournalPromotionEventRecord promotion:
        final (rank, value) = promotion.promoted ?? (null, 0);
        if (rank == null) break;
        _ranks[rank.toLowerCase()] = value;
        return InaraEvent('setCommanderRankPilot', <Map<String, Object?>>[
          <String, Object?>{
            'rankName': rank.toLowerCase(),
            'rankValue': value,
            'rankProgress': 0,
          },
        ], timestamp: promotion.timestamp);
      case final PlayerJournalFSDJumpEventRecord jump:
        _dockedAt = null;
        if (_isFake(jump.starsystem)) break;
        return InaraEvent('addCommanderTravelFSDJump', <String, Object?>{
          'starsystemName': jump.starsystem,
          'starsystemCoords': ?jump.starpos,
          'jumpDistance': ?jump.jumpdist,
          ..._craft(jump.fields.boolean('Taxi')),
        }, timestamp: jump.timestamp);
      case PlayerJournalSupercruiseEntryEventRecord():
        _dockedAt = null;
      case final PlayerJournalDockedEventRecord docked:
        final market = docked.marketid;
        if (market != null && market == _dockedAt) break;
        _dockedAt = market;
        if (_isFake(docked.starsystem) || !_isStation(docked.stationname)) {
          break;
        }
        return InaraEvent('addCommanderTravelDock', <String, Object?>{
          'starsystemName': docked.starsystem,
          'stationName': docked.stationname,
          'marketID': ?market,
          ..._craft(docked.fields.boolean('Taxi')),
        }, timestamp: docked.timestamp);
      case final PlayerJournalCarrierJumpEventRecord jump:
        _dockedAt = jump.docked == true ? jump.marketid : null;
        if (_isFake(jump.starsystem) || jump.stationname == null) break;
        return InaraEvent('addCommanderTravelCarrierJump', <String, Object?>{
          'starsystemName': jump.starsystem,
          'stationName': jump.stationname,
          'marketID': ?jump.marketid,
          'starsystemCoords': ?jump.starpos,
          // Inara knows no taxi on a carrier jump, only the ship.
          if (jump.taxi != true) ..._craft(null),
        }, timestamp: jump.timestamp);
      case final PlayerJournalLocationEventRecord location:
        final docked =
            location.docked == true && _isStation(location.stationname);
        _dockedAt = location.docked == true ? location.marketid : null;
        if (_isFake(location.starsystem)) break;
        final json = location.rawJson;
        final latitude = json['Latitude'];
        final longitude = json['Longitude'];
        final landed = latitude is num && longitude is num;
        // The body only on its surface: in space `Body` may be a station.
        final onBody = landed || (docked && location.bodytype == 'Planet');
        return InaraEvent('setCommanderTravelLocation', <String, Object?>{
          'starsystemName': location.starsystem,
          'starsystemCoords': ?location.starpos,
          if (docked) 'stationName': ?location.stationname,
          if (docked) 'marketID': ?location.marketid,
          if (onBody) 'starsystemBodyName': ?location.body,
          if (landed) 'starsystemBodyCoords': <num>[latitude, longitude],
        }, timestamp: location.timestamp);
      // Inara takes the statistics exactly as the journal writes them, which is
      // what `rawJson` holds. They replace whatever Inara has, so the whole
      // block is sent, never parts of it.
      case final PlayerJournalStatisticsEventRecord statistics:
        return InaraEvent(
          'setCommanderGameStatistics',
          _statisticsOf(statistics),
          timestamp: statistics.timestamp,
        );
    }
    return null;
  }

  /// Whether [name] is that of a station others can look up. The bases of an
  /// operation have a text of the game instead, the same for each of them:
  /// `$Operations_Runner_Name:#index=1;`.
  static bool _isStation(final String? name) =>
      name != null && !name.startsWith(r'$');

  /// No system, or one that is none: the systems EDMarketConnector keeps
  /// from Inara (`FAKE`).
  static bool _isFake(final String? system) =>
      system == null ||
      const {'CQC', 'Training', 'Destination'}.contains(system);
}

/// The statistics of [statistics] as Inara takes them: what the journal wrote,
/// without the fields which say which event it was.
Map<String, Object?> _statisticsOf(
  final PlayerJournalStatisticsEventRecord statistics,
) {
  final data = <String, Object?>{...statistics.rawJson};
  data.remove('timestamp');
  data.remove('event');
  data.remove('eventid');
  return data;
}
