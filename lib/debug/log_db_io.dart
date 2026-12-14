import 'dart:io' show File, Platform;

import 'package:edna/debug/log_store.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:sqflite/sqflite.dart' as mobile show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        Database,
        DatabaseException,
        DatabaseFactory,
        OpenDatabaseOptions,
        databaseFactoryFfi,
        sqfliteFfiInit;

/// The log database of this instance, `logs.sqlite` beside the other files
/// of E.D.N.A.; `null` if it cannot be opened.
Future<LogBackend?> openLogDatabase({final int? maxBytes}) async {
  final isMobile = Platform.isAndroid || Platform.isIOS;
  if (!isMobile) {
    try {
      sqfliteFfiInit();
    } on Object catch (error) {
      // SQLite itself is missing (sqlite3.dll beside edna.exe on Windows):
      // the log stays in memory, E.D.N.A. starts anyway.
      debugPrintSynchronously(
        'The log database cannot be opened, SQLite is missing: $error',
      );
      return null;
    }
  }
  return SqliteLogBackend.open(
    ednaDataFile('logs.sqlite'),
    factory: isMobile ? mobile.databaseFactory : databaseFactoryFfi,
    maxBytes: maxBytes ?? SqliteLogBackend.defaultMaxBytes,
  );
}

/// The log in SQLite, kept small.
///
/// The file never grows beyond [maxBytes] (100 MB unless the player chose
/// more, see [limitTo]): SQLite itself refuses to (`PRAGMA max_page_count`).
/// Once the entries take more than [softBytes] - 80 % of it -, every
/// stream is cut to its newest [perStream] entries and everything older than
/// [maxAge] is removed; should that not be enough, the oldest entries go,
/// whatever their stream, until the log is below [softBytes] again. Freed
/// space is handed back to the disk (`auto_vacuum = INCREMENTAL`).
class SqliteLogBackend implements LogBackend {
  SqliteLogBackend._(
    this._db, {
    required this.maxBytes,
    required this.fixedSoftBytes,
    required this.perStream,
    required this.maxAge,
  });

  /// The hard limit of the size of the file: 100 MB.
  static const int defaultMaxBytes = 100 * 1000 * 1000;

  /// From this share of [maxBytes] on, old entries are removed.
  static const double softShare = 0.8;

  static const int defaultPerStream = 20000;
  static const Duration defaultMaxAge = Duration(days: 1);

  final Database _db;
  int maxBytes;

  /// Fixed by tests; else [softBytes] is [softShare] of [maxBytes].
  final int? fixedSoftBytes;
  int get softBytes => fixedSoftBytes ?? (maxBytes * softShare).floor();
  final int perStream;
  final Duration maxAge;

  static const String _table = 'log_entry';

  static Future<SqliteLogBackend?> open(
    final File file, {
    required final DatabaseFactory factory,
    final int maxBytes = defaultMaxBytes,
    final int? softBytes,
    final int perStream = defaultPerStream,
    final Duration maxAge = defaultMaxAge,
  }) async {
    assert(softBytes == null || softBytes < maxBytes);
    try {
      await file.parent.create(recursive: true);
      final db = await factory.openDatabase(
        file.path,
        options: OpenDatabaseOptions(
          // 2: `at` in microseconds since the epoch (was milliseconds), and
          // an index for ordering by it.
          version: 2,
          // Before any table exists, or it has no effect.
          onConfigure: (final db) =>
              db.execute('PRAGMA auto_vacuum = INCREMENTAL'),
          onCreate: (final db, final _) async {
            await db.execute(
              'CREATE TABLE $_table ('
              'id INTEGER PRIMARY KEY AUTOINCREMENT, '
              'stream TEXT NOT NULL, at INTEGER NOT NULL, '
              'level TEXT NOT NULL, message TEXT NOT NULL, detail TEXT)',
            );
            await db.execute(
              'CREATE INDEX log_entry_stream_at ON $_table (stream, at, id)',
            );
            await db.execute('CREATE INDEX log_entry_at ON $_table (at)');
          },
          onUpgrade: (final db, final from, final _) async {
            if (from < 2) {
              await db.execute('UPDATE $_table SET at = at * 1000');
              await db.execute('DROP INDEX IF EXISTS log_entry_stream');
              await db.execute(
                'CREATE INDEX log_entry_stream_at ON $_table (stream, at, id)',
              );
            }
          },
        ),
      );
      // No write-ahead log: its file would grow beside the database.
      await db.rawQuery('PRAGMA journal_mode = TRUNCATE');
      final backend = SqliteLogBackend._(
        db,
        maxBytes: maxBytes,
        fixedSoftBytes: softBytes,
        perStream: perStream,
        maxAge: maxAge,
      );
      // A file grown under other limits is brought within these first: SQLite
      // will not set a limit below what the file has already.
      await backend._prune();
      await backend._limitPages();
      return backend;
    } on Object catch (error) {
      // Not logged: this is the log.
      debugPrintSynchronously('E.D.N.A. log: cannot be opened: $error');
      return null;
    }
  }

  Future<int> _pragma(final String name) async {
    final rows = await _db.rawQuery('PRAGMA $name');
    return (rows.first.values.first! as num).toInt();
  }

  Future<void> _limitPages() async {
    final pageSize = await _pragma('page_size');
    await _db.rawQuery('PRAGMA max_page_count = ${maxBytes ~/ pageSize}');
  }

  /// Lets the file grow to [maxBytes] from now on; a smaller limit than
  /// before removes old entries at once until the file fits.
  @override
  Future<void> limitTo(final int maxBytes) async {
    if (maxBytes == this.maxBytes) return;
    this.maxBytes = maxBytes;
    try {
      await _prune();
      await _limitPages();
    } on Object catch (error) {
      debugPrintSynchronously('E.D.N.A. log: cannot be limited: $error');
    }
  }

  /// What the entries take, without the space freed and not yet handed back.
  Future<int> usedBytes() async =>
      (await _pragma('page_count') - await _pragma('freelist_count')) *
      await _pragma('page_size');

  /// The size of the file.
  Future<int> fileBytes() async =>
      await _pragma('page_count') * await _pragma('page_size');

  @override
  Future<void> insert(final List<LogEntry> entries) async {
    if (entries.isEmpty) return;
    try {
      await _write(entries);
    } on DatabaseException catch (error) {
      if (!_isFull(error)) rethrow;
      // The hard limit was reached before the soft one could act, e.g. by a
      // burst of large answers: make room, and try once more.
      await _prune(force: true);
      try {
        await _write(entries);
      } on DatabaseException catch (error) {
        if (!_isFull(error)) rethrow;
        // Still too much: these entries are lost, the limit holds.
      }
    }
    if (await usedBytes() > softBytes) {
      await _prune();
    }
  }

  static bool _isFull(final DatabaseException error) {
    final text = '$error'.toLowerCase();
    return text.contains('full') || error.getResultCode() == 13;
  }

  Future<void> _write(final List<LogEntry> entries) =>
      _db.transaction((final txn) async {
        final batch = txn.batch();
        for (final e in entries) {
          batch.insert(_table, {
            'stream': e.stream.name,
            // Microseconds: as exact as the clock of the platform.
            'at': e.at.microsecondsSinceEpoch,
            'level': e.level.name,
            'message': e.message,
            'detail': e.detail,
          });
        }
        await batch.commit(noResult: true);
      });

  /// Brings the log below [softBytes] - with [force] also when it is below
  /// already, making room for what did not fit.
  Future<void> _prune({final bool force = false}) async {
    if (!force && await usedBytes() <= softBytes) return;
    // 1. Nothing older than a day.
    final oldest = DateTime.now().subtract(maxAge).microsecondsSinceEpoch;
    await _db.delete(_table, where: 'at < ?', whereArgs: [oldest]);
    // 2. Every stream its newest entries only.
    final streams = await _db.rawQuery('SELECT DISTINCT stream FROM $_table');
    for (final row in streams) {
      final stream = row['stream']! as String;
      await _db.rawDelete(
        'DELETE FROM $_table WHERE stream = ? AND id <= '
        '(SELECT id FROM $_table WHERE stream = ? '
        'ORDER BY id DESC LIMIT 1 OFFSET ?)',
        [stream, stream, perStream],
      );
    }
    await _vacuum();
    // 3. The size beats everything: the oldest quarter goes until it fits.
    //    With [force], at least once, to make room.
    var mustFree = force;
    for (var i = 0; i < 32; i++) {
      if (!mustFree && await usedBytes() <= softBytes) break;
      mustFree = false;
      final count = await _pragmaCount();
      if (count == 0) break;
      await _db.rawDelete(
        'DELETE FROM $_table WHERE id <= '
        '(SELECT id FROM $_table ORDER BY id LIMIT 1 OFFSET ?)',
        [count < 4 ? count - 1 : count ~/ 4],
      );
      await _vacuum();
    }
  }

  Future<int> _pragmaCount() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS n FROM $_table');
    return (rows.first['n']! as num).toInt();
  }

  /// Hands the freed pages back to the disk.
  Future<void> _vacuum() => _db.rawQuery('PRAGMA incremental_vacuum');

  @override
  Future<List<LogEntry>> query(
    final LogStream stream, {
    final String search = '',
    final int limit = 500,
    final bool ascending = false,
  }) async {
    final like =
        '%${search.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final where = search.isEmpty
        ? 'stream = ?'
        : r"stream = ? AND (message LIKE ? ESCAPE '\' "
              r"OR detail LIKE ? ESCAPE '\')";
    // The newest [limit] by time - the order of insertion where two have
    // the same time -, then in the order asked for.
    final rows = await _db.rawQuery(
      'SELECT * FROM (SELECT * FROM $_table WHERE $where '
      'ORDER BY at DESC, id DESC LIMIT ?) '
      'ORDER BY at ${ascending ? 'ASC' : 'DESC'}, '
      'id ${ascending ? 'ASC' : 'DESC'}',
      [
        stream.name,
        if (search.isNotEmpty) ...[like, like],
        limit,
      ],
    );
    return [
      for (final row in rows)
        LogEntry(
          stream: stream,
          level: LogLevel.byName(row['level'] as String?),
          at: DateTime.fromMicrosecondsSinceEpoch(row['at']! as int),
          message: row['message']! as String,
          detail: row['detail'] as String?,
        ),
    ];
  }

  /// How many entries [stream] holds.
  Future<int> count([final LogStream? stream]) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS n FROM $_table'
      '${stream == null ? '' : ' WHERE stream = ?'}',
      [if (stream != null) stream.name],
    );
    return (rows.first['n']! as num).toInt();
  }

  @override
  Future<void> close() => _db.close();
}
