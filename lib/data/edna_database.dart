import 'dart:io' show File, Platform;

import 'package:sqflite/sqflite.dart' as mobile show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        Database,
        DatabaseExecutor,
        OpenDatabaseOptions,
        databaseFactoryFfi,
        databaseFactoryFfiNoIsolate,
        sqfliteFfiInit;

/// The one place where E.D.N.A. opens its SQLite databases; a test keeps it
/// that way. The stores (`VisitedSystems`, `CommanderDb`, `ResponseCache`,
/// the log) own their tables and their SQL, but get every connection here -
/// or from `EdnaDatabaseNative`, for the work done in isolates of its own.
///
/// Each database stays a file of its own: a cache can be thrown away, and
/// the log works while `galaxy.db` does not.
abstract final class EdnaDatabase {
  /// Opens [file] for reading and writing, and makes its directory. A file
  /// has one such connection: opened again, it is the same one.
  ///
  /// With [inWorker] SQLite runs in the calling isolate: for workers, which
  /// block nobody.
  static Future<Database> open(
    final File file,
    final OpenDatabaseOptions options, {
    final bool inWorker = false,
  }) async {
    await file.parent.create(recursive: true);
    // Phones and tablets use the sqflite plugin, which ships SQLite itself.
    if (Platform.isAndroid || Platform.isIOS) {
      return mobile.databaseFactory.openDatabase(file.path, options: options);
    }
    sqfliteFfiInit();
    return (inWorker ? databaseFactoryFfiNoIsolate : databaseFactoryFfi)
        .openDatabase(file.path, options: options);
  }

  /// Runs [read] on one consistent state of the database at [path], on a
  /// connection of its own which holds up no writer. Desktops only.
  static Future<T> snapshot<T>(
    final String path,
    final Future<T> Function(DatabaseExecutor db) read,
  ) async {
    final reader = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      // sqflite's transaction() on the writer starts with BEGIN IMMEDIATE.
      // A deferred transaction on this connection only takes a read snapshot.
      await reader.execute('BEGIN DEFERRED');
      final result = await read(reader);
      await reader.execute('COMMIT');
      return result;
    } finally {
      await reader.close();
    }
  }
}
