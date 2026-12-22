import 'dart:io' show File, Platform;

import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/hostile/hostile_model.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite/sqflite.dart' as mobile show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        ConflictAlgorithm,
        Database,
        DatabaseFactory,
        OpenDatabaseOptions,
        databaseFactoryFfi,
        sqfliteFfiInit;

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
/// are hostile, and the friends of the player, kept in SQLite
/// (`commanders.db`) on the instance which reads the journal. Nothing of it
/// leaves this instance, apart from what its own clients show.
///
/// Encounters are keyed by commander, time and kind: reading the same journal
/// again adds nothing. Encounters older than [maxAge] are forgotten, and so
/// are commanders not met for as long. Friends stay until the game or the
/// player removes them.
class CommanderDb {
  CommanderDb._(this._db);

  final Database _db;

  static const Duration maxAge = Duration(days: 365);

  /// Opens the database in [file]; `null` if it cannot be opened - then
  /// nothing is remembered between runs.
  static Future<CommanderDb?> open(
    final File file, {
    DatabaseFactory? factory,
  }) async {
    final isMobile = Platform.isAndroid || Platform.isIOS;
    if (factory == null && !isMobile) sqfliteFfiInit();
    try {
      await file.parent.create(recursive: true);
      final db =
          await (factory ??
                  (isMobile ? mobile.databaseFactory : databaseFactoryFfi))
              .openDatabase(
                file.path,
                options: OpenDatabaseOptions(
                  version: 2,
                  onUpgrade: (db, from, _) async {
                    if (from < 2) await _createFriends(db);
                  },
                  onCreate: (db, _) async {
                    await db.execute('''
                      CREATE TABLE commander (
                        key TEXT PRIMARY KEY,
                        name TEXT NOT NULL,
                        first_seen INTEGER,
                        last_seen INTEGER NOT NULL,
                        last_system TEXT,
                        ship TEXT,
                        rank TEXT,
                        cleared_at INTEGER
                      )''');
                    await db.execute('''
                      CREATE TABLE encounter (
                        key TEXT NOT NULL,
                        name TEXT NOT NULL,
                        at INTEGER NOT NULL,
                        kind TEXT NOT NULL,
                        system TEXT,
                        detail TEXT,
                        PRIMARY KEY (key, at, kind)
                      )''');
                    await _createFriends(db);
                  },
                ),
              );
      final store = CommanderDb._(db);
      await store._prune();
      return store;
    } on Object catch (error) {
      debugPrint('E.D.N.A.: commander database not available: $error');
      return null;
    }
  }

  static Future<void> _createFriends(final Database db) => db.execute('''
    CREATE TABLE friend (
      key TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      status TEXT NOT NULL,
      at INTEGER NOT NULL
    )''');

  Future<void> _prune() async {
    final before = DateTime.now().subtract(maxAge).millisecondsSinceEpoch;
    await _db.delete('encounter', where: 'at < ?', whereArgs: [before]);
    await _db.delete(
      'commander',
      where:
          'last_seen < ? AND key NOT IN (SELECT DISTINCT key FROM encounter)',
      whereArgs: [before],
    );
  }

  static DateTime? _time(final Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true) : null;

  Future<List<CommanderRecord>> commanders() async => [
    for (final r in await _db.query('commander'))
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

  /// Writes not yet done; [close] waits for them.
  final Set<Future<void>> _writes = {};

  Future<void> _write(final Future<int> insert) {
    final Future<void> done = insert.then((_) {});
    _writes.add(done);
    return done.whenComplete(() => _writes.remove(done));
  }

  Future<void> put(final CommanderRecord c) => _write(
    _db.insert('commander', {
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

  Future<void> add(final Encounter e) => _write(
    _db.insert('encounter', {
      'key': e.key,
      'name': e.name,
      'at': e.at.millisecondsSinceEpoch,
      'kind': e.kind.name,
      'system': e.system,
      'detail': e.detail,
    }, conflictAlgorithm: ConflictAlgorithm.ignore),
  );

  Future<void> putFriend(final Friend f) => _write(
    _db.insert('friend', {
      'key': commanderKey(f.name),
      'name': f.name,
      'status': f.status.name,
      'at': f.at.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace),
  );

  Future<void> deleteFriend(final String name) => _write(
    _db.delete('friend', where: 'key = ?', whereArgs: [commanderKey(name)]),
  );

  /// Closes the database once every write started before is done.
  Future<void> close() async {
    await Future.wait(
      _writes.toList(),
      eagerError: false,
    ).catchError((_) => const <void>[]);
    await _db.close();
  }
}
