import 'dart:io' show Directory, File;

import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/data/edna_database.dart' show EdnaDatabase;
import 'package:edna/hostile/encounter_tracker.dart' show JournalEncounters;
import 'package:edna/hostile/hostile_model.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show ConflictAlgorithm, Database, DatabaseExecutor;

/// What the journal told about another commander, the last time the player
/// met them.
final class CommanderRecord {
  const CommanderRecord({
    required this.name,
    required this.lastSeen,
    this.firstSeen,
    this.lastSystem,
    this.ship,
    this.rank,
    this.clearedAt,
  });

  final String name;
  final DateTime? firstSeen;
  final DateTime lastSeen;
  final String? lastSystem;
  final String? ship;

  /// Their combat rank, as the game names it.
  final String? rank;

  /// When the player cleared them: what happened before does not count.
  final DateTime? clearedAt;

  String get key => commanderKey(name);

  /// This record, seen again at [at] in [system].
  CommanderRecord seen({
    required final DateTime at,
    final String? system,
    final String? ship,
    final String? rank,
  }) => CommanderRecord(
    name: name,
    firstSeen: firstSeen ?? at,
    lastSeen: at.isAfter(lastSeen) ? at : lastSeen,
    lastSystem: at.isBefore(lastSeen) ? lastSystem : system ?? lastSystem,
    ship: at.isBefore(lastSeen) ? this.ship : ship ?? this.ship,
    rank: at.isBefore(lastSeen) ? this.rank : rank ?? this.rank,
    clearedAt: clearedAt,
  );

  CommanderRecord cleared(final DateTime at) => CommanderRecord(
    name: name,
    firstSeen: firstSeen,
    lastSeen: lastSeen,
    lastSystem: lastSystem,
    ship: ship,
    rank: rank,
    clearedAt: at,
  );
}

/// The commanders the player met, the encounters which tell whether they
/// are hostile, and the friends of the player, kept in `galaxy.db` on the
/// instance which reads the journal. Nothing of it leaves this instance, apart
/// from what its own clients show.
///
/// Encounters are keyed by commander, time and kind: reading the same journal
/// again adds nothing. Encounters older than [maxAge] are forgotten, and so
/// are commanders not met for as long. Friends stay until the game or the
/// player removes them.
class CommanderDb {
  CommanderDb._(this._db);

  final Database _db;

  static const Duration maxAge = Duration(days: 365);

  static const tables = ['met_commander', 'encounter', 'friend'];

  /// The store in the [database]; `null` if that cannot be opened - then
  /// nothing is remembered between runs.
  static Future<CommanderDb?> open(
    final Future<Database?> Function() database,
  ) async {
    try {
      final db = await database();
      if (db == null) return null;
      final store = CommanderDb._(db);
      await store._prune();
      return store;
    } on Object catch (error) {
      debugPrint('E.D.N.A.: commanders not available: $error');
      return null;
    }
  }

  static Future<void> create(final DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS met_commander (key TEXT PRIMARY KEY, '
      'name TEXT NOT NULL, first_seen INTEGER, last_seen INTEGER NOT NULL, '
      'last_system TEXT, ship TEXT, rank TEXT, cleared_at INTEGER)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS encounter (key TEXT NOT NULL, '
      'name TEXT NOT NULL, at INTEGER NOT NULL, kind TEXT NOT NULL, '
      'system TEXT, detail TEXT, PRIMARY KEY (key, at, kind))',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS friend (key TEXT PRIMARY KEY, '
      'name TEXT NOT NULL, status TEXT NOT NULL, at INTEGER NOT NULL)',
    );
  }

  /// Takes over `commanders.db` in [directory], a database of its own before
  /// version 28. It is left as it is.
  static Future<void> takeFile(
    final DatabaseExecutor db,
    final Directory directory,
  ) async {
    final file = File('${directory.path}/commanders.db');
    if (!await file.exists()) return;
    try {
      final rows = await EdnaDatabase.snapshot(file.path, (old) async {
        final known = {
          for (final t in await old.query('sqlite_master', columns: ['name']))
            t['name'],
        };
        return {
          for (final table in tables)
            if (table == 'met_commander' ? 'commander' : table case final name
                when known.contains(name))
              table: await old.query(name),
        };
      });
      final batch = db.batch();
      for (final MapEntry(key: table, value: entries) in rows.entries) {
        for (final entry in entries) {
          batch.insert(
            table,
            entry,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }
      await batch.commit(noResult: true);
    } on Object catch (error) {
      debugPrint('E.D.N.A.: commanders.db cannot be taken over: $error');
    }
  }

  Future<void> _prune() async {
    final before = DateTime.now().subtract(maxAge).millisecondsSinceEpoch;
    await _db.delete('encounter', where: 'at < ?', whereArgs: [before]);
    await _db.delete(
      'met_commander',
      where:
          'last_seen < ? AND key NOT IN (SELECT DISTINCT key FROM encounter)',
      whereArgs: [before],
    );
  }

  static DateTime? _time(final Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true) : null;

  Future<List<CommanderRecord>> commanders() async => [
    for (final r in await _db.query('met_commander'))
      CommanderRecord(
        name: r['name']! as String,
        firstSeen: _time(r['first_seen']),
        lastSeen: _time(r['last_seen'])!,
        lastSystem: r['last_system'] as String?,
        ship: r['ship'] as String?,
        rank: r['rank'] as String?,
        clearedAt: _time(r['cleared_at']),
      ),
  ];

  Future<List<Encounter>> encounters() async => [
    for (final r in await _db.query('encounter'))
      if (EncounterKind.values.asNameMap()[r['kind']] case final kind?)
        Encounter(
          name: r['name']! as String,
          at: _time(r['at'])!,
          kind: kind,
          system: r['system'] as String?,
          detail: r['detail'] as String?,
        ),
  ];

  Future<List<Friend>> friends() async => [
    for (final r in await _db.query('friend'))
      if (FriendStatus.values.asNameMap()[r['status']] case final status?)
        Friend(name: r['name']! as String, status: status, at: _time(r['at'])!),
  ];

  final Set<Future<void>> _writes = {};

  Future<void> _write(final Future<int> change) {
    final Future<void> done = change.then((_) {});
    _writes.add(done);
    return done.whenComplete(() => _writes.remove(done));
  }

  /// Completes when every change made before is written, or cannot be.
  Future<void> get written async {
    for (final write in _writes.toList()) {
      await write.catchError((_) {});
    }
  }

  Future<void> put(final CommanderRecord c) => _write(
    _db.insert('met_commander', {
      'key': c.key,
      'name': c.name,
      'first_seen': c.firstSeen?.millisecondsSinceEpoch,
      'last_seen': c.lastSeen.millisecondsSinceEpoch,
      'last_system': c.lastSystem,
      'ship': c.ship,
      'rank': c.rank,
      'cleared_at': c.clearedAt?.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace),
  );

  /// Keeps what a journal file told, [found], through [execute]: in the
  /// transaction of the import. What is known from a later event stays, and so
  /// does when the player cleared a commander. Reading the same journal again
  /// adds nothing.
  static void write(
    final void Function(String sql, List<Object?> args) execute,
    final JournalEncounters found,
  ) {
    final oldest = DateTime.now().subtract(maxAge);
    for (final c in found.met.values) {
      if (c.lastSeen.isBefore(oldest)) continue;
      String newest(final String column) =>
          '$column = CASE WHEN excluded.last_seen >= last_seen '
          'THEN COALESCE(excluded.$column, $column) '
          'ELSE COALESCE($column, excluded.$column) END';
      execute(
        'INSERT INTO met_commander '
        '(key, name, first_seen, last_seen, last_system, ship, rank) '
        'VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (key) DO UPDATE SET '
        'first_seen = min(COALESCE(first_seen, excluded.first_seen), '
        'excluded.first_seen), '
        '${newest('last_system')}, ${newest('ship')}, ${newest('rank')}, '
        'last_seen = max(last_seen, excluded.last_seen)',
        [
          c.key,
          c.name,
          c.firstSeen?.millisecondsSinceEpoch,
          c.lastSeen.millisecondsSinceEpoch,
          c.lastSystem,
          c.ship,
          c.rank,
        ],
      );
    }
    for (final e in found.encounters) {
      if (e.at.isBefore(oldest)) continue;
      execute(
        'INSERT OR IGNORE INTO encounter (key, name, at, kind, system, detail) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        [
          e.key,
          e.name,
          e.at.millisecondsSinceEpoch,
          e.kind.name,
          e.system,
          e.detail,
        ],
      );
    }
    for (final MapEntry(:key, value: (at, friend)) in found.friends.entries) {
      if (friend == null) {
        execute('DELETE FROM friend WHERE key = ? AND at <= ?', [
          key,
          at.millisecondsSinceEpoch,
        ]);
      } else {
        execute(
          'INSERT INTO friend (key, name, status, at) VALUES (?, ?, ?, ?) '
          'ON CONFLICT (key) DO UPDATE SET name = excluded.name, '
          'status = excluded.status, at = excluded.at '
          'WHERE excluded.at >= at',
          [key, friend.name, friend.status.name, at.millisecondsSinceEpoch],
        );
      }
    }
  }
}
