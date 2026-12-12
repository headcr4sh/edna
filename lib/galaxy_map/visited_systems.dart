import 'dart:convert' show LineSplitter, Utf8Decoder, jsonDecode;
import 'dart:io' show Directory, File, FileSystemException;

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/player_journal/journal_log_file.dart'
    show JournalLogFileName, endOfLastLine, journalLogFiles;
import 'package:path/path.dart' as path;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        ConflictAlgorithm,
        Database,
        OpenDatabaseOptions,
        Transaction,
        databaseFactoryFfi,
        sqfliteFfiInit;

/// Where the file of [VisitedSystems] is looked for; variable for tests.
File Function() visitedSystemsFile = () => ednaDataFile('galaxy.db');

/// How far [VisitedSystems.importJournals] got: [done] of [files] journal
/// files read.
typedef JournalImport = ({int done, int files});

/// Every system each commander jumped to, read from all of the journal and
/// kept between runs in SQLite.
///
/// The journal of the game reaches back to the first session played on this
/// machine: [importJournals] reads every log file once, and remembers how far
/// it read each, so that only what was written since is read again - also
/// of the log of the session running. A visit is kept with its commander, its
/// system and its time; reading a line twice adds nothing.
///
/// A store which cannot be opened is no reason to stop working - it then
/// remembers nothing.
class VisitedSystems {
  VisitedSystems({final File Function()? file})
    : _file = file ?? (() => visitedSystemsFile());

  final File Function() _file;
  Database? _db;

  /// The newest log file [importJournals] read: files older than it are not
  /// looked at again while E.D.N.A. runs, the game writes no more to them.
  JournalLogFileName? _newest;

  /// Reads what the log files in [directory] got since they were last read;
  /// [progress] hears how far it got. Returns how many visits were new.
  Future<int> importJournals(
    final Directory directory, {
    final void Function(JournalImport progress)? progress,
  }) async {
    final db = await _database();
    if (db == null) return 0;
    var files = await journalLogFiles(playerJournalPath: directory);
    final newest = _newest;
    if (newest != null) {
      files = [
        for (final f in files)
          if (f.compareTo(newest) >= 0) f,
      ];
    }
    var added = 0;
    try {
      final read = {
        for (final row in await db.query('journal_read'))
          row['file']! as String: (
            offset: row['offset']! as int,
            commander: row['commander'] as String?,
          ),
      };
      for (final (i, name) in files.indexed) {
        final key = path.basename(name.file.path);
        final known = read[key];
        final batch = await _readJournal(
          name.file,
          from: known?.offset ?? 0,
          commander: known?.commander,
        );
        if (batch != null && batch.end != known?.offset) {
          await db.transaction((final txn) async {
            for (final visit in batch.visits) {
              added += await _put(txn, visit);
            }
            await txn.insert('journal_read', {
              'file': key,
              'offset': batch.end,
              'commander': batch.commander,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          });
        }
        progress?.call((done: i + 1, files: files.length));
      }
      if (files.isNotEmpty) _newest = files.last;
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: the journal cannot be imported: $error');
    }
    return added;
  }

  /// Keeps [visit]; 1 if it was new, 0 if it was known.
  static Future<int> _put(final Transaction txn, final _Visit visit) async {
    final s = visit.system;
    await txn.insert('system', {
      'name': s.name,
      'x': s.x,
      'y': s.y,
      'z': s.z,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return await txn.insert('visit', {
              'commander': visit.commander,
              'system': s.name,
              'at': visit.at.millisecondsSinceEpoch,
            }, conflictAlgorithm: ConflictAlgorithm.ignore) ==
            0
        ? 0
        : 1;
  }

  /// The systems the player [commander] (their FID; anybody's while `null`)
  /// was in, the [limit] most recently visited, newest first. The map goes
  /// to every client with each change: it is kept to a size which travels.
  Future<List<GalaxySystem>> all({
    final String? commander,
    final int limit = 5000,
  }) async {
    final db = await _database();
    if (db == null) return const [];
    try {
      final rows = await db.rawQuery(
        'SELECT s.name, s.x, s.y, s.z, COUNT(*) AS visits, '
        'MAX(v.at) AS last_visit FROM visit v JOIN system s '
        'ON s.name = v.system '
        '${commander == null ? '' : 'WHERE v.commander = ? '}'
        'GROUP BY s.name ORDER BY last_visit DESC LIMIT ?',
        [?commander, limit],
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
    _newest = null;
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
          version: 2,
          onCreate: (final db, _) => _create(db),
          // Version 1 kept systems without their commander, and only those of
          // the sessions E.D.N.A. saw: all of it is read again from the
          // journal, which the game keeps.
          onUpgrade: (final db, final from, _) async {
            if (from < 2) {
              await db.execute('DROP TABLE IF EXISTS visited_system');
              await _create(db);
            }
          },
        ),
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: the store cannot be opened: $error');
      return null;
    }
  }

  static Future<void> _create(final Database db) async {
    await db.execute(
      'CREATE TABLE system (name TEXT PRIMARY KEY, x REAL NOT NULL, '
      'y REAL NOT NULL, z REAL NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE visit (commander TEXT NOT NULL, system TEXT NOT NULL, '
      'at INTEGER NOT NULL, PRIMARY KEY (commander, system, at)) '
      'WITHOUT ROWID',
    );
    await db.execute(
      'CREATE TABLE journal_read (file TEXT PRIMARY KEY, '
      'offset INTEGER NOT NULL, commander TEXT)',
    );
  }
}

/// A jump of [commander] (their FID) into [system] at [at].
typedef _Visit = ({String commander, GalaxySystem system, DateTime at});

/// The visits in [file] from byte [from] on, up to its last complete line,
/// and the commander playing there; [commander] is the one playing at
/// [from]. `null` if the file cannot be read.
Future<({List<_Visit> visits, int end, String? commander})?> _readJournal(
  final File file, {
  required final int from,
  required String? commander,
}) async {
  final int end;
  try {
    end = await endOfLastLine(file);
  } on FileSystemException {
    return null;
  }
  if (end <= from) {
    return (visits: const <_Visit>[], end: from, commander: commander);
  }
  final visits = <_Visit>[];
  // A `Location` in the system of the jump before - logging in again - is no
  // visit of its own.
  String? last;
  try {
    final lines = file
        .openRead(from, end)
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter());
    await for (final line in lines) {
      // Most lines are no jump: they are not decoded at all.
      final starPos = line.contains('"StarPos"');
      if (!starPos &&
          !line.contains('"Commander"') &&
          !line.contains('"LoadGame"')) {
        continue;
      }
      final Object? json;
      try {
        json = jsonDecode(line);
      } on FormatException {
        continue;
      }
      if (json is! Map<String, dynamic>) continue;
      switch (json['event']) {
        case 'Commander' || 'LoadGame':
          if (json['FID'] case final String fid) {
            if (fid != commander) last = null;
            commander = fid;
          }
        case 'FSDJump' || 'CarrierJump' || 'Location':
          final at = DateTime.tryParse('${json['timestamp']}');
          final who = commander;
          if (at == null || who == null) continue;
          final system = JumpLog.systemOf(json);
          if (system == null) continue;
          if (json['event'] == 'Location' && system.name == last) continue;
          last = system.name;
          visits.add((commander: who, system: system, at: at));
      }
    }
  } on FileSystemException {
    return null;
  }
  return (visits: visits, end: end, commander: commander);
}
