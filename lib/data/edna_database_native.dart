import 'package:sqlite3/sqlite3.dart' show Database, OpenMode, sqlite3;

/// The connections of `EdnaDatabase` for code which runs in an isolate of its
/// own and talks to SQLite directly. Apart from it, because browsers have no
/// `dart:ffi`.
abstract final class EdnaDatabaseNative {
  /// Opens the database at [path] for reading only; the caller closes it.
  /// Waits [busyTimeout] for a lock.
  static Database openReader(
    final String path, {
    final Duration busyTimeout = Duration.zero,
  }) => _open(path, OpenMode.readOnly, busyTimeout);

  /// Opens the existing database at [path] for writing; the caller closes it.
  /// Only for maintenance and for the journal import at the start, which runs
  /// while nobody else writes.
  static Database openWriter(
    final String path, {
    final Duration busyTimeout = Duration.zero,
  }) => _open(path, OpenMode.readWrite, busyTimeout);

  /// Runs [read] on a reader of its own.
  static T read<T>(
    final String path,
    final T Function(Database db) read, {
    final Duration busyTimeout = Duration.zero,
  }) {
    final db = openReader(path, busyTimeout: busyTimeout);
    try {
      return read(db);
    } finally {
      db.close();
    }
  }

  static Database _open(
    final String path,
    final OpenMode mode,
    final Duration busyTimeout,
  ) {
    final db = sqlite3.open(path, mode: mode);
    try {
      if (busyTimeout > Duration.zero) {
        db.execute('PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}');
      }
      return db;
    } on Object {
      db.close();
      rethrow;
    }
  }
}
