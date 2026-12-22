import 'dart:io' show File;

import 'package:edna/data/kept_json_file.dart';

/// A request about the colonisation state, which the instance reading the
/// journal keeps: see `ColonisationCommands`.
enum ColonisationOp {
  /// Removes a construction site by hand, param `marketId`; see
  /// [ColonisationTracker.remove].
  remove,

  /// Moves a site before another site, or to the end if no anchor is given.
  move,

  /// Includes or excludes a site from cargo planning.
  setEnabled,
}

/// The symbol of a commodity as the hold and the markets name it: the
/// journal's `$CeramicComposites_name;` or `$ceramiccomposites_name;` become
/// `ceramiccomposites`. The colonisation events are not consistent in case.
String commoditySymbol(final String name) => name
    .toLowerCase()
    .replaceFirst(RegExp(r'^\$'), '')
    .replaceFirst(RegExp(r'_name;$'), '');

const _colonisationShipPrefix = r'$EXT_PANEL_ColonisationShip;';

bool _isColonisationShip(final String? name) =>
    name?.startsWith(_colonisationShipPrefix) == true;

String? _constructionStationName(final String? name) {
  if (name == null || !_isColonisationShip(name)) return name;
  final ship = name.substring(_colonisationShipPrefix.length).trim();
  return ship.isEmpty ? null : ship;
}

/// One commodity a construction site asks for.
final class ConstructionResource {
  const ConstructionResource({
    required this.symbol,
    required this.name,
    required this.required,
    required this.provided,
    this.payment = 0,
  });

  /// See [commoditySymbol], e.g. `steel`.
  final String symbol;

  /// The name in the language of the game, e.g. `Steel`.
  final String name;

  /// Tons the site needs in all.
  final int required;

  /// Tons delivered so far, by everyone.
  final int provided;

  /// What the site pays per ton delivered.
  final int payment;

  /// Tons still missing.
  int get remaining => required > provided ? required - provided : 0;

  bool get done => remaining == 0;

  ConstructionResource withProvided(final int value) => ConstructionResource(
    symbol: symbol,
    name: name,
    required: required,
    provided: value > required ? required : value,
    payment: payment,
  );

  Map<String, Object?> toJson() => {
    'symbol': symbol,
    'name': name,
    'required': required,
    'provided': provided,
    if (payment != 0) 'payment': payment,
  };

  static ConstructionResource? tryFromJson(final Object? j) {
    if (j is! Map ||
        j['symbol'] is! String ||
        j['name'] is! String ||
        j['required'] is! num ||
        j['provided'] is! num) {
      return null;
    }
    return ConstructionResource(
      symbol: j['symbol'] as String,
      name: j['name'] as String,
      required: (j['required'] as num).toInt(),
      provided: (j['provided'] as num).toInt(),
      payment: j['payment'] is num ? (j['payment'] as num).toInt() : 0,
    );
  }
}

/// A construction site of colonisation - a station, port or settlement being
/// built - as its depot told the last time the player docked there.
final class ConstructionDepot {
  const ConstructionDepot({
    required this.marketId,
    required this.updated,
    this._station,
    this.completedStation,
    this.system,
    this.systemAddress,
    this.primaryPort = false,
    this.progress = 0,
    this.complete = false,
    this.failed = false,
    this.enabled = true,
    this.resources = const [],
    this.contributed = const {},
    this.lastContribution,
  });

  /// The `MarketID` of the depot, which names the site in the events.
  final int marketId;

  /// When the depot last told about itself.
  final DateTime updated;

  final String? _station;

  /// The name of the completed port when its depot was seen from that port.
  final String? completedStation;

  /// The name of the site, or of its station once the port is identified.
  String? get station => completedStation ?? _station;

  final String? system;

  /// The `SystemAddress` of [system], which names it at Raven Colonial.
  final int? systemAddress;

  /// Whether this depot belongs to the colonisation ship of the primary port.
  final bool primaryPort;

  /// From 0 to 1.
  final double progress;
  final bool complete;
  final bool failed;

  /// Whether this depot participates in cargo planning.
  final bool enabled;
  final List<ConstructionResource> resources;

  /// Tons the commander delivered, by commodity symbol.
  final Map<String, int> contributed;

  /// The time of the last contribution taken into account: the journal is read
  /// again from its start on every run, older ones are counted already.
  final DateTime? lastContribution;

  /// Whether the site still needs anything.
  bool get active => !complete && !failed;

  int get remaining => resources.fold(0, (a, r) => a + r.remaining);
  int get required => resources.fold(0, (a, r) => a + r.required);
  int get delivered => contributed.values.fold(0, (a, n) => a + n);

  /// What is still missing, most first.
  List<ConstructionResource> get missing =>
      resources.where((r) => !r.done).toList()
        ..sort((a, b) => b.remaining.compareTo(a.remaining));

  ConstructionDepot copyWith({
    final String? station,
    final String? completedStation,
    final String? system,
    final int? systemAddress,
    final bool? primaryPort,
    final bool? enabled,
    final List<ConstructionResource>? resources,
    final Map<String, int>? contributed,
    final DateTime? lastContribution,
  }) => ConstructionDepot(
    marketId: marketId,
    updated: updated,
    station: station ?? _station,
    completedStation: completedStation ?? this.completedStation,
    system: system ?? this.system,
    systemAddress: systemAddress ?? this.systemAddress,
    primaryPort: primaryPort ?? this.primaryPort,
    progress: progress,
    complete: complete,
    failed: failed,
    enabled: enabled ?? this.enabled,
    resources: resources ?? this.resources,
    contributed: contributed ?? this.contributed,
    lastContribution: lastContribution ?? this.lastContribution,
  );

  Map<String, Object?> toJson() => {
    'marketId': marketId,
    'updated': updated.toUtc().toIso8601String(),
    'station': ?station,
    'completedStation': ?completedStation,
    'system': ?system,
    'systemAddress': ?systemAddress,
    if (primaryPort) 'primaryPort': true,
    'progress': progress,
    if (complete) 'complete': true,
    if (failed) 'failed': true,
    if (!enabled) 'enabled': false,
    'resources': [for (final r in resources) r.toJson()],
    if (contributed.isNotEmpty) 'contributed': contributed,
    if (lastContribution != null)
      'lastContribution': lastContribution!.toUtc().toIso8601String(),
  };

  static ConstructionDepot? tryFromJson(final Object? j) {
    if (j is! Map || j['marketId'] is! num) return null;
    final updated = DateTime.tryParse('${j['updated']}');
    if (updated == null) return null;
    final station = j['station'] is String ? j['station'] as String : null;
    final resources = j['resources'];
    final contributed = j['contributed'];
    return ConstructionDepot(
      marketId: (j['marketId'] as num).toInt(),
      updated: updated,
      station: _constructionStationName(station),
      completedStation: j['completedStation'] is String
          ? j['completedStation'] as String
          : null,
      system: j['system'] is String ? j['system'] as String : null,
      systemAddress: j['systemAddress'] is num
          ? (j['systemAddress'] as num).toInt()
          : null,
      primaryPort: j['primaryPort'] == true || _isColonisationShip(station),
      progress: j['progress'] is num ? (j['progress'] as num).toDouble() : 0,
      complete: j['complete'] == true,
      failed: j['failed'] == true,
      enabled: j['enabled'] != false,
      resources: [
        if (resources is List)
          for (final r in resources) ?ConstructionResource.tryFromJson(r),
      ],
      contributed: {
        if (contributed is Map)
          for (final e in contributed.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      },
      lastContribution: DateTime.tryParse('${j['lastContribution']}'),
    );
  }
}

/// A system the commander claimed for colonisation.
final class ColonisationClaim {
  const ColonisationClaim({
    required this.system,
    required this.at,
    this.address,
    this.beaconDeployed = false,
  });

  final String system;
  final int? address;

  /// When the claim was made.
  final DateTime at;

  /// Whether the colonisation beacon is out, which starts the construction
  /// of the primary port.
  final bool beaconDeployed;

  Map<String, Object?> toJson() => {
    'system': system,
    'address': ?address,
    'at': at.toUtc().toIso8601String(),
    if (beaconDeployed) 'beaconDeployed': true,
  };

  static ColonisationClaim? tryFromJson(final Object? j) {
    if (j is! Map || j['system'] is! String) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    return ColonisationClaim(
      system: j['system'] as String,
      address: j['address'] is num ? (j['address'] as num).toInt() : null,
      at: at,
      beaconDeployed: j['beaconDeployed'] == true,
    );
  }
}

/// The colonisation efforts of the commander: their claim and the
/// construction sites they docked at.
final class ColonisationState {
  const ColonisationState({
    this.claim,
    this.depots = const [],
    this.removed = const {},
  });

  final ColonisationClaim? claim;

  /// Construction sites in the player's cargo planning order.
  final List<ConstructionDepot> depots;

  /// The sites the player removed by hand, by market, with when: what the
  /// depot told before stays away, what it tells later brings the site back.
  final Map<int, DateTime> removed;

  bool get isEmpty => claim == null && depots.isEmpty;

  /// The site the player is most likely working on: the latest enabled project.
  ConstructionDepot? get current {
    ConstructionDepot? latest;
    for (final d in depots) {
      if (d.active &&
          d.enabled &&
          (latest == null || d.updated.isAfter(latest.updated))) {
        latest = d;
      }
    }
    return latest;
  }

  Map<String, Object?> toJson() => {
    if (claim != null) 'claim': claim!.toJson(),
    'depots': [for (final d in depots) d.toJson()],
    if (removed.isNotEmpty)
      'removed': {
        for (final e in removed.entries)
          '${e.key}': e.value.toUtc().toIso8601String(),
      },
  };

  static ColonisationState tryFromJson(final Object? j) {
    if (j is! Map) return const ColonisationState();
    final depots = j['depots'];
    final removed = j['removed'];
    return ColonisationState(
      claim: ColonisationClaim.tryFromJson(j['claim']),
      depots: [
        if (depots is List)
          for (final d in depots) ?ConstructionDepot.tryFromJson(d),
      ],
      removed: {
        if (removed is Map)
          for (final e in removed.entries)
            if ((int.tryParse('${e.key}'), DateTime.tryParse('${e.value}'))
                case (final id?, final at?))
              id: at,
      },
    );
  }
}

/// Folds the colonisation events of the journal into a [ColonisationState]:
///
/// * `ColonisationConstructionDepot`, written when the player opens the depot
///   of a construction site, tells what the site still needs;
/// * `ColonisationContribution` the commodities the player delivered;
/// * `ColonisationSystemClaim`, `ColonisationSystemClaimRelease` and
///   `ColonisationBeaconDeployed` the player's own claim;
/// * `Docked` and `Location` name the site: the depot only tells its market.
///
/// A construction runs for days, longer than the journal the game keeps
/// writing to, so the state can be kept in a file (see [load]). Events older
/// than what is kept are skipped, which makes reading the journal again from
/// its start on the next run harmless.
class ColonisationTracker {
  ColonisationTracker({final File? file})
    : _kept = file == null ? null : KeptJsonFile(file);

  /// Where the state is kept between runs; `null` keeps it in memory only.
  final KeptJsonFile? _kept;

  /// How long a site removed by hand is remembered as such: longer than the
  /// journal which is read again on the next run reaches back.
  static const rememberRemoved = Duration(days: 90);

  /// How many construction sites are kept: the active ones always, the
  /// finished ones as long as there is room.
  static const keep = 12;

  ColonisationState _state = const ColonisationState();
  ColonisationState get state => _state;

  /// Prevents journal replay from reopening a claim that has already ended.
  DateTime? _claimEndedAt;

  /// The names of the stations the player docked at, and of their systems
  /// with their address, by market.
  final _docks =
      <
        int,
        ({String? station, String? system, int? address, bool primaryPort})
      >{};

  /// The named port currently docked at that still reports construction.
  ({int marketId, int address, String name})? _dockedConstructionPort;

  /// Events which came while [load] was reading: applied after it, so that
  /// the file does not overwrite them.
  List<Map<String, dynamic>>? _held;

  void clear() {
    _state = const ColonisationState();
    _claimEndedAt = null;
    _docks.clear();
    _dockedConstructionPort = null;
  }

  /// Reads what [file] kept; a damaged file is no reason to fail. Returns
  /// whether the state changed, by the file or by events [apply] held back
  /// meanwhile.
  Future<bool> load() async {
    final kept = _kept;
    if (kept == null) return false;
    final held = _held = [];
    var changed = false;
    try {
      if (await kept.read() case final json?) {
        _state = ColonisationState.tryFromJson(json);
        _claimEndedAt = json is Map
            ? DateTime.tryParse('${json['claimEndedAt']}')
            : null;
        changed = !_state.isEmpty;
        if (_state.depots.any(_finishCompletedClaim)) _save();
      }
    } finally {
      _held = null;
    }
    for (final json in held) {
      changed = apply(json) || changed;
    }
    return changed;
  }

  void _save() => _kept?.write({
    ..._state.toJson(),
    if (_claimEndedAt case final at?) 'claimEndedAt': at.toIso8601String(),
  });

  /// Waits for the state to be written, for tests.
  Future<void> get saved => _kept?.written ?? Future.value();

  /// Removes the site of [marketId] by hand - one finished long ago, or one
  /// the player gave up on - at [now]. It stays away when the journal is read
  /// again; opening its depot later brings it back. Returns whether there was
  /// such a site.
  bool remove(final int marketId, {final DateTime? now}) {
    final site = _depotOf(marketId);
    if (site == null) return false;
    final at = (now ?? DateTime.now()).toUtc();
    final since = at.subtract(rememberRemoved);
    _state = ColonisationState(
      claim: _state.claim,
      depots: [
        for (final d in _state.depots)
          if (d.marketId != marketId) d,
      ],
      removed: {
        for (final e in _state.removed.entries)
          if (e.value.isAfter(since)) e.key: e.value,
        // Not before the last word of the depot, whatever the clock says.
        marketId: at.isAfter(site.updated) ? at : site.updated,
      },
    );
    _save();
    return true;
  }

  /// Moves a tracked site without overwriting fresh journal data or other sites.
  bool move(final int marketId, final int? beforeMarketId) {
    if (marketId == beforeMarketId) return false;
    final depots = [..._state.depots];
    final from = depots.indexWhere((d) => d.marketId == marketId);
    if (from < 0) return false;
    final depot = depots.removeAt(from);
    final to = beforeMarketId == null
        ? depots.length
        : depots.indexWhere((d) => d.marketId == beforeMarketId);
    if (to < 0 || from == to) return false;
    depots.insert(to, depot);
    _state = ColonisationState(
      claim: _state.claim,
      depots: depots,
      removed: _state.removed,
    );
    _save();
    return true;
  }

  /// Changes whether the site can claim ship and carrier inventory.
  bool setEnabled(final int marketId, final bool enabled) {
    final depot = _depotOf(marketId);
    if (depot == null || !depot.active || depot.enabled == enabled) {
      return false;
    }
    _replace(depot.copyWith(enabled: enabled));
    _save();
    return true;
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static int _i(final Object? v) => v is num ? v.toInt() : 0;

  /// Takes the journal event [json] into account; returns whether the state
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    if (_held case final held?) {
      held.add(json);
      return false;
    }
    final before = _state;
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    switch (json['event']) {
      case 'Docked':
        _docked(json);
      case 'Location':
        if (json['Docked'] == true) {
          _docked(json);
        } else {
          _dockedConstructionPort = null;
        }
      case 'Undocked' ||
          'SupercruiseEntry' ||
          'FSDJump' ||
          'CarrierJump' ||
          'LoadGame' ||
          'Shutdown' ||
          'Died':
        _dockedConstructionPort = null;
      case 'ColonisationConstructionDepot':
        _depot(json, at);
      case 'ColonisationContribution':
        _contribution(json, at);
      case 'ColonisationSystemClaim':
        final system = _s(json['StarSystem']);
        final claim = _state.claim;
        final endedAt = _claimEndedAt;
        if (system == null ||
            (claim != null && !at.isAfter(claim.at)) ||
            (endedAt != null && !at.isAfter(endedAt))) {
          break;
        }
        _state = ColonisationState(
          removed: _state.removed,
          claim: ColonisationClaim(
            system: system,
            address: json['SystemAddress'] is num
                ? (json['SystemAddress'] as num).toInt()
                : null,
            at: at,
          ),
          depots: _state.depots,
        );
      case 'ColonisationSystemClaimRelease':
        final claim = _state.claim;
        if (claim == null || !at.isAfter(claim.at)) break;
        if (_s(json['StarSystem']) case final system?
            when system != claim.system) {
          break;
        }
        _finishClaim(at);
      case 'ColonisationBeaconDeployed':
        final claim = _state.claim;
        if (claim == null || claim.beaconDeployed || !at.isAfter(claim.at)) {
          break;
        }
        _state = ColonisationState(
          removed: _state.removed,
          claim: ColonisationClaim(
            system: claim.system,
            address: claim.address,
            at: claim.at,
            beaconDeployed: true,
          ),
          depots: _state.depots,
        );
    }
    if (identical(before, _state)) return false;
    _save();
    return true;
  }

  void _docked(final Map<String, dynamic> json) {
    _dockedConstructionPort = null;
    final id = json['MarketID'];
    if (id is! num) return;
    final marketId = id.toInt();
    final rawStation = _s(json['StationName']);
    final station =
        _constructionStationName(_s(json['StationName_Localised'])) ??
        _constructionStationName(rawStation);
    final system = _s(json['StarSystem']);
    final address = json['SystemAddress'] is num
        ? (json['SystemAddress'] as num).toInt()
        : null;
    // A site known from an earlier run, now with its name.
    final d = _depotOf(marketId);
    final primaryPort =
        _isColonisationShip(rawStation) ||
        d?.primaryPort == true ||
        _docks[marketId]?.primaryPort == true;
    if (!primaryPort &&
        json['StationState'] == 'Construction' &&
        station != null &&
        address != null) {
      _dockedConstructionPort = (
        marketId: marketId,
        address: address,
        name: station,
      );
    }
    _docks[marketId] = (
      station: station,
      system: system,
      address: address,
      primaryPort: primaryPort,
    );
    if (d == null) return;
    if (d._station == station &&
        d.system == system &&
        d.systemAddress == address &&
        d.primaryPort == primaryPort) {
      return;
    }
    _replace(
      d.copyWith(
        station: station,
        system: system,
        systemAddress: address,
        primaryPort: primaryPort,
      ),
    );
  }

  void _depot(final Map<String, dynamic> json, final DateTime at) {
    final id = json['MarketID'];
    if (id is! num) return;
    final marketId = id.toInt();
    final old = _depotOf(marketId);
    final removed = _state.removed[marketId];
    if (removed != null && !at.isAfter(removed)) return;
    final names = _docks[marketId];
    final systemAddress = names?.address ?? old?.systemAddress;
    final primaryPort = names?.primaryPort ?? old?.primaryPort ?? false;
    final complete = json['ConstructionComplete'] == true;
    final port = _dockedConstructionPort;
    // The completed station can still emit the construction ship's depot
    // snapshot under the ship's market ID while the station is being updated.
    final completedStation =
        complete &&
            primaryPort &&
            port != null &&
            port.marketId != marketId &&
            port.address == systemAddress
        ? port.name
        : null;
    if (old != null && !at.isAfter(old.updated)) {
      // Replaying the dock can identify the name of an already saved depot.
      if (completedStation != null &&
          old.complete &&
          old.completedStation == null) {
        _replace(old.copyWith(completedStation: completedStation));
      }
      return;
    }
    final list = json['ResourcesRequired'];
    _replace(
      ConstructionDepot(
        marketId: marketId,
        updated: at,
        station: names?.station ?? old?._station,
        completedStation: completedStation ?? old?.completedStation,
        system: names?.system ?? old?.system,
        systemAddress: systemAddress,
        primaryPort: primaryPort,
        progress: json['ConstructionProgress'] is num
            ? (json['ConstructionProgress'] as num).toDouble()
            : old?.progress ?? 0,
        complete: complete,
        failed: json['ConstructionFailed'] == true,
        enabled: old?.enabled ?? true,
        resources: [
          if (list is List)
            for (final r in list)
              if (r is Map && _s(r['Name']) != null)
                ConstructionResource(
                  symbol: commoditySymbol(r['Name'] as String),
                  name: _s(r['Name_Localised']) ?? r['Name'] as String,
                  required: _i(r['RequiredAmount']),
                  provided: _i(r['ProvidedAmount']),
                  payment: _i(r['Payment']),
                ),
        ],
        contributed: old?.contributed ?? const {},
        lastContribution: old?.lastContribution,
      ),
    );
  }

  void _contribution(final Map<String, dynamic> json, final DateTime at) {
    final id = json['MarketID'];
    final list = json['Contributions'];
    if (id is! num || list is! List) return;
    final old = _depotOf(id.toInt());
    // A site the player never opened the depot of: nothing to add to.
    if (old == null) return;
    final last = old.lastContribution;
    if (last != null && !at.isAfter(last)) return;
    final contributed = {...old.contributed};
    var resources = old.resources;
    for (final c in list) {
      if (c is! Map || _s(c['Name']) == null) continue;
      final symbol = commoditySymbol(c['Name'] as String);
      final amount = _i(c['Amount']);
      if (amount <= 0) continue;
      contributed[symbol] = (contributed[symbol] ?? 0) + amount;
      // Shown at once; the next depot event tells the exact amounts.
      if (at.isAfter(old.updated)) {
        resources = [
          for (final r in resources)
            r.symbol == symbol ? r.withProvided(r.provided + amount) : r,
        ];
      }
    }
    _replace(
      old.copyWith(
        resources: resources,
        contributed: contributed,
        lastContribution: at,
      ),
    );
  }

  ConstructionDepot? _depotOf(final int marketId) {
    for (final d in _state.depots) {
      if (d.marketId == marketId) return d;
    }
    return null;
  }

  bool _finishCompletedClaim(final ConstructionDepot depot) {
    final claim = _state.claim;
    if (claim == null ||
        !depot.primaryPort ||
        !depot.complete ||
        !depot.updated.isAfter(claim.at)) {
      return false;
    }
    final matches = claim.address != null && depot.systemAddress != null
        ? claim.address == depot.systemAddress
        : claim.system == depot.system;
    if (!matches) return false;
    _finishClaim(depot.updated);
    return true;
  }

  void _finishClaim(final DateTime at) {
    _claimEndedAt = at;
    _state = ColonisationState(depots: _state.depots, removed: _state.removed);
  }

  /// Puts [depot] in place of the one of its market, keeping the order and
  /// the number of sites in check.
  void _replace(final ConstructionDepot depot) {
    _finishCompletedClaim(depot);
    final all = [..._state.depots];
    final index = all.indexWhere((d) => d.marketId == depot.marketId);
    if (index < 0) {
      all.add(depot);
    } else {
      all[index] = depot;
    }
    final done = all.where((d) => !d.active).toList()
      ..sort((a, b) => b.updated.compareTo(a.updated));
    final room = (keep - (all.length - done.length)).clamp(0, done.length);
    final kept = done.take(room).map((d) => d.marketId).toSet();
    _state = ColonisationState(
      claim: _state.claim,
      // Back by a newer word of its depot.
      removed: {
        for (final e in _state.removed.entries)
          if (e.key != depot.marketId) e.key: e.value,
      },
      depots: [
        for (final d in all)
          if (d.active || kept.contains(d.marketId)) d,
      ],
    );
  }
}
