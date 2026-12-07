import 'dart:io' show File;

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, OpenDatabaseOptions, databaseFactoryFfi, sqfliteFfiInit;

/// Where the file of [VisitedSystems] is looked for; variable for tests.
File Function() visitedSystemsFile = () => ednaDataFile('galaxy.db');

/// Every system the player jumped to, kept between runs in SQLite.
///
/// The journal only reaches back a session or two, the galaxy map shows where
/// the player has been in all of their time with E.D.N.A. The journal is read
/// again from its start on every run, so a jump counts only if it is newer than
/// the last one kept for its system.
///
/// A store which cannot be opened is no reason to stop working - it then
/// remembers nothing.
class VisitedSystems {
  VisitedSystems({final File Function()? file})
    : _file = file ?? (() => visitedSystemsFile());

  final File Function() _file;
  Database? _db;

  /// Remembers [jumps], oldest first.
  Future<void> record(final Iterable<Jump> jumps) async {
    final db = await _database();
    if (db == null) return;
    try {
      await db.transaction((final txn) async {
        for (final jump in jumps) {
          final s = jump.system;
          final at = jump.at.millisecondsSinceEpoch;
          final rows = await txn.query(
            'visited_system',
            columns: ['last_visit'],
            where: 'name = ?',
            whereArgs: [s.name],
          );
          if (rows.isEmpty) {
            await txn.insert('visited_system', {
              'name': s.name,
              'x': s.x,
              'y': s.y,
              'z': s.z,
              'visits': 1,
              'last_visit': at,
            });
          } else if (at > (rows.first['last_visit']! as int)) {
            await txn.rawUpdate(
              'UPDATE visited_system SET visits = visits + 1, '
              'last_visit = ? WHERE name = ?',
              [at, s.name],
            );
          }
        }
      });
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: visited systems cannot be saved: $error');
    }
  }

  /// The systems the player was in, most recently visited first.
  Future<List<GalaxySystem>> all({final int limit = 5000}) async {
    final db = await _database();
    if (db == null) return const [];
    try {
      final rows = await db.query(
        'visited_system',
        orderBy: 'last_visit DESC',
        limit: limit,
      );
      return [
        for (final row in rows)
          GalaxySystem(
            name: row['name']! as String,
            x: (row['x']! as num).toDouble(),
            y: (row['y']! as num).toDouble(),
            z: (row['z']! as num).toDouble(),
            visits: row['visits'] as int?,
            lastVisit: DateTime.fromMillisecondsSinceEpoch(
              row['last_visit']! as int,
            ),
          ),
      ];
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: visited systems cannot be read: $error');
      return const [];
    }
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    await db?.close();
  }

  Future<Database?> _database() async {
    final opened = _db;
    if (opened != null) return opened;
    try {
      sqfliteFfiInit();
      final file = _file();
      await file.parent.create(recursive: true);
      return _db = await databaseFactoryFfi.openDatabase(
        file.path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (final db, _) => db.execute(
            'CREATE TABLE visited_system ('
            'name TEXT PRIMARY KEY, x REAL NOT NULL, y REAL NOT NULL, '
            'z REAL NOT NULL, visits INTEGER NOT NULL, '
            'last_visit INTEGER NOT NULL)',
          ),
        ),
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: the store cannot be opened: $error');
      return null;
    }
  }
}
