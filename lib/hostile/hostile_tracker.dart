import 'dart:async' show unawaited;

import 'package:edna/chat/chat_model.dart' show cleanCommanderName;
import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/hostile/commander_db.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Watches the journal for other commanders: who the player met, where, and
/// what they did, see [HostileRules]. Kept in memory and, once [attach]ed, in
/// a [CommanderDb], so that a hostile commander is still known next time.
///
/// Commanders of the player's wing are never counted as hostile. The friends
/// of the player are kept as the journal's `Friends` events tell, see
/// [Friend].
class HostileTracker {
  CommanderDb? _db;
  final Map<String, CommanderRecord> _commanders = {};
  final Map<String, Map<(int, EncounterKind), Encounter>> _encounters = {};
  final Map<String, NearbyCommander> _nearby = {};
  final Map<String, Friend> _friends = {};
  final Set<String> _wing = {};
  String? _own;
  String? _system;

  final _report = StateBlock<HostileReport>(
    const HostileReport(),
    (v) => v.toJson(),
  );

  /// The hostile commanders, and who is around.
  HostileReport get report => _report.value;

  /// What the journal told about [name], `null` if the player never met them.
  CommanderRecord? commander(final String name) =>
      _commanders[commanderKey(name)];

  /// Keeps what is learned in [db] from now on, and adds what [db] remembers.
  Future<bool> attach(final CommanderDb db) async {
    final commanders = await db.commanders();
    final encounters = await db.encounters();
    for (final c in commanders) {
      final mine = _commanders[c.key];
      _commanders[c.key] = mine == null
          ? c
          : c.seen(
              at: mine.lastSeen,
              system: mine.lastSystem,
              ship: mine.ship,
              rank: mine.rank,
            );
    }
    // What was learned before the database was open goes into it.
    final known = {for (final e in encounters) (e.key, _id(e))};
    for (final list in _encounters.values) {
      for (final e in list.values) {
        if (!known.contains((e.key, _id(e)))) _write(db.add(e));
      }
    }
    for (final c in _commanders.values) {
      _write(db.put(c));
    }
    for (final e in encounters) {
      (_encounters[e.key] ??= {})[_id(e)] = e;
    }
    // Who was online then says nothing about now.
    for (final f in await db.friends()) {
      _friends.putIfAbsent(commanderKey(f.name), () => _unknown(f));
    }
    for (final f in _friends.values) {
      _write(db.putFriend(f));
    }
    _db = db;
    return _update();
  }

  /// Who is around and online now. Those met before are in the database.
  Map<String, Object?> toJson() => {
    'own': ?_own,
    'system': ?_system,
    'wing': [..._wing],
    'nearby': [for (final n in _nearby.values) n.toJson()],
    'friends': [for (final f in _friends.values) f.toJson()],
  };

  void restore(final Object? json) {
    final saved = json! as Map;
    _own = saved['own'] as String?;
    _system = saved['system'] as String?;
    _wing
      ..clear()
      ..addAll((saved['wing'] as List).cast());
    _nearby.clear();
    for (final n in saved['nearby'] as List) {
      final commander = NearbyCommander.tryFromJson(n)!;
      _nearby[commanderKey(commander.name)] = commander;
    }
    for (final f in saved['friends'] as List) {
      final friend = Friend.tryFromJson(f)!;
      _friends[commanderKey(friend.name)] = friend;
    }
    _update();
  }

  static (int, EncounterKind) _id(final Encounter e) =>
      (e.at.millisecondsSinceEpoch, e.kind);

  void _write(final Future<void> f) => unawaited(
    f.catchError(
      (final Object error) =>
          debugPrint('E.D.N.A.: commander database write failed: $error'),
    ),
  );

  /// Whether [raw] names a commander rather than an NPC: the game decorates
  /// their names, or writes `Cmdr` before them.
  static bool _isCommander(final String raw) =>
      raw.startsWith(r'$cmdr_decorate') ||
      RegExp(r'^cmdr\s', caseSensitive: false).hasMatch(raw);

  static String? _string(final Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  /// Takes [json], a journal event; returns whether [report] changed.
  bool apply(final Map<String, dynamic> json) {
    final at =
        DateTime.tryParse('${json['timestamp']}')?.toUtc() ??
        DateTime.now().toUtc();
    switch (json['event']) {
      case 'Commander':
        _own = commanderKey(_string(json['Name']) ?? '');
        return false;
      case 'LoadGame':
        _own = commanderKey(_string(json['Commander']) ?? '');
        // Logged in anew - perhaps in another mode or group: nobody of
        // before is known to be around.
        return _leave();
      case 'Shutdown':
        return _leave();
      case 'Friends':
        final name = _string(json['Name']);
        if (name == null) return false;
        final status = switch (json['Status']) {
          'Online' => FriendStatus.online,
          'Offline' => FriendStatus.offline,
          'Requested' => FriendStatus.requested,
          'Added' => FriendStatus.unknown,
          _ => null,
        };
        // Declined or Lost: no friend (any more).
        if (status == null) return _forgetFriend(name);
        final friend = Friend(name: name, status: status, at: at);
        _friends[commanderKey(name)] = friend;
        if (_db case final db?) _write(db.putFriend(friend));
        return _update();
      case 'Location' || 'FSDJump' || 'CarrierJump':
        final system = _string(json['StarSystem']);
        if (system == null || system == _system) return false;
        _system = system;
        _nearby.clear();
        return _update();
      case 'WingJoin':
        _wing
          ..clear()
          ..addAll([
            for (final o
                in json['Others'] is List ? json['Others'] as List : [])
              if (_string(o is Map ? o['Name'] : o) case final n?)
                commanderKey(cleanCommanderName(n)),
          ]);
        return false;
      case 'WingAdd':
        if (_string(json['Name']) case final n?) {
          _wing.add(commanderKey(cleanCommanderName(n)));
        }
        return false;
      case 'WingLeave':
        _wing.clear();
        return false;
      case 'Died':
        final killers = [
          if (_string(json['KillerName']) case final n?)
            (n, _string(json['KillerShip']), _string(json['KillerRank'])),
          if (json['Killers'] is List)
            for (final k in json['Killers'] as List)
              if (k is Map && _string(k['Name']) != null)
                (_string(k['Name'])!, _string(k['Ship']), _string(k['Rank'])),
        ];
        var changed = false;
        for (final (raw, ship, rank) in killers) {
          if (!_isCommander(raw)) continue;
          final name = cleanCommanderName(raw);
          _see(name, at, ship: ship, rank: rank);
          _add(name, at, EncounterKind.killedYou, detail: ship);
          changed = true;
        }
        return changed && _update();
      case 'Interdicted':
        final raw = _string(json['Interdictor']);
        if (json['IsPlayer'] != true || raw == null) return false;
        final name = cleanCommanderName(raw);
        _see(name, at, rank: _string(json['CombatRank']));
        _add(name, at, EncounterKind.interdictedYou);
        return _update();
      case 'CrimeVictim':
        final raw = _string(json['Offender']);
        if (raw == null || raw.startsWith(r'$') && !_isCommander(raw)) {
          return false;
        }
        final name = cleanCommanderName(raw);
        _see(name, at);
        _add(
          name,
          at,
          EncounterKind.crimeAgainstYou,
          detail: _string(json['CrimeType']),
        );
        return _update();
      case 'PVPKill':
        if (_string(json['Victim']) case final raw?) {
          _add(cleanCommanderName(raw), at, EncounterKind.youProvoked);
          return _update();
        }
        return false;
      case 'CommitCrime':
        // NPCs are victims far more often than commanders: only those met
        // before count, e.g. by targeting them.
        final raw = _string(json['Victim']);
        if (raw == null) return false;
        final name = cleanCommanderName(raw);
        if (!_commanders.containsKey(commanderKey(name))) return false;
        _add(
          name,
          at,
          EncounterKind.youProvoked,
          detail: _string(json['CrimeType']),
        );
        return _update();
      case 'ShipTargeted':
        final raw = _string(json['PilotName']);
        if (json['TargetLocked'] != true || raw == null || !_isCommander(raw)) {
          return false;
        }
        _see(
          cleanCommanderName(raw),
          at,
          ship: _string(json['Ship_Localised']) ?? _string(json['Ship']),
          rank: _string(json['PilotRank']),
        );
        return _update();
      case 'ReceiveText':
        final raw = _string(json['From']);
        if (json['Channel'] != 'local' || raw == null || !_isCommander(raw)) {
          return false;
        }
        _see(cleanCommanderName(raw), at);
        return _update();
    }
    return false;
  }

  /// Forgets who is around and where: the game was left or loaded anew.
  bool _leave() {
    _system = null;
    _forgetPresence();
    return _update();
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

  /// No longer lists [name] as a friend: removed in the game, or by the
  /// player. Returns whether [report] changed.
  /// Takes the `Friends` events of journals read anew - all of them, or
  /// those written while E.D.N.A. did not run - for who became or stopped
  /// being a friend. Who was online then says nothing about now: friends
  /// found are of unknown status, or still asked if a request was the last
  /// word. What is known from a later event stays. Returns whether [report]
  /// changed.
  bool takeOldFriends(final Iterable<Map<String, dynamic>> events) {
    final last = <String, (String, String, DateTime)>{};
    for (final e in events) {
      final name = _string(e['Name']);
      final at = DateTime.tryParse('${e['timestamp']}')?.toUtc();
      final status = e['Status'];
      if (name == null || at == null || status is! String) continue;
      final key = commanderKey(name);
      final before = last[key];
      if (before == null || !at.isBefore(before.$3)) {
        last[key] = (name, status, at);
      }
    }
    var changed = false;
    for (final MapEntry(:key, value: (name, status, at)) in last.entries) {
      final known = _friends[key];
      if (known != null && !known.at.isBefore(at)) continue;
      switch (status) {
        case 'Declined' || 'Lost':
          if (known == null) continue;
          _friends.remove(key);
          if (_db case final db?) _write(db.deleteFriend(name));
        case 'Online' || 'Offline' || 'Added' || 'Requested':
          // A friend already: as the newer events say.
          if (known != null) continue;
          final friend = Friend(
            name: name,
            status: status == 'Requested'
                ? FriendStatus.requested
                : FriendStatus.unknown,
            at: at,
          );
          _friends[key] = friend;
          if (_db case final db?) _write(db.putFriend(friend));
        default:
          continue;
      }
      changed = true;
    }
    return changed && _update();
  }

  /// Removed in the game, or a request declined.
  bool _forgetFriend(final String name) {
    if (_friends.remove(commanderKey(name)) == null) return false;
    if (_db case final db?) _write(db.deleteFriend(name));
    return _update();
  }

  /// [name] was noticed at [at], in the current system.
  void _see(
    final String name,
    final DateTime at, {
    final String? ship,
    final String? rank,
  }) {
    final key = commanderKey(name);
    if (key.isEmpty || key == _own) return;
    final before = _commanders[key];
    final record = (before ?? CommanderRecord(name: name, lastSeen: at)).seen(
      at: at,
      system: _system,
      ship: ship,
      rank: rank,
    );
    _commanders[key] = record;
    if (_db case final db?) _write(db.put(record));
    final last = _nearby[key];
    if (last == null || at.isAfter(last.seen)) {
      _nearby[key] = NearbyCommander(
        name: record.name,
        seen: at,
        ship: ship ?? last?.ship,
        rank: rank ?? last?.rank,
      );
    }
  }

  void _add(
    final String name,
    final DateTime at,
    final EncounterKind kind, {
    final String? detail,
  }) {
    final key = commanderKey(name);
    if (key.isEmpty || key == _own || _wing.contains(key)) return;
    final e = Encounter(
      name: name,
      at: at,
      kind: kind,
      system: _system,
      detail: detail,
    );
    final list = _encounters[key] ??= {};
    if (list.containsKey(_id(e))) return;
    list[_id(e)] = e;
    if (_db case final db?) _write(db.add(e));
  }

  /// Forgets that [name] is hostile: what happened until [at] no longer
  /// counts. Returns whether [report] changed.
  bool clear(final String name, final DateTime at) {
    final key = commanderKey(name);
    final before = _commanders[key];
    if (before == null) return false;
    final after = before.cleared(at);
    _commanders[key] = after;
    if (_db case final db?) _write(db.put(after));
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
    _wing.clear();
    _system = null;
    _own = null;
    return _update();
  }
}
