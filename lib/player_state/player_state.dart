import 'package:edna/cargo/cargo_model.dart' show CargoTracker;
import 'package:edna/codex/codex_log.dart' show CodexTracker;
import 'package:edna/commander/commander.dart' show CommanderTracker;
import 'package:edna/commander/equipment.dart' show EquipmentTracker;
import 'package:edna/commander/statistics_tracker.dart' show StatisticsTracker;
import 'package:edna/community/community_goals.dart' show CommunityGoalTracker;
import 'package:edna/crime/crime_tracker.dart' show CrimeTracker;
import 'package:edna/earnings/earnings_tracker.dart' show EarningsTracker;
import 'package:edna/exploration/exploration_tracker.dart'
    show ExplorationTracker;
import 'package:edna/fleet/fleet_manifest.dart';
import 'package:edna/materials/locker_tracker.dart';
import 'package:edna/materials/material_tracker.dart';
import 'package:edna/mining/mining_tracker.dart' show MiningTracker;
import 'package:edna/missions/mission_tracker.dart';
import 'package:edna/news/local_news.dart' show LocalNewsTracker;
import 'package:edna/player_state/place.dart' show PlaceTracker;
import 'package:edna/player_state/state_table.dart';
import 'package:edna/powerplay/faction_watch.dart' show FactionWatch;
import 'package:edna/powerplay/powerplay_tracker.dart' show PowerplayTracker;
import 'package:edna/ship/ship_tracker.dart';
import 'package:edna/station/station_services.dart' show StationServicesTracker;

/// What a [PlayerState] is made of.
enum PlayerPart {
  commander,
  place,
  statistics,
  ship,
  cargo,
  fleet,
  materials,
  locker,
  equipment,
  missions,
  exploration,
  crime,
  powerplay,
  codex,
  factions,
  news,
  goals,
  station,
  mining,
  earnings,
}

/// Folds the journal into a part of the state, and says in which tables it
/// is kept.
final class StatePart {
  const StatePart({
    required this.tables,
    required this.events,
    required this.apply,
    required this.toJson,
    required this.restore,
    required this.clear,
    this.merge,
  });

  final List<StateTable> tables;

  /// The journal events [apply] makes something of.
  final Set<String> events;

  /// Takes an event, returns whether there is something new to show.
  final bool Function(Map<String, dynamic> json, Map<String, dynamic>? file)
  apply;

  /// All that is needed to go on after a restart, see [restore].
  final Object? Function() toJson;
  final void Function(Object? json) restore;
  final void Function() clear;

  /// Adds what an older version of E.D.N.A. saved. A part which has this also
  /// takes the same event twice without harm: when all journals are read again,
  /// it keeps what came from journals which are gone.
  final void Function(Object? json)? merge;
}

/// What the journal says about one commander: each part is kept in tables of
/// `galaxy.db`, and goes on from there after a restart.
class PlayerState {
  final CommanderTracker commander = CommanderTracker();
  final PlaceTracker place = PlaceTracker();
  final StatisticsTracker statistics = StatisticsTracker();
  final ShipTracker ship = ShipTracker();
  final CargoTracker cargo = CargoTracker();
  FleetManifest fleet = FleetManifest();
  final MaterialTracker materials = MaterialTracker();
  final LockerTracker locker = LockerTracker();
  final EquipmentTracker equipment = EquipmentTracker();
  final MissionTracker missions = MissionTracker();
  final ExplorationTracker exploration = ExplorationTracker();
  final CrimeTracker crime = CrimeTracker();
  final PowerplayTracker powerplay = PowerplayTracker();
  final CodexTracker codex = CodexTracker();
  final FactionWatch factions = FactionWatch();
  final LocalNewsTracker news = LocalNewsTracker();
  final CommunityGoalTracker goals = CommunityGoalTracker();
  final StationServicesTracker station = StationServicesTracker();
  final MiningTracker mining = MiningTracker();
  final EarningsTracker earnings = EarningsTracker();

  late final Map<PlayerPart, StatePart> parts = {
    PlayerPart.commander: StatePart(
      tables: CommanderTracker.tables,
      events: CommanderTracker.events,
      apply: (json, _) => commander.apply(json),
      toJson: () => commander.commander?.toJson(),
      restore: (json) => commander.restore(json, name: _name, fid: _fid),
      clear: commander.clear,
    ),
    PlayerPart.place: StatePart(
      tables: PlaceTracker.tables,
      events: PlaceTracker.events,
      apply: (json, _) => place.apply(json),
      toJson: place.toJson,
      restore: place.restore,
      clear: place.clear,
    ),
    PlayerPart.statistics: StatePart(
      tables: StatisticsTracker.tables,
      events: StatisticsTracker.events,
      apply: (json, _) => statistics.apply(json),
      toJson: statistics.toJson,
      restore: statistics.restore,
      clear: statistics.clear,
    ),
    PlayerPart.ship: StatePart(
      tables: ShipTracker.tables,
      events: ShipTracker.events,
      apply: (json, file) => ship.apply(json, companion: file),
      toJson: ship.toJson,
      restore: ship.restore,
      clear: ship.clear,
    ),
    PlayerPart.cargo: StatePart(
      tables: CargoTracker.tables,
      events: CargoTracker.events,
      apply: (json, file) => cargo.apply(json, companion: file),
      toJson: cargo.toJson,
      restore: cargo.restore,
      clear: cargo.clear,
    ),
    PlayerPart.fleet: StatePart(
      tables: FleetManifest.tables,
      events: FleetManifest.events,
      apply: (json, _) {
        fleet.apply(json);
        return true;
      },
      toJson: () => fleet.toJson(),
      restore: (json) => fleet = FleetManifest((json! as Map).cast()),
      clear: () => fleet = FleetManifest(),
    ),
    PlayerPart.materials: StatePart(
      tables: MaterialTracker.tables,
      events: MaterialTracker.events,
      apply: (json, _) => materials.apply(json),
      toJson: materials.toJson,
      restore: materials.restore,
      clear: materials.clear,
    ),
    PlayerPart.locker: StatePart(
      tables: LockerTracker.tables,
      events: LockerTracker.events,
      apply: (json, file) => locker.apply(json, companion: file),
      toJson: () => locker.state.toJson(),
      restore: locker.restore,
      clear: locker.clear,
    ),
    PlayerPart.equipment: StatePart(
      tables: EquipmentTracker.tables,
      events: EquipmentTracker.events,
      apply: (json, _) => equipment.apply(json),
      toJson: equipment.toJson,
      restore: equipment.restore,
      clear: equipment.clear,
    ),
    PlayerPart.missions: StatePart(
      tables: MissionTracker.tables,
      events: MissionTracker.events,
      apply: (json, _) => missions.apply(json),
      toJson: missions.toJson,
      restore: missions.restore,
      clear: missions.clear,
    ),
    PlayerPart.exploration: StatePart(
      tables: ExplorationTracker.tables,
      events: ExplorationTracker.events,
      apply: (json, _) => exploration.apply(json),
      toJson: exploration.toJson,
      restore: exploration.restore,
      clear: exploration.clear,
    ),
    PlayerPart.crime: StatePart(
      tables: CrimeTracker.tables,
      events: CrimeTracker.events,
      apply: (json, _) => crime.apply(json),
      toJson: crime.toJson,
      restore: crime.restore,
      clear: crime.clear,
    ),
    PlayerPart.powerplay: StatePart(
      tables: PowerplayTracker.tables,
      events: PowerplayTracker.events,
      apply: (json, _) => powerplay.apply(json),
      toJson: () => powerplay.state.toJson(),
      restore: powerplay.restore,
      clear: powerplay.clear,
    ),
    PlayerPart.codex: StatePart(
      tables: CodexTracker.tables,
      events: CodexTracker.events,
      apply: (json, _) => codex.apply(json),
      toJson: codex.toJson,
      restore: codex.restore,
      merge: codex.merge,
      clear: codex.clear,
    ),
    PlayerPart.factions: StatePart(
      tables: FactionWatch.tables,
      events: FactionWatch.events,
      apply: (json, _) => factions.apply(json),
      toJson: factions.toJson,
      restore: factions.restore,
      merge: factions.merge,
      clear: factions.clear,
    ),
    PlayerPart.news: StatePart(
      tables: LocalNewsTracker.tables,
      events: LocalNewsTracker.events,
      apply: (json, _) => news.apply(json),
      toJson: news.toJson,
      restore: news.restore,
      clear: news.clear,
    ),
    PlayerPart.goals: StatePart(
      tables: CommunityGoalTracker.tables,
      events: CommunityGoalTracker.events,
      apply: (json, _) => goals.apply(json),
      toJson: goals.toJson,
      restore: goals.restore,
      clear: goals.clear,
    ),
    PlayerPart.station: StatePart(
      tables: StationServicesTracker.tables,
      events: StationServicesTracker.events,
      apply: (json, file) => station.apply(json, companion: file),
      toJson: station.toJson,
      restore: station.restore,
      clear: station.clear,
    ),
    PlayerPart.mining: StatePart(
      tables: MiningTracker.tables,
      events: MiningTracker.events,
      apply: (json, _) => mining.apply(json),
      toJson: mining.toJson,
      restore: mining.restore,
      clear: mining.clear,
    ),
    PlayerPart.earnings: StatePart(
      tables: EarningsTracker.tables,
      events: EarningsTracker.events,
      apply: (json, _) => earnings.apply(
        json,
        ownCarrierMarketId: fleet.carrierId,
        place: place.place,
      ),
      toJson: earnings.toJson,
      restore: earnings.restore,
      clear: earnings.clear,
    ),
  };

  static final _listeners = _indexEvents();

  /// The events any part makes something of.
  static final Set<String> events = _listeners.keys.toSet();

  static Map<String, List<PlayerPart>> _indexEvents() {
    final result = <String, List<PlayerPart>>{};
    for (final MapEntry(key: name, value: part)
        in PlayerState().parts.entries) {
      for (final event in part.events) {
        (result[event] ??= []).add(name);
      }
    }
    return result;
  }

  /// All tables, in the order of the parts.
  static final List<StateTable> tables = [
    for (final part in PlayerState().parts.values) ...part.tables,
  ];

  /// When what this is made from was first read, see `PlayerStates.since`.
  int? built;

  /// The times of the first and the last event taken: what adds up over many
  /// sessions - data not sold yet - counts since the first.
  DateTime? first;
  DateTime? last;

  /// The parts to save: an event told something about them.
  final Set<PlayerPart> _pending = {};

  /// What is only added to the database, until it is there.
  final List<(String, List<Object?>)> _history = [];

  /// The rows in the database.
  final Map<PlayerPart, StateRows> _saved = {};

  /// Takes the event [json], with the content of the file it announces;
  /// returns the parts which have something new to show.
  Set<PlayerPart> apply(
    final Map<String, dynamic> json, [
    final Map<String, dynamic>? file,
  ]) {
    final event = json['event'];
    final listeners = _listeners[event];
    if (listeners == null) return const {};
    if (DateTime.tryParse('${json['timestamp']}')?.toUtc() case final at?) {
      first ??= at;
      last = at;
    }
    final changed = <PlayerPart>{};
    for (final name in listeners) {
      _pending.add(name);
      if (parts[name]!.apply(json, file)) changed.add(name);
    }
    if (last case final at?) earnings.reached(at);
    return changed;
  }

  /// The commander plays in a new log, or again after another one did.
  void logIn() {
    earnings.logIn();
    _pending.add(PlayerPart.earnings);
  }

  /// See [EarningsTracker.logOut].
  void logOut() {
    earnings.logOut();
    _pending.add(PlayerPart.earnings);
  }

  /// Takes [json] over, as an older version of E.D.N.A. saved it, see
  /// [StatePart.merge].
  void takeOver(final PlayerPart name, final Object? json) {
    final part = parts[name]!;
    (part.merge ?? part.restore)(json);
    _pending.add(name);
  }

  /// The carrier [market] is gone, which no event tells. Returns whether it
  /// was known.
  bool forgetCarrier(final int market) {
    if (!fleet.forgetCarrier(market)) return false;
    _pending.add(PlayerPart.fleet);
    return true;
  }

  /// Forgets what is made anew from all journals; what is saved of it goes
  /// with the next save.
  void clear() {
    for (final MapEntry(key: name, value: part) in parts.entries) {
      if (part.merge != null) continue;
      part.clear();
      _pending.add(name);
    }
    first = last = null;
  }

  String? _name;
  String? _fid;

  /// Goes on from the [rows] of the database, by table, for the commander with
  /// this [name] and [fid].
  void restore(final StateRows rows, {final String? name, final String? fid}) {
    _name = name;
    _fid = fid;
    _pending.clear();
    for (final MapEntry(key: name, value: part) in parts.entries) {
      final own = _saved[name] = {
        for (final table in part.tables)
          for (final (t, _) in table.withKeys()) t.name: {...?rows[t.name]},
      };
      part.restore(decode(part.tables, own));
    }
  }

  /// What is to be written, `null` if nothing is. The state goes on meanwhile:
  /// it is saved once [StateChanges.saved] is called.
  StateChanges? get changes {
    if (_pending.isEmpty) return null;
    final names = Set.of(_pending);
    _pending.clear();
    // Visits can include thousands of faction rows. Only rebuild the
    // systems touched since the last checkpoint, including evicted ones.
    final updated = names.contains(PlayerPart.factions)
        ? factions.takeUpdatedSystems()
        : const <int>{};
    final next = {
      for (final name in names)
        if (name != PlayerPart.factions)
          name: _encode(parts[name]!)
        else if (updated.isNotEmpty)
          name: _encode(parts[name]!, factions.toJson(systems: updated)),
    };
    final changes = StateChanges._(
      onSaved: () {
        final visits = next.remove(PlayerPart.factions);
        if (visits != null) {
          final saved = _saved[PlayerPart.factions] ??= {};
          for (final table in visits.keys) {
            (saved[table] ??= {})
              ..removeWhere((_, row) => updated.contains(row.first))
              ..addAll(visits[table]!);
          }
        }
        _saved.addAll(next);
        _history.clear();
      },
      onFailed: () {
        _pending.addAll(names);
        factions.retrySystems(updated);
      },
    );
    for (final MapEntry(key: name, value: rows) in next.entries) {
      for (final table in parts[name]!.tables) {
        for (final (t, keys) in table.withKeys()) {
          changes._compare(
            t,
            keys,
            _saved[name]?[t.name] ?? const {},
            rows[t.name]!,
            name == PlayerPart.factions ? updated : null,
          );
        }
      }
    }
    changes.statements.addAll(
      _history
        ..addAll(earnings.takeHistory())
        ..addAll(codex.takeFinds()),
    );
    return changes;
  }

  static StateRows _encode(final StatePart part, [Object? subset]) {
    final json = subset ?? part.toJson();
    final rows = <String, Map<String, List<Object?>>>{
      for (final table in part.tables)
        for (final (t, _) in table.withKeys()) t.name: {},
    };
    for (final table in part.tables) {
      table.encode(json, rows);
    }
    return rows;
  }

  /// The JSON of the [rows]: that of the only table, or of all together.
  static Object? decode(final List<StateTable> tables, final StateRows rows) {
    if (tables.length == 1 && tables.single.at.isEmpty) {
      return tables.single.decode(rows);
    }
    final json = <String, Object?>{};
    for (final table in tables) {
      final value = table.decode(rows);
      if (value == null) continue;
      if (table.at.isEmpty) {
        json.addAll((value as Map).cast());
      } else {
        json[table.at] = value;
      }
    }
    return json;
  }
}

/// The rows which make the tables say what a [PlayerState] does.
final class StateChanges {
  StateChanges._({required this._onSaved, required this._onFailed});

  final void Function() _onSaved;
  final void Function() _onFailed;

  /// The statements, each with its values but for the commander, who comes
  /// first.
  final List<(String, List<Object?>)> statements = [];

  void saved() => _onSaved();

  /// Nothing was written: all of it is told again next time.
  void failed() => _onFailed();

  void _compare(
    final StateTable table,
    final List<String> keys,
    final Map<String, List<Object?>> before,
    final Map<String, List<Object?>> after,
    final Set<int>? updated,
  ) {
    for (final MapEntry(:key, value: row) in before.entries) {
      if (updated != null && !updated.contains(row.first)) continue;
      if (after.containsKey(key)) continue;
      statements.add((
        'DELETE FROM ${table.name} WHERE commander_id = ?'
            '${[for (final k in keys) ' AND $k = ?'].join()}',
        row.sublist(0, keys.length),
      ));
    }
    final names = table.names(keys);
    final insert =
        'INSERT OR REPLACE INTO ${table.name} (commander_id, '
        '${names.join(', ')}) VALUES (?${', ?' * names.length})';
    for (final MapEntry(:key, value: row) in after.entries) {
      if (!_same(before[key], row)) statements.add((insert, row));
    }
  }

  static bool _same(final List<Object?>? a, final List<Object?> b) {
    if (a == null) return false;
    for (var i = 0; i < b.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
