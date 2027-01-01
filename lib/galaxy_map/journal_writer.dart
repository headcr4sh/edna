import 'package:edna/data/edna_database_native.dart' show EdnaDatabaseNative;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show Transaction;
import 'package:sqlite3/sqlite3.dart' show Database, PreparedStatement;

/// Writes within a journal transaction. Live updates batch calls to the
/// database worker. Startup already runs in a worker and can write directly.
abstract interface class JournalWriter {
  factory JournalWriter.live(Transaction transaction) = _LiveWriter;

  Future<List<Map<String, Object?>>> query(String sql, [List<Object?> args]);

  void execute(String sql, List<Object?> args);
  void update(String sql, List<Object?> args);
  int get length;

  /// Finish this group without committing. Return one count per [update].
  Future<List<int>> flush();
}

final class _LiveWriter implements JournalWriter {
  _LiveWriter(this._transaction);

  final Transaction _transaction;
  late var _batch = _transaction.batch();
  bool _counts = false;

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> args = const [],
  ]) => _transaction.rawQuery(sql, args);

  @override
  void execute(String sql, List<Object?> args) => _batch.execute(sql, args);

  @override
  void update(String sql, List<Object?> args) {
    _counts = true;
    _batch.rawUpdate(sql, args);
  }

  @override
  int get length => _batch.length;

  @override
  Future<List<int>> flush() async {
    if (_batch.length == 0) return const [];
    final results = await _batch.apply(noResult: !_counts);
    _batch = _transaction.batch();
    _counts = false;
    return results.whereType<int>().toList();
  }
}

/// One connection for the entire startup replay. Only parameterized journal
/// statements go in the cache. Neither values nor filenames are part of a key.
final class StartupJournalWriter implements JournalWriter {
  StartupJournalWriter(String path)
    : _db = EdnaDatabaseNative.openWriter(
        path,
        busyTimeout: const Duration(seconds: 10),
      ) {
    try {
      _db.execute('PRAGMA cache_size = -262144');
      _db.execute('PRAGMA foreign_keys = ON');
      if (_db.select('PRAGMA journal_mode').single.values.single == 'wal') {
        // Checkpoint the WAL less often during bulk replay
        // (about 64 MiB with 4 KiB pages). Both settings are connection-local.
        _db.execute('PRAGMA synchronous = NORMAL');
        _db.execute('PRAGMA wal_autocheckpoint = 16384');
      }
    } catch (_) {
      _db.close();
      rethrow;
    }
  }

  final Database _db;
  final _statements = <String, PreparedStatement>{};
  var _counts = <int>[];
  int _length = 0;

  PreparedStatement _statement(String sql) =>
      _statements[sql] ??= _db.prepare(sql, persistent: true);

  /// Keep the transaction open between files until a complete checkpoint.
  /// If reading the next file fails, [close] discards that partial batch.
  Future<T> transaction<T>(
    Future<T> Function(JournalWriter) write, {
    bool commit = true,
  }) async {
    if (_db.autocommit) _db.execute('BEGIN IMMEDIATE');
    try {
      final result = await write(this);
      if (commit) _db.execute('COMMIT');
      return result;
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> args = const [],
  ]) async => _statement(sql).select(args);

  @override
  void execute(String sql, List<Object?> args) {
    _statement(sql).execute(args);
    _length++;
  }

  @override
  void update(String sql, List<Object?> args) {
    execute(sql, args);
    _counts.add(_db.updatedRows);
  }

  @override
  int get length => _length;

  @override
  Future<List<int>> flush() async {
    _length = 0;
    final counts = _counts;
    _counts = [];
    return counts;
  }

  void close() {
    if (!_db.autocommit) _db.execute('ROLLBACK');
    for (final statement in _statements.values) {
      statement.close();
    }
    _db.close();
  }
}
