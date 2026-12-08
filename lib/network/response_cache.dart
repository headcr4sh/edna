import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' show join;
import 'package:sqflite/sqflite.dart' as mobile show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        ConflictAlgorithm,
        Database,
        OpenDatabaseOptions,
        databaseFactoryFfi,
        sqfliteFfiInit;

/// The directory of the app on Android and iOS, which have no home directory
/// to speak of; set at startup, see `main`.
String? mobileDataDirectory;

bool get _isMobile => Platform.isAndroid || Platform.isIOS;

/// Where a file E.D.N.A. keeps for itself is looked for.
///
/// The directory belongs to E.D.N.A. alone; the file holds what other services
/// answered about the player and nothing else, no token and no secret.
File ednaDataFile(final String name) {
  final mobile = mobileDataDirectory;
  if (mobile != null) {
    return File(join(mobile, name));
  }
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (home == null || home.isEmpty) {
    throw Exception('Home directory of the player cannot be determined');
  }
  // The platforms keep application data of their own in their own place.
  final data = Platform.isWindows
      ? Platform.environment['LOCALAPPDATA'] ?? join(home, 'AppData', 'Local')
      : Platform.isMacOS
      ? join(home, 'Library', 'Application Support')
      : Platform.environment['XDG_DATA_HOME'] ?? join(home, '.local', 'share');
  return File(join(data, 'edna', name));
}

/// What a remote API answered, kept between runs in SQLite.
///
/// Every answer is stored under a key of the caller's choosing and believed for
/// [maxAge], see [read]. Which API a cache belongs to is decided by [file] and
/// [table]; see `FrontierCache` and `InaraCache` for the two E.D.N.A. uses.
///
/// A cache which cannot be opened is no reason to stop working - every method
/// answers like an empty cache, so the player gets their data from the API
/// again on every request instead of from disk.
///
/// ```dart
/// final cache = ResponseCache(file: () => file, maxAge: const Duration(minutes: 10));
/// final answer = await cache.read('getCommanderProfile:{"searchName":"Hull"}');
/// ```
class ResponseCache {
  ResponseCache({
    required this.file,
    required this.maxAge,
    this.table = 'cached_response',
  });

  /// Where the file of this cache is looked for.
  ///
  /// A function rather than a path so that tests point the cache at a
  /// directory of their own instead of the one of the player, and so that it
  /// is read again for every request.
  final File Function() file;

  /// How long an answer of this cache is believed.
  final Duration maxAge;

  /// The table the answers are kept in, for caches which share a file.
  final String table;

  Database? _db;

  /// The answer kept for [key], `null` if none is kept or if the kept one is
  /// older than [maxAge].
  Future<Map<String, Object?>?> read(
    final String key, {
    final Duration? maxAge,
  }) async {
    final db = await _database();
    if (db == null) {
      return null;
    }
    try {
      final rows = await db.query(
        table,
        where: 'cache_key = ?',
        whereArgs: <Object?>[key],
        limit: 1,
      );
      if (rows.isEmpty) {
        return null;
      }
      final fetchedAt = DateTime.fromMillisecondsSinceEpoch(
        rows.first['fetched_at']! as int,
      );
      if (DateTime.now().difference(fetchedAt) >= (maxAge ?? this.maxAge)) {
        return null;
      }
      return jsonDecode(rows.first['body']! as String) as Map<String, Object?>;
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: a cached answer cannot be read: $error');
      return null;
    }
  }

  /// Keeps [body] as the answer of [key] until [maxAge] has passed.
  Future<void> write(final String key, final Map<String, Object?> body) async {
    final db = await _database();
    if (db == null) {
      return;
    }
    try {
      await db.insert(table, <String, Object?>{
        'cache_key': key,
        'body': jsonEncode(body),
        'fetched_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: an answer cannot be cached: $error');
    }
  }

  /// Every key this cache holds an answer for, fresh or not - what is worth
  /// asking the API about again.
  Future<List<String>> keys() async {
    final db = await _database();
    if (db == null) {
      return const <String>[];
    }
    try {
      final rows = await db.query(table, columns: <String>['cache_key']);
      return rows.map((final row) => row['cache_key']! as String).toList();
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: the cache cannot be listed: $error');
      return const <String>[];
    }
  }

  /// Throws every stored answer away.
  ///
  /// Called when the answers kept here are not to be used any longer. Nothing
  /// is opened for this: a cache which was never used holds nothing of the
  /// player.
  Future<void> clear() async {
    final db = _db;
    if (db == null) {
      return;
    }
    try {
      await db.delete(table);
    } on Object catch (error) {
      debugPrint(
        'E.D.N.A. cache: the answers of the player could not be '
        'dropped: $error',
      );
    }
  }

  /// Releases the file this cache is bound to, so that tests can point [file]
  /// at a directory of their own.
  Future<void> close() async {
    final db = _db;
    _db = null;
    await db?.close();
  }

  Future<Database?> _database() async {
    final opened = _db;
    if (opened != null) {
      return opened;
    }
    try {
      // shortcut: SQLite through FFI, the way E.D.N.A. reaches it on every
      // desktop; the sqflite plugin of the mobile builds is not used here,
      // mobile instances are clients which never talk to these APIs.
      // Phones and tablets use the sqflite plugin, which ships SQLite itself.
      if (!_isMobile) sqfliteFfiInit();
      final factory = _isMobile ? mobile.databaseFactory : databaseFactoryFfi;
      return _db = await factory.openDatabase(
        await _path(),
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (final db, final _) => db.execute(_create),
          // Version 1 kept the answers of `FrontierCache` under a column of its
          // own. Those answers are only ever fetched again, so an old table is
          // thrown away instead of being moved over.
          onUpgrade: (final db, final _, final _) =>
              db.transaction((final batch) async {
                await batch.execute('DROP TABLE IF EXISTS $table');
                await batch.execute(_create);
              }),
        ),
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: the cache cannot be opened: $error');
      return null;
    }
  }

  String get _create =>
      'CREATE TABLE $table ('
      'cache_key TEXT PRIMARY KEY, body TEXT NOT NULL, '
      'fetched_at INTEGER NOT NULL)';

  Future<String> _path() async {
    final target = file();
    await target.parent.create(recursive: true);
    return target.path;
  }
}
