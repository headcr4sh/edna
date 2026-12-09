import 'dart:io' show File;

import 'package:edna/data/kept_json_file.dart';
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
/// ended. The journal only reaches back a session or two, so the visits can
/// be kept in a file (see [load]); events older than the kept visit of their
/// system change nothing, which makes reading the journal again harmless.
class FactionWatch {
  FactionWatch({final File? file})
    : _kept = file == null ? null : KeptJsonFile(file);

  final KeptJsonFile? _kept;

  /// How many systems are remembered, the latest visits.
  static const keep = 1000;

  final Map<String, _Visit> _visits = {};

  /// Events which came while [load] was reading.
  List<Map<String, dynamic>>? _held;

  void clear() => _visits.clear();

  /// The states of a faction: its active states, or else its main state.
  static List<String> _statesOf(final SystemFaction f) =>
      (f.active.isNotEmpty ? f.active : [?f.state]).toSet().toList()..sort();

  /// Reads the kept visits; returns the changes of the events [apply] held
  /// back meanwhile.
  Future<List<FactionChange>> load() async {
    final kept = _kept;
    if (kept == null) return const [];
    final held = _held = [];
    try {
      final json = await kept.read();
      if (json is Map) {
        for (final e in json.entries) {
          final v = e.value;
          final at = v is Map ? DateTime.tryParse('${v['at']}') : null;
          final states = v is Map ? v['states'] : null;
          if (at == null || states is! Map) continue;
          // A visit of this run is newer than the file.
          final now = _visits['${e.key}'];
          if (now != null && now.at.isAfter(at)) continue;
          _visits['${e.key}'] = (
            at: at,
            states: {
              for (final s in states.entries)
                if (s.value is List)
                  '${s.key}': [
                    for (final x in s.value as List)
                      if (x is String) x,
                  ],
            },
          );
        }
      }
    } finally {
      _held = null;
    }
    return [for (final json in held) ...apply(json)];
  }

  void _save() => _kept?.write({
    for (final e in _visits.entries)
      e.key: {
        'at': e.value.at.toUtc().toIso8601String(),
        'states': e.value.states,
      },
  });

  /// Waits for the visits to be written, for tests.
  Future<void> get saved => _kept?.written ?? Future.value();

  /// Takes the journal event [json] into account: a jump, a location or a
  /// carrier jump; returns what changed since the last visit of its system.
  List<FactionChange> apply(final Map<String, dynamic> json) {
    if (_held case final held?) {
      held.add(json);
      return const [];
    }
    final event = json['event'];
    if (event != 'FSDJump' && event != 'Location' && event != 'CarrierJump') {
      return const [];
    }
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return const [];
    final politics = PowerplayTracker.politicsOf(json, at);
    // Nobody lives there: nothing to watch.
    if (politics == null || politics.factions.isEmpty) return const [];
    final last = _visits[politics.system];
    if (last != null && !at.isAfter(last.at)) return const [];
    final now = {for (final f in politics.factions) f.name: _statesOf(f)};
    _visits.remove(politics.system);
    _visits[politics.system] = (at: at, states: now);
    if (_visits.length > keep) {
      final oldest = _visits.entries.reduce(
        (a, b) => a.value.at.isBefore(b.value.at) ? a : b,
      );
      _visits.remove(oldest.key);
    }
    _save();
    if (last == null) return const [];
    return [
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
  }
}
