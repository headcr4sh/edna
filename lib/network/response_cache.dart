import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' show isAbsolute, join;
import 'package:sqflite/sqflite.dart' as mobile show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        ConflictAlgorithm,
        Database,
        OpenDatabaseOptions,
        databaseFactoryFfi,
        sqfliteFfiInit;

/// Whether an HTTP [status] refuses the request itself, so that asking again
/// would bring the same: a 4xx, but for 408 (timeout) and 429 (too many
/// requests), which say to ask later.
bool isRefusal(final int status) =>
    status >= 400 && status < 500 && status != 408 && status != 429;

/// A service refused a request ([isRefusal]): the refusal is kept like an
/// answer, see [ResponseCache.refuse], and the request not sent again while
/// it is believed.
class Refused extends http.ClientException {
  Refused(this.status, final String message, [final Uri? uri])
    : super(message, uri);

  /// The HTTP status of the refusal.
  final int status;
}

/// What to throw when [uri] answered with [status] instead of what was
/// asked: a [Refused] if that is a refusal, else a plain failure. [reason]
/// says what the service said about it, if anything.
http.ClientException failureOf(
  final Uri uri,
  final int status, [
  final String? reason,
]) {
  final message = reason ?? '${uri.host} answered $status';
  // Without [uri]: the message names its host, never the whole address -
  // EDSM requests carry the player's API key in theirs.
  return isRefusal(status)
      ? Refused(status, message)
      : http.ClientException(message);
}

/// The key under which a cache keeps that [key] was refused.
String refusalKey(final String key) => 'refused:$key';

/// The directory of the app on Android and iOS, which have no home directory
/// to speak of; set at startup, see `main`.
String? mobileDataDirectory;

/// The cache directory of the app on Android and iOS, which the system may
/// empty; set at startup, see `main`.
String? mobileCacheDirectory;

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
      HostEnvironment.variables()[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (home == null || home.isEmpty) {
    throw Exception('Home directory of the player cannot be determined');
  }
  // The platforms keep application data of their own in their own place.
  final data = Platform.isWindows
      ? HostEnvironment.variables()['LOCALAPPDATA'] ??
            join(home, 'AppData', 'Local')
      : Platform.isMacOS
      ? join(home, 'Library', 'Application Support')
      : HostEnvironment.variables()['XDG_DATA_HOME'] ??
            join(home, '.local', 'share');
  return File(join(data, 'edna', name));
}

/// Where E.D.N.A. keeps [name], a directory of what it can fetch again (the
/// images it shows): the cache directory of the platform, which the player
/// or the system may empty. On Linux the one of the XDG Base Directory
/// Specification, `$XDG_CACHE_HOME/edna` (`~/.cache/edna`); in the Flatpak
/// that is the sandbox's own.
Directory ednaCacheDirectory(final String name) {
  final mobile = mobileCacheDirectory ?? mobileDataDirectory;
  if (mobile != null) return Directory(join(mobile, name));
  final env = HostEnvironment.variables();
  final home = env[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (home == null || home.isEmpty) {
    throw Exception('Home directory of the player cannot be determined');
  }
  if (Platform.isWindows) {
    // Windows has no root of caches of its own.
    final local = env['LOCALAPPDATA'] ?? join(home, 'AppData', 'Local');
    return Directory(join(local, 'edna', 'cache', name));
  }
  if (Platform.isMacOS) {
    return Directory(join(home, 'Library', 'Caches', 'edna', name));
  }
  // The specification: a relative path is invalid and to be ignored.
  final xdg = env['XDG_CACHE_HOME'];
  final cache = xdg != null && isAbsolute(xdg) ? xdg : join(home, '.cache');
  return Directory(join(cache, 'edna', name));
}

/// How much a cache holds: the answers or files, and their bytes.
typedef CacheUsage = ({int entries, int bytes});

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
    this.keepFor,
    final DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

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

  /// How long an answer is kept at all, also past [maxAge] - as the answer
  /// for when the source cannot be reached. Older ones are deleted when the
  /// cache is opened and once a day after; `null` keeps them until [clear].
  final Duration? keepFor;

  final DateTime Function() _clock;

  Database? _db;

  /// The opening of [_db], shared by every request made meanwhile.
  Future<Database?>? _opening;

  DateTime? _prunedAt;

  /// The answer kept for [key], `null` if none is kept or if the kept one is
  /// older than [maxAge].
  Future<Map<String, Object?>?> read(
    final String key, {
    final Duration? maxAge,
  }) async => (await readEntry(key, maxAge: maxAge))?.body;

  /// Like [read], with when the answer was fetched.
  Future<({Map<String, Object?> body, DateTime at})?> readEntry(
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
      if (_clock().difference(fetchedAt) >= (maxAge ?? this.maxAge)) {
        return null;
      }
      return (
        body: jsonDecode(rows.first['body']! as String) as Map<String, Object?>,
        at: fetchedAt,
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: a cached answer cannot be read: $error');
      return null;
    }
  }

  /// Edits an existing answer atomically without renewing its fetch time.
  Future<bool> edit(
    String key,
    Future<bool> Function(Map<String, dynamic> body) change,
  ) async {
    final db = await _existing();
    if (db == null) return false;
    return db.transaction((txn) async {
      final rows = await txn.query(
        table,
        columns: ['body'],
        where: 'cache_key = ?',
        whereArgs: [key],
      );
      if (rows.isEmpty) return false;
      final body = jsonDecode(rows.single['body'] as String);
      if (body is! Map<String, dynamic> || !await change(body)) return false;
      await txn.update(
        table,
        {'body': jsonEncode(body)},
        where: 'cache_key = ?',
        whereArgs: [key],
      );
      return true;
    });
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
        'fetched_at': _clock().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      final pruned = _prunedAt;
      if (pruned == null ||
          _clock().difference(pruned) >= const Duration(days: 1)) {
        await _prune(db);
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: an answer cannot be cached: $error');
    }
  }

  /// Replace whole snapshots atomically using the source timestamp. Keep
  /// missing metadata, but never merge a previous inventory into a new one.
  Future<void> writeSnapshots(
    Map<String, ({DateTime at, Map<String, Object?> data})> rows,
  ) async {
    if (rows.isEmpty) return;
    final db = await _database();
    if (db == null) return;
    try {
      final batch = db.batch();
      for (final e in rows.entries) {
        batch.rawInsert(
          '''
          INSERT INTO $table (cache_key,body,fetched_at) VALUES (?,?,?)
          ON CONFLICT(cache_key) DO UPDATE SET
          body=json_patch(json_remove(body,'\$.offers'),excluded.body),
          fetched_at=excluded.fetched_at
          WHERE excluded.fetched_at>fetched_at
        ''',
          [e.key, jsonEncode(e.value.data), e.value.at.millisecondsSinceEpoch],
        );
      }
      await batch.commit(noResult: true);
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: cannot save snapshots: $error');
    }
  }

  Future<List<Object?>> snapshots(String prefix) async {
    final db = await _database();
    if (db == null) return [];
    final rows = await db.query(
      table,
      columns: ['body'],
      where: 'cache_key GLOB ? AND fetched_at >= ?',
      whereArgs: ['$prefix*', _clock().subtract(maxAge).millisecondsSinceEpoch],
    );
    return [for (final row in rows) jsonDecode(row['body'] as String)];
  }

  /// Keeps that the service refused the request of [key] with [status]:
  /// believed like an answer, see [refusal]. An answer kept for [key] stays,
  /// for when nothing better is to be had.
  Future<void> refuse(final String key, final int status) =>
      write(refusalKey(key), <String, Object?>{'status': status});

  /// The status the service refused the request of [key] with, `null` if it
  /// did not - or longer ago than [maxAge] (by default the one of the cache).
  Future<int?> refusal(final String key, {final Duration? maxAge}) async =>
      (await read(refusalKey(key), maxAge: maxAge))?['status'] as int?;

  /// Every key this cache holds an answer for, fresh or not - what is worth
  /// asking the API about again.
  Future<List<String>> keys() async {
    final db = await _database();
    if (db == null) {
      return const <String>[];
    }
    try {
      final rows = await db.query(table, columns: <String>['cache_key']);
      return [
        for (final row in rows)
          if (row['cache_key'] case final String key
              when !key.startsWith(refusalKey('')))
            key,
      ];
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: the cache cannot be listed: $error');
      return const <String>[];
    }
  }

  /// Throws every stored answer away.
  ///
  /// Called when the answers kept here are not to be used any longer. A cache
  /// which was not used in this run is left alone, unless [unused] asks for
  /// what earlier runs kept as well.
  Future<void> clear({final bool unused = false}) async {
    final db = unused ? await _existing() : _db;
    if (db == null) {
      return;
    }
    try {
      await db.delete(table);
      // Gives the space back to the disk, too.
      await db.execute('VACUUM');
    } on Object catch (error) {
      debugPrint(
        'E.D.N.A. cache: the answers of the player could not be '
        'dropped: $error',
      );
    }
  }

  /// How much is kept, outdated answers and refusals included.
  Future<CacheUsage> usage() async {
    final db = await _existing();
    if (db == null) return (entries: 0, bytes: 0);
    final row = (await db.rawQuery(
      'SELECT COUNT(*) AS entries, '
      'TOTAL(LENGTH(CAST(cache_key AS BLOB)) + LENGTH(CAST(body AS BLOB))) '
      'AS bytes FROM $table',
    )).single;
    return (
      entries: row['entries']! as int,
      bytes: (row['bytes']! as num).toInt(),
    );
  }

  /// The database, `null` if there is none yet: none is made for this.
  Future<Database?> _existing() async =>
      _db != null || _opening != null || await file().exists()
      ? await _database()
      : null;

  /// Releases the file this cache is bound to, so that tests can point [file]
  /// at a directory of their own.
  Future<void> close() async {
    final db = _db ?? await _opening;
    _db = null;
    _opening = null;
    await db?.close();
  }

  /// Deletes the answers older than [keepFor].
  Future<void> _prune(final Database db) async {
    final keep = keepFor;
    if (keep == null) return;
    _prunedAt = _clock();
    try {
      await db.delete(
        table,
        where: 'fetched_at < ?',
        whereArgs: <Object?>[_clock().subtract(keep).millisecondsSinceEpoch],
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. cache: old answers cannot be deleted: $error');
    }
  }

  Future<Database?> _database() async =>
      _db ?? await (_opening ??= _open().whenComplete(() => _opening = null));

  Future<Database?> _open() async {
    try {
      // shortcut: SQLite through FFI, the way E.D.N.A. reaches it on every
      // desktop; the sqflite plugin of the mobile builds is not used here,
      // mobile instances are clients which never talk to these APIs.
      // Phones and tablets use the sqflite plugin, which ships SQLite itself.
      if (!_isMobile) sqfliteFfiInit();
      final factory = _isMobile ? mobile.databaseFactory : databaseFactoryFfi;
      final db = await factory.openDatabase(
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
      await _prune(db);
      return _db = db;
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
