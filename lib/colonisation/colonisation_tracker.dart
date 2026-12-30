import 'dart:io' show File;

import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/colonisation/facility_data.dart';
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

  /// Sets the planned type, subtype, layout and optional parent of a site.
  edit,

  /// Marks a system as the current commander's colony in E.D.N.A.
  setClaim,
}

typedef ColonyClaimChange = ({int address, bool claimed});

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

  // All layouts with the same template can reuse its immutable, sorted rows.
  static final _planned =
      Map<Map<String, int>, List<ConstructionResource>>.identity();

  static List<ConstructionResource> planned(
    String? type,
    String? subtype, {
    required bool primary,
  }) {
    final amounts = ConstructionMaterials.current.requirements(
      type,
      subtype,
      primary: primary,
    );
    return _planned.putIfAbsent(
      amounts,
      () => List.unmodifiable(
        <ConstructionResource>[
          for (final item in amounts.entries)
            ConstructionResource(
              symbol: item.key,
              name: commodityNameOf(item.key) ?? item.key,
              required: item.value,
              provided: 0,
            ),
        ]..sort((a, b) => b.required.compareTo(a.required)),
      ),
    );
  }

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

/// Coordinates are only meaningful on the body reported at approach.
typedef SitePosition = ({int body, num latitude, num longitude});

SitePosition? _position(Object? json) => switch (json) {
  {'BodyID': int body, 'Latitude': num lat, 'Longitude': num lon}
      when body >= 0 && lat.abs() <= 90 && lon.abs() <= 180 =>
    (body: body, latitude: lat, longitude: lon),
  _ => null,
};

/// A construction site of colonisation - a station, port or settlement being
/// built - as its depot told the last time the player docked there.
final class ConstructionDepot {
  const ConstructionDepot({
    required this.marketId,
    required this.updated,
    this._station,
    this.position,
    this._dockDetails = const {},
    this.plan = const FacilityData(),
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
  // These describe the temporary depot, not the facility being built.
  final Map<String, dynamic> _dockDetails;
  num? get distanceLs => _dockDetails['DistFromStarLS'] as num?;
  int? _pads(String size) =>
      (_dockDetails['LandingPads'] as Map?)?[size] as int?;
  int? get small => _pads('Small');
  int? get medium => _pads('Medium');
  int? get large => _pads('Large');
  Iterable<String> get services =>
      (_dockDetails['StationServices'] as List? ?? const [])
          .whereType<String>();

  final SitePosition? position;
  bool get hasCoordinates => position != null && position!.body == parentId;
  final FacilityData plan;
  int? get parentId => plan.parentId;

  String? get station => _station;

  static final _prefix = RegExp(
    r'^(?:(?:Orbital|Planetary) Construction Site|System Colonisation Ship)\s*:\s*',
    caseSensitive: false,
  );

  static String stripSitePrefix(String name) =>
      name.replaceFirst(_prefix, '').trim();

  String? get siteName {
    final name = station == null ? null : stripSitePrefix(station!);
    return name == null || name.isEmpty ? null : name;
  }

  bool get surface => plan.type != null
      ? isSurfaceFacility(plan.type)
      : _station?.startsWith('Planetary Construction Site:') == true;

  String get siteType {
    if (primaryPort) return 'System Colonisation Ship';
    if (_station?.startsWith('Orbital Construction Site:') == true) {
      return 'Orbital Construction Site';
    }
    if (_station?.startsWith('Planetary Construction Site:') == true) {
      return 'Planetary Construction Site';
    }
    return 'Construction site';
  }

  final String? system;

  /// The `SystemAddress` of [system].
  final int? systemAddress;

  /// Whether this depot belongs to the colonisation ship of the primary port.
  final bool primaryPort;

  /// From 0 to 1.
  final double progress;
  final bool complete;
  final bool failed;

  /// Whether this depot participates in cargo planning.
  final bool enabled;
  bool get paused => active && !enabled;
  final List<ConstructionResource> resources;

  ConstructionDepot identify() {
    if (resources.isEmpty || plan.subtype != null) return this;
    final amounts = {for (final item in resources) item.symbol: item.required};
    if (amounts.length != resources.length) return this;
    final found = ConstructionMaterials.current.identify(
      plan,
      amounts,
      primary: primaryPort,
    );
    return identical(found, plan) ? this : copyWith(plan: found);
  }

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
    final FacilityData? plan,
    final SitePosition? position,
    final Map<String, dynamic>? dockDetails,
    final DateTime? finishedAt,
    final String? system,
    final int? systemAddress,
    final bool? primaryPort,
    final bool? enabled,
    final List<ConstructionResource>? resources,
    final Map<String, int>? contributed,
    final DateTime? lastContribution,
  }) => ConstructionDepot(
    marketId: marketId,
    updated: finishedAt ?? updated,
    station: station ?? _station,
    plan: plan ?? this.plan,
    position: position ?? this.position,
    dockDetails: dockDetails ?? _dockDetails,
    system: system ?? this.system,
    systemAddress: systemAddress ?? this.systemAddress,
    primaryPort: primaryPort ?? this.primaryPort,
    progress: finishedAt == null ? progress : 1,
    complete: finishedAt != null || complete,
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
    if (_dockDetails.isNotEmpty) 'dockDetails': _dockDetails,
    if (position case final p?)
      'position': {
        'BodyID': p.body,
        'Latitude': p.latitude,
        'Longitude': p.longitude,
      },
    if (plan.toJson().isNotEmpty) 'plan': plan.toJson(),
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
      position: _position(j['position']),
      dockDetails: j['dockDetails'] is Map<String, dynamic>
          ? j['dockDetails'] as Map<String, dynamic>
          : const {},
      plan: j['plan'] is Map
          ? FacilityData.fromJson(j['plan'] as Map<Object?, Object?>)
          : const FacilityData(),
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
    this.ownedSystems = const {},
    this.demolitions = const {},
    this.plans = const {},
    this.depots = const [],
    this.removed = const {},
  });

  final ColonisationClaim? claim;

  /// Includes completed colonies. Keep addresses exact on web clients.
  final Set<String> ownedSystems;

  /// Planned removals across the commander's colonies, for shared shopping lists.
  final Set<int> demolitions;

  /// Proposals in the active plans of the commander's claimed systems.
  /// Keep them separate from real depots and their journal market IDs.
  final Map<String, List<PlannedFacility>> plans;

  /// Construction sites in the player's cargo planning order.
  final List<ConstructionDepot> depots;

  List<ConstructionDepot> sitesFor(String system, String? address) => [
    for (final site in depots)
      if (!site.failed &&
          (site.systemAddress != null && address != null
              ? site.systemAddress.toString() == address
              : site.system == system))
        site,
  ];

  /// The sites the player removed by hand, by market, with when: what the
  /// depot told before stays away, what it tells later brings the site back.
  final Map<int, DateTime> removed;

  bool get isEmpty =>
      claim == null && depots.isEmpty && ownedSystems.isEmpty && plans.isEmpty;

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

  Map<String, Object?> toJson({bool includeDepots = true}) => {
    if (claim != null) 'claim': claim!.toJson(),
    if (ownedSystems.isNotEmpty) 'ownedSystems': ownedSystems.toList(),
    if (demolitions.isNotEmpty) 'demolitions': demolitions.toList(),
    if (plans.isNotEmpty)
      'plans': {
        for (final entry in plans.entries)
          entry.key: [for (final p in entry.value) p.toJson()],
      },
    if (includeDepots) 'depots': [for (final d in depots) d.toJson()],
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
      ownedSystems: {
        if (j['ownedSystems'] case final List<Object?> systems)
          ...systems.whereType<String>(),
      },
      demolitions: {
        if (j['demolitions'] case final List<Object?> ids)
          ...ids.whereType<int>(),
      },
      plans: {
        if (j['plans'] case final Map<Object?, Object?> plans)
          for (final entry in plans.entries)
            if (entry.value case final List<Object?> rows)
              entry.key.toString(): [
                for (final row in rows.whereType<Map<Object?, Object?>>())
                  PlannedFacility.fromJson(row),
              ],
      },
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
/// The journal importer stores one tracker per commander in galaxy.db.
/// Older snapshots do not replace newer ones when replaying the journal.
class ColonisationTracker {
  static const events = {
    'ApproachSettlement',
    'Docked',
    'Location',
    'Undocked',
    'SupercruiseEntry',
    'FSDJump',
    'CarrierJump',
    'LoadGame',
    'Shutdown',
    'Died',
    'Commander',
    'ColonisationConstructionDepot',
    'ColonisationContribution',
    'ColonisationSystemClaim',
    'ColonisationSystemClaimRelease',
    'ColonisationBeaconDeployed',
    'CompleteConstruction',
  };

  ColonisationTracker({final File? file})
    : _kept = file == null ? null : KeptJsonFile(file);

  /// Where the state is kept between runs; `null` keeps it in memory only.
  final KeptJsonFile? _kept;

  // Remember consumed depot IDs so replay cannot overwrite later edits.
  final _transferred = <int>{};

  ColonisationState _state = const ColonisationState();
  ColonisationState get state => _state;

  /// Prevents journal replay from reopening a claim that has already ended.
  DateTime? _claimEndedAt;

  // Releases can name the system without repeating its address. During a
  // replay the current depot snapshot may already be past that claim.
  ({String system, int address})? _journalClaim;

  /// The names of the stations the player docked at, and of their systems
  /// with their address, by market.
  Map<String, dynamic>? _dock;
  // Approach, docking and the first depot report can arrive in separate batches.
  Map<String, dynamic>? _approach;
  final _docks =
      <
        int,
        ({
          String? station,
          String? system,
          int? address,
          bool primaryPort,
          int? parent,
          Map<String, dynamic> details,
        })
      >{};

  /// Events which came while [load] was reading: applied after it, so that
  /// the file does not overwrite them.
  List<Map<String, dynamic>>? _held;

  void clear() {
    _state = const ColonisationState();
    _claimEndedAt = null;
    _journalClaim = null;
    _dock = null;
    _approach = null;
    _transferred.clear();
    _docks.clear();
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
        final cleaned = restore(json);
        changed = cleaned || !_state.isEmpty;
        if (cleaned) _save();
      }
    } finally {
      _held = null;
    }
    for (final json in held) {
      changed = apply(json) || changed;
    }
    return changed;
  }

  /// Returns true if an older snapshot had a claim that is now complete.
  bool restore(Object? json) {
    clear();
    _state = ColonisationState.tryFromJson(json);
    if (json is Map) {
      if (json['transferred'] case final List<dynamic> ids) {
        _transferred.addAll(ids.whereType<int>());
      }
      _claimEndedAt = DateTime.tryParse('${json['claimEndedAt']}');
      if (json['approach'] case final Map<String, dynamic> approach) {
        _approach = approach;
      }
      if (json['dock'] case final Map<String, dynamic> dock) {
        _docked(dock, restoring: true);
      }
    }
    final previous = _state;
    for (final site in previous.depots.where((site) => site.complete)) {
      _finishSite(
        site.marketId,
        site.updated,
        site.primaryPort,
        site.systemAddress,
        site.system,
      );
    }
    return previous != _state;
  }

  Map<String, Object?> snapshot({bool includeDepots = true}) => {
    if (_transferred.isNotEmpty) 'transferred': _transferred.toList(),
    if (_dock != null) 'dock': _dock,
    'approach': ?_approach,
    ..._state.toJson(includeDepots: includeDepots),
    if (_claimEndedAt case final at?) 'claimEndedAt': at.toIso8601String(),
  };

  void _save() => _kept?.write(snapshot());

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
    _state = ColonisationState(
      claim: _state.claim,
      depots: [
        for (final d in _state.depots)
          if (d.marketId != marketId) d,
      ],
      removed: {
        ..._state.removed,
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

  bool applyJournal(
    Map<String, dynamic> json, {
    required void Function(ColonyClaimChange) onClaim,
  }) {
    // Ownership outlives the construction ship. Even a claim that has
    // already completed needs to be applied again on a journal replay.
    final event = json['event'];
    if (event == 'ColonisationSystemClaim' ||
        event == 'ColonisationSystemClaimRelease') {
      final system = _s(json['StarSystem']);
      final address = json['SystemAddress'];
      if (event == 'ColonisationSystemClaim') {
        if (system != null && address is int && address > 0) {
          _journalClaim = (system: system, address: address);
          onClaim((address: address, claimed: true));
        }
      } else {
        final name = _journalClaim?.system ?? _state.claim?.system;
        final prior = _journalClaim?.address ?? _state.claim?.address;
        final released =
            address ?? (system == null || system == name ? prior : null);
        if (released is int && released > 0) {
          if (released == prior) _journalClaim = null;
          onClaim((address: released, claimed: false));
        }
      }
    }
    final dock = _dock;
    final approach = _approach;
    return apply(json) ||
        !identical(dock, _dock) ||
        !identical(approach, _approach);
  }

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
      case 'ApproachSettlement':
        final id = json['MarketID'];
        final address = json['SystemAddress'];
        final position = _position(json);
        if (id is! int ||
            address is! int ||
            position == null ||
            !ConstructionDepot._prefix.hasMatch(_s(json['Name']) ?? '')) {
          break;
        }
        _approach = {
          for (final key in const [
            'MarketID',
            'SystemAddress',
            'BodyID',
            'Latitude',
            'Longitude',
          ])
            key: json[key],
        };
        final site = _depotOf(id);
        if (site != null &&
            site.systemAddress == address &&
            (site.position != position || site.parentId != position.body)) {
          _replace(
            site.copyWith(
              position: position,
              plan: site.plan.withParent(position.body),
            ),
          );
        }
      case 'Docked':
        _docked(json);
      case 'Location':
        if (json['Docked'] == true) {
          _docked(json);
        } else {
          _dock = null;
        }
      case 'Commander' ||
          'Undocked' ||
          'SupercruiseEntry' ||
          'FSDJump' ||
          'CarrierJump' ||
          'LoadGame' ||
          'Shutdown' ||
          'Died':
        _dock = null;
        _approach = null;
      case 'CompleteConstruction':
        final id = json['MarketID'] ?? _dock?['MarketID'];
        if (id is! int) break;
        final site = _depotOf(id);
        if (site == null || !site.active || at.isBefore(site.updated)) break;
        _finishSite(id, at, site.primaryPort, site.systemAddress, site.system);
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

  void _docked(final Map<String, dynamic> json, {bool restoring = false}) {
    _dock = null;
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
    Map<String, dynamic> details = const {};
    if (primaryPort ||
        json['StationType'] == 'SpaceConstructionDepot' ||
        json['StationType'] == 'PlanetaryConstructionDepot' ||
        (station != null && ConstructionDepot._prefix.hasMatch(station))) {
      details = <String, dynamic>{
        ...?d?._dockDetails,
        ...?_docks[marketId]?.details,
        if (json['DistFromStarLS'] case final num distance)
          'DistFromStarLS': distance,
        if (json['LandingPads'] case final Map<String, dynamic> pads)
          'LandingPads': pads,
        if (json['StationServices'] case final List<dynamic> services)
          'StationServices': services,
      };
      // Dock and depot can arrive in separate journal transactions.
      _dock = {
        ...details,
        for (final key in const [
          'timestamp',
          'MarketID',
          'StationName',
          'StationName_Localised',
          'StationType',
          'BodyID',
          'BodyType',
          'siteParent',
          'StarSystem',
          'SystemAddress',
        ])
          if (json[key] != null) key: json[key],
      };
    }
    final parent =
        (json['BodyType'] == 'Star' || json['BodyType'] == 'Planet') &&
            json['BodyID'] is int &&
            (json['BodyID'] as int) >= 0
        ? json['BodyID'] as int
        : json['siteParent'] as int?;
    _docks[marketId] = (
      details: details,
      parent: parent,
      station: station,
      system: system,
      address: address,
      primaryPort: primaryPort,
    );
    // A cached dock gives context to the next depot snapshot. Only a
    // fresh journal observation may replace a subsequent user edit.
    if (d == null || restoring) return;
    if (details.entries.every((e) => d._dockDetails[e.key] == e.value) &&
        (parent == null || d.parentId == parent) &&
        d._station == station &&
        d.system == system &&
        d.systemAddress == address &&
        d.primaryPort == primaryPort) {
      return;
    }
    _replace(
      d.copyWith(
        dockDetails: details,
        plan: parent == null ? d.plan : d.plan.withParent(parent),
        station: station,
        system: system,
        systemAddress: address,
        primaryPort: primaryPort,
      ),
    );
  }

  void _depot(final Map<String, dynamic> json, final DateTime at) {
    final id = json['MarketID'];
    if (id is! num || _transferred.contains(id)) return;
    final marketId = id.toInt();
    final old = _depotOf(marketId);
    final removed = _state.removed[marketId];
    if (removed != null) {
      if (!at.isAfter(removed)) return;
      // The game repeats depot snapshots while the player stays docked.
      if (_dock?['MarketID'] == marketId) {
        final arrived = DateTime.tryParse('${_dock?['timestamp']}');
        if (arrived != null && !arrived.isAfter(removed)) return;
      }
    }
    final names = _docks[marketId];
    final systemAddress = names?.address ?? old?.systemAddress;
    final position =
        _approach?['MarketID'] == marketId &&
            _approach?['SystemAddress'] == systemAddress
        ? _position(_approach)
        : null;
    final primaryPort = names?.primaryPort ?? old?.primaryPort ?? false;
    final complete = json['ConstructionComplete'] == true;
    if (old != null &&
        (at.isBefore(old.updated) || (at == old.updated && !complete))) {
      return;
    }
    if (old?.complete == true) return;
    if (complete) {
      _finishSite(
        marketId,
        at,
        primaryPort,
        systemAddress,
        names?.system ?? old?.system,
      );
      if (old != null) return;
    }
    final list = json['ResourcesRequired'];
    _replace(
      ConstructionDepot(
        marketId: marketId,
        updated: at,
        complete: complete,
        position: position ?? old?.position,
        dockDetails: old?._dockDetails ?? names?.details ?? const {},
        plan:
            old?.plan ??
            FacilityData(parentId: names?.parent ?? position?.body),
        station: names?.station ?? old?._station,
        system: names?.system ?? old?.system,
        systemAddress: systemAddress,
        primaryPort: primaryPort,
        progress: complete
            ? 1
            : json['ConstructionProgress'] is num
            ? (json['ConstructionProgress'] as num).toDouble()
            : old?.progress ?? 0,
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
      ).identify(),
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

  void _finishSite(
    int id,
    DateTime at,
    bool primary,
    int? address,
    String? system,
  ) {
    final claim = _state.claim;
    if (primary &&
        claim != null &&
        at.isAfter(claim.at) &&
        (claim.address != null && address != null
            ? claim.address == address
            : claim.system == system)) {
      _finishClaim(at);
    }
    final site = _depotOf(id);
    if (site != null && !site.complete) _replace(site.copyWith(finishedAt: at));
  }

  bool edit(int id, FacilityData data) {
    final site = _depotOf(id);
    if (site == null ||
        !data.valid ||
        (data.type != null && !facilityLayouts.containsKey(data.type)) ||
        (site.primaryPort && data.type != null && !canBePrimary(data.type))) {
      return false;
    }
    _replace(site.copyWith(plan: data));
    return true;
  }

  void transferred(int id) {
    _transferred.add(id);
    _state = ColonisationState(
      claim: _state.claim,
      removed: _state.removed,
      depots: [
        for (final site in _state.depots)
          if (site.marketId != id) site,
      ],
    );
  }

  void _finishClaim(final DateTime at) {
    _claimEndedAt = at;
    _state = ColonisationState(depots: _state.depots, removed: _state.removed);
  }

  /// Keep the cargo priority when a depot reports another snapshot.
  void _replace(final ConstructionDepot depot) {
    final all = [..._state.depots];
    final index = all.indexWhere((d) => d.marketId == depot.marketId);
    if (index < 0) {
      all.add(depot);
    } else {
      all[index] = depot;
    }
    _state = ColonisationState(
      claim: _state.claim,
      // Back by a newer word of its depot.
      removed: {
        for (final e in _state.removed.entries)
          if (e.key != depot.marketId) e.key: e.value,
      },
      depots: all,
    );
  }
}
