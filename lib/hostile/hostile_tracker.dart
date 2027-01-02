import 'dart:async' show unawaited;

import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/hostile/commander_db.dart';
import 'package:edna/hostile/encounter_tracker.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Who is around, which of them are hostile, see [HostileRules], and which
/// friends are online. What [EncounterTracker] makes of the events of this
/// session is shown at once; what it made of all journals comes from
/// `galaxy.db`, see [load].
class HostileTracker {
  CommanderDb? _db;
  final Map<String, CommanderRecord> _commanders = {};
  final Map<String, Map<(int, EncounterKind), Encounter>> _encounters = {};
  final Map<String, NearbyCommander> _nearby = {};
  final Map<String, Friend> _friends = {};

  /// The friends only `galaxy.db` told of.
  final Set<String> _kept = {};

  late final _journal = _SessionEncounters(this);
  bool _changed = false;

  final _report = StateBlock<HostileReport>(
    const HostileReport(),
    (v) => v.toJson(),
  );

  /// The hostile commanders, and who is around.
  HostileReport get report => _report.value;

  /// What the journal told about [name], `null` if the player never met them.
  CommanderRecord? commander(final String name) =>
      _commanders[commanderKey(name)];

  /// Adds what [db] keeps of the journals. What this session told and is not
  /// saved yet stays. Clearing a commander is kept there from now on.
  Future<bool> load(final CommanderDb db) async {
    final commanders = await db.commanders();
    final encounters = await db.encounters();
    final friends = await db.friends();
    for (final c in commanders) {
      final mine = _commanders[c.key];
      if (mine == null) {
        _commanders[c.key] = c;
        continue;
      }
      final both = c.seen(
        at: mine.lastSeen,
        system: mine.lastSystem,
        ship: mine.ship,
        rank: mine.rank,
      );
      final cleared = mine.clearedAt;
      _commanders[c.key] =
          cleared != null && (c.clearedAt?.isBefore(cleared) ?? true)
          ? both.cleared(cleared)
          : both;
    }
    for (final e in encounters) {
      (_encounters[e.key] ??= {})[_id(e)] = e;
    }
    _kept
      ..forEach(_friends.remove)
      ..clear();
    for (final f in friends) {
      final key = commanderKey(f.name);
      if (_friends.containsKey(key)) continue;
      // Who was online then says nothing about now.
      _friends[key] = _unknown(f);
      _kept.add(key);
    }
    _db = db;
    return _update();
  }

  /// Who is around and online now. Those met before are in the database.
  Map<String, Object?> toJson() => {
    'context': _journal.contextToJson(),
    'nearby': [for (final n in _nearby.values) n.toJson()],
    'friends': [
      for (final MapEntry(:key, :value) in _friends.entries)
        if (!_kept.contains(key)) value.toJson(),
    ],
  };

  void restore(final Object? json) {
    final saved = json! as Map;
    _journal.restoreContext(saved['context']);
    _nearby.clear();
    for (final n in saved['nearby'] as List) {
      final commander = NearbyCommander.tryFromJson(n)!;
      _nearby[commanderKey(commander.name)] = commander;
    }
    for (final f in saved['friends'] as List) {
      final friend = Friend.tryFromJson(f)!;
      _friends[commanderKey(friend.name)] = friend;
      _kept.remove(commanderKey(friend.name));
    }
    _update();
  }

  static (int, EncounterKind) _id(final Encounter e) =>
      (e.at.millisecondsSinceEpoch, e.kind);

  /// Takes [json], a journal event; returns whether [report] changed.
  bool apply(final Map<String, dynamic> json) {
    _changed = false;
    final before = _journal.system;
    _journal.apply(json);
    if (json['event'] == 'LoadGame' || json['event'] == 'Shutdown') {
      // Logged in anew - perhaps in another mode or group: nobody of before
      // is known to be around.
      _forgetPresence();
      _changed = true;
    } else if (_journal.system != before) {
      _nearby.clear();
      _changed = true;
    }
    return _changed && _update();
  }

  /// Forgets who is around and which friends are online: no longer known.
  void _forgetPresence() {
    _nearby.clear();
    _friends.updateAll((_, f) => _unknown(f));
  }

  /// [f], with what the game told in another session no longer counting.
  static Friend _unknown(final Friend f) =>
      f.status == FriendStatus.online || f.status == FriendStatus.offline
      ? Friend(name: f.name, status: FriendStatus.unknown, at: f.at)
      : f;

  /// Forgets that [name] is hostile: what happened until [at] no longer
  /// counts. Returns whether [report] changed.
  bool clear(final String name, final DateTime at) {
    final key = commanderKey(name);
    final before = _commanders[key];
    if (before == null) return false;
    final after = before.cleared(at);
    _commanders[key] = after;
    if (_db case final db?) {
      unawaited(
        db
            .put(after)
            .catchError(
              (final Object error) => debugPrint(
                'E.D.N.A.: commander database write failed: $error',
              ),
            ),
      );
    }
    return _update();
  }

  /// [clear]s every commander.
  bool clearAll(final DateTime at) {
    for (final h in report.hostiles) {
      clear(h.name, at);
    }
    return _update();
  }

  bool _update() {
    final hostiles = <HostileCommander>[];
    for (final MapEntry(key: key, value: list) in _encounters.entries) {
      final c = _commanders[key];
      final verdict = HostileRules.judge(list.values, clearedAt: c?.clearedAt);
      if (verdict == null) continue;
      hostiles.add(
        HostileCommander(
          name: c?.name ?? list.values.first.name,
          reason: verdict.$1,
          since: verdict.$2,
          lastSeen: c?.lastSeen,
          lastSystem: c?.lastSystem,
          ship: c?.ship,
        ),
      );
    }
    hostiles.sort((a, b) => b.since.compareTo(a.since));
    int rank(final Friend f) => switch (f.status) {
      FriendStatus.online => 0,
      FriendStatus.requested => 1,
      FriendStatus.offline || FriendStatus.unknown => 2,
    };
    return _report.update(
      HostileReport(
        friends: _friends.values.toList()
          ..sort((a, b) {
            final r = rank(a).compareTo(rank(b));
            return r != 0
                ? r
                : a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }),
        hostiles: hostiles,
        nearby: _nearby.values.toList()
          ..sort((a, b) => b.seen.compareTo(a.seen)),
      ),
    );
  }

  /// Forgets the session - the system, the wing and who is around - before
  /// the journal is read again. The commanders and encounters stay.
  bool resetSession() {
    _forgetPresence();
    _journal.clearContext();
    return _update();
  }
}

/// Shows what the running session tells right away; the journal import keeps
/// the same in `galaxy.db`.
final class _SessionEncounters extends EncounterTracker {
  _SessionEncounters(this._shown);

  final HostileTracker _shown;

  @override
  bool isKnown(final String key) => _shown._commanders.containsKey(key);

  @override
  void onSeen(
    final String name,
    final DateTime at, {
    final String? ship,
    final String? rank,
  }) {
    final key = commanderKey(name);
    final record =
        (_shown._commanders[key] ?? CommanderRecord(name: name, lastSeen: at))
            .seen(at: at, system: system, ship: ship, rank: rank);
    _shown._commanders[key] = record;
    final last = _shown._nearby[key];
    if (last == null || at.isAfter(last.seen)) {
      _shown._nearby[key] = NearbyCommander(
        name: record.name,
        seen: at,
        ship: ship ?? last?.ship,
        rank: rank ?? last?.rank,
      );
    }
    _shown._changed = true;
  }

  @override
  void onEncounter(final Encounter encounter) {
    (_shown._encounters[encounter.key] ??= {}).putIfAbsent(
      HostileTracker._id(encounter),
      () => encounter,
    );
    _shown._changed = true;
  }

  @override
  void onFriend(final Friend friend) {
    final key = commanderKey(friend.name);
    _shown._friends[key] = friend;
    _shown._kept.remove(key);
    _shown._changed = true;
  }

  @override
  void onFriendLost(final String name, final DateTime at) {
    final key = commanderKey(name);
    if (_shown._friends.remove(key) != null) _shown._changed = true;
    _shown._kept.remove(key);
  }
}
