import 'package:edna/player_state/state_table.dart';
import 'package:edna/powerplay/powerplay_tracker.dart';

/// What changed about one faction of a system since the player was last
/// there, see [FactionWatch].
final class FactionChange {
  const FactionChange({
    required this.at,
    required this.system,
    required this.faction,
    this.started = const [],
    this.ended = const [],
  });

  final DateTime at;
  final String system;
  final String faction;

  /// States the faction is in now and was not at the last visit, e.g.
  /// `CivilWar`.
  final List<String> started;

  /// States it was in at the last visit and is not now.
  final List<String> ended;
}

/// The states of the factions of a system at one visit.
typedef _Visit = ({DateTime at, Map<String, List<String>> states});

/// Remembers the states of the factions of every system the player visits,
/// and tells what changed when they come back: a war broke out, a boom
/// ended. Events older than the last visit of their system change nothing,
/// which makes reading the journal again harmless.
class FactionWatch {
  static const tables = [
    StateTable(
      'commander_faction_visit',
      {'at': 'at TEXT'},
      at: 'visits',
      index: 'system_address',
      keyed: true,
      children: [
        StateTable(
          'commander_faction_state',
          {'#': 'faction TEXT', '': 'states TEXT_LIST'},
          at: 'states',
          index: 'position',
        ),
      ],
    ),
  ];

  static const events = {'FSDJump', 'Location', 'CarrierJump'};

  /// How many systems are remembered, the latest visits.
  static const keep = 1000;

  /// How many [takeChanges] tells.
  static const _maxChanges = 100;

  /// By the address of the system.
  final Map<int, _Visit> _visits = {};
  List<FactionChange> _changes = [];

  // A visit changes the stored timestamp even if no faction changed.
  Set<int> _updated = {};

  Set<int> takeUpdatedSystems() {
    final systems = _updated;
    _updated = {};
    return systems;
  }

  void retrySystems(Set<int> systems) => _updated.addAll(systems);

  void clear() {
    _updated.addAll(_visits.keys);
    _visits.clear();
    _changes = [];
  }

  /// What changed since this was asked last, the latest visits.
  List<FactionChange> takeChanges() {
    final changes = _changes;
    _changes = [];
    return changes;
  }

  Map<String, Object?> toJson({Set<int>? systems}) => {
    'visits': {
      for (final key in systems ?? _visits.keys)
        if (_visits[key] case final v?)
          '$key': {'at': v.at.toIso8601String(), 'states': v.states},
    },
  };

  void restore(final Object? json) {
    clear();
    merge(json);
    _updated.clear();
  }

  /// Adds the visits of [json], see [toJson], unless there are later ones.
  void merge(final Object? json) {
    final visits = json is Map ? json['visits'] : null;
    if (visits is! Map) return;
    for (final MapEntry(:key, value: v) in visits.entries) {
      final address = int.tryParse('$key');
      final at = v is Map ? DateTime.tryParse('${v['at']}') : null;
      final states = v is Map ? v['states'] : null;
      if (address == null || at == null || states is! Map) continue;
      if (_visits[address] case final known? when known.at.isAfter(at)) {
        continue;
      }
      _updated.add(address);
      _visits[address] = (
        at: at,
        states: {
          for (final s in states.entries)
            if (s.value case final List<Object?> names)
              '${s.key}': [...names.whereType<String>()],
        },
      );
    }
  }

  /// The states of a faction: its active states, or else its main state.
  static List<String> _statesOf(final SystemFaction f) =>
      (f.active.isNotEmpty ? f.active : [?f.state]).toSet().toList()..sort();

  /// Takes the journal event [json] into account: a jump, a location or a
  /// carrier jump; returns whether something changed since the last visit of
  /// its system, see [takeChanges].
  bool apply(final Map<String, dynamic> json) {
    if (!events.contains(json['event'])) return false;
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    final address = json['SystemAddress'];
    if (at == null || address is! int) return false;
    final politics = PowerplayTracker.politicsOf(json, at);
    // Nobody lives there: nothing to watch.
    if (politics == null || politics.factions.isEmpty) return false;
    final last = _visits[address];
    if (last != null && !at.isAfter(last.at)) return false;
    final now = {for (final f in politics.factions) f.name: _statesOf(f)};
    _updated.add(address);
    _visits[address] = (at: at, states: now);
    if (_visits.length > keep) {
      final oldest = _visits.entries
          .reduce((a, b) => a.value.at.isBefore(b.value.at) ? a : b)
          .key;
      _visits.remove(oldest);
      _updated.add(oldest);
    }
    if (last == null) return false;
    final changes = [
      for (final e in now.entries)
        // A faction new to the system has no states to compare.
        if (last.states[e.key] case final before?)
          if (FactionChange(
                at: at,
                system: politics.system,
                faction: e.key,
                started: [
                  for (final s in e.value)
                    if (!before.contains(s)) s,
                ],
                ended: [
                  for (final s in before)
                    if (!e.value.contains(s)) s,
                ],
              )
              case final change
              when change.started.isNotEmpty || change.ended.isNotEmpty)
            change,
    ];
    if (changes.isEmpty) return false;
    _changes.addAll(changes);
    if (_changes.length > _maxChanges) {
      _changes.removeRange(0, _changes.length - _maxChanges);
    }
    return true;
  }
}
