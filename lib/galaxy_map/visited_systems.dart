import 'dart:convert' show LineSplitter, Utf8Decoder, jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:isolate' show Isolate;
import 'dart:math' as math;

import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart' show galaxyCell;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/player_journal/journal_log_file.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqlite3/sqlite3.dart' show OpenMode, sqlite3;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show
        Database,
        OpenDatabaseOptions,
        Transaction,
        databaseFactoryFfi,
        sqfliteFfiInit;

/// Where the file of [VisitedSystems] is looked for; variable for tests.
File Function() visitedSystemsFile = () => ednaDataFile('galaxy.db');

/// How far [VisitedSystems.importJournals] got among the remaining files.
typedef JournalImport = ({int done, int files});

const _insertSystemSql =
    'INSERT INTO system (address, name, x, y, z, cell, star_class) '
    'VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(address)';

/// Both EDSM ingestion paths add a row only when the address is unknown.
const _insertExternalSystemSql = '$_insertSystemSql DO NOTHING';

/// Known systems and commander visits, with a resumable journal import.
class VisitedSystems {
  VisitedSystems({
    final File Function()? file,
    final GalaxyCellChanges? cellChanges,
  }) : _file = file ?? (() => visitedSystemsFile()),
       cellChanges = cellChanges ?? GalaxyCellChanges();

  static final instance = VisitedSystems(cellChanges: GalaxyCellChanges.local);

  final File Function() _file;
  Database? _db;
  Future<Database?>? _opening;
  Future<int>? _importing;

  final GalaxyCellChanges cellChanges;

  /// The shared file, also used by the EDSM worker in another isolate.
  File get databaseFile => _file();

  /// Opens the shared schema before another connection uses its path.
  Future<String> openPath() async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    return db.path;
  }

  /// Adds visits since the last saved offset, returning the number added.
  Future<int> importJournals(
    final Directory directory, {
    final void Function(JournalImport progress)? progress,
  }) async {
    // A second caller must read the cursor after the first committed it.
    var pending = _importing;
    while (pending != null) {
      await pending;
      pending = _importing;
    }
    final importing = _import(directory, progress);
    _importing = importing;
    try {
      final added = await importing;
      if (added > 0) cellChanges.publishVisits();
      return added;
    } finally {
      _importing = null;
    }
  }

  Future<int> _import(
    final Directory directory,
    final void Function(JournalImport)? progress,
  ) async {
    final db = await _database();
    if (db == null) return 0;
    var added = 0;
    try {
      final rows = await db.rawQuery(
        'SELECT j.file, j.offset, j.commander_id, j.last_system_address, c.fid '
        'FROM journal_read j LEFT JOIN commander c ON c.id = j.commander_id '
        'WHERE j.id = 1',
      );
      final row = rows.firstOrNull;
      var previous = row == null
          ? null
          : JournalLogFileName.of(File(row['file'] as String));
      var offset = row?['offset'] as int? ?? 0;
      var fid = row?['fid'] as String?;
      // The cursor covers the active commander. Restore anyone else lazily
      // on their first Location, then keep their position across sessions.
      final lastAddresses = <int, int>{
        if (row case {
          'commander_id': final int id,
          'last_system_address': final int address,
        })
          id: address,
      };
      final journals = await journalLogFiles(playerJournalPath: directory);
      final fleets = await _loadFleets(db, journals, previous, offset);
      final files = journals
          .skipWhile((file) => previous != null && file.compareTo(previous) < 0)
          .toList();

      for (final (index, file) in files.indexed) {
        final sameFile = previous?.toString() == file.toString();
        final sameSession = previous?.started == file.started;
        final read = await _readJournal(
          file.file,
          fleets: fleets,
          from: sameFile ? offset : 0,
          fid: sameSession ? fid : null,
        );
        // Keep the cursor before a file that could not be read, so it is retried.
        if (read == null) break;
        if (!sameFile || read.end != offset) {
          // The file is read outside the transaction. Only its changes and
          // the matching cursor are committed together.
          final (count, cells) = await db.transaction((txn) async {
            final commanders = <String, int>{};
            for (final entry in read.commanders.entries) {
              await txn.execute(
                'INSERT INTO commander (fid, name) VALUES (?, ?) '
                'ON CONFLICT(fid) DO UPDATE SET '
                'name = COALESCE(excluded.name, commander.name)',
                [entry.key, entry.value],
              );
              final rows = await txn.rawQuery(
                'SELECT id FROM commander WHERE fid = ?',
                [entry.key],
              );
              commanders[entry.key] = rows.single['id'] as int;
            }
            final changedCells = await _storeSystems(
              txn,
              read.systems.values.toList(),
            );
            final batch = txn.batch();
            for (final visit in read.visits) {
              final id = commanders[visit.fid]!;
              if (visit.isLocation) {
                if (!lastAddresses.containsKey(id)) {
                  final last = await txn.rawQuery(
                    'SELECT system_address FROM visit WHERE commander_id = ? '
                    'ORDER BY at DESC LIMIT 1',
                    [id],
                  );
                  if (last.isNotEmpty) {
                    lastAddresses[id] = last.single['system_address'] as int;
                  }
                }
                if (lastAddresses[id] == visit.address) continue;
              }
              lastAddresses[id] = visit.address;
              batch.rawUpdate(
                'INSERT INTO visit (commander_id, system_address, at) '
                'VALUES (?, ?, ?) '
                'ON CONFLICT(commander_id, system_address, at) DO NOTHING',
                [id, visit.address, visit.at],
              );
            }
            for (final fid in read.fleets) {
              batch.execute(
                'INSERT OR REPLACE INTO galaxy_fleet (commander_id, snapshot) VALUES (?, ?)',
                [commanders[fid], jsonEncode(fleets[fid]!.toJson())],
              );
            }
            final current = commanders[read.fid];
            batch.execute(
              'INSERT OR REPLACE INTO journal_read '
              '(id, file, offset, commander_id, last_system_address) '
              'VALUES (1, ?, ?, ?, ?)',
              [file.toString(), read.end, current, lastAddresses[current]],
            );
            final results = await batch.apply();
            final count = results.whereType<int>().fold<int>(
              0,
              (sum, count) => sum + count,
            );
            return (count, changedCells);
          });
          added += count;
          cellChanges.publish(cells);
        }
        previous = file;
        offset = read.end;
        fid = read.fid;
        progress?.call((done: index + 1, files: files.length));
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: the journal cannot be imported: $error');
    }
    return added;
  }

  /// Older v3 cursors already cover journal entries that the map did not
  /// previously need. Backfill only fleets, once, without replaying visits
  /// or replacing systems with older data.
  static Future<Map<String, FleetManifest>> _loadFleets(
    final Database db,
    final List<JournalLogFileName> journals,
    final JournalLogFileName? cursor,
    final int offset,
  ) async {
    final rows = await db.rawQuery(
      'SELECT c.fid, f.snapshot FROM galaxy_fleet f JOIN commander c ON c.id = f.commander_id',
    );
    if (rows.isNotEmpty ||
        cursor == null ||
        journals.isEmpty ||
        (await db.rawQuery('SELECT 1 FROM commander LIMIT 1')).isEmpty) {
      return {
        for (final row in rows)
          row['fid'] as String: FleetManifest(
            jsonDecode(row['snapshot'] as String) as Map<String, dynamic>,
          ),
      };
    }
    final fleets = await Isolate.run(
      () => _backfillFleets(journals, cursor, offset),
    );
    final batch = db.batch();
    for (final entry in fleets.entries) {
      batch.execute(
        'INSERT OR REPLACE INTO galaxy_fleet (commander_id, snapshot) '
        'SELECT id, ? FROM commander WHERE fid = ?',
        [jsonEncode(entry.value.toJson()), entry.key],
      );
    }
    await batch.commit(noResult: true);
    return fleets;
  }

  /// Last confirmed positions for exactly one commander. StoredShips
  /// often gives only a name for remote ships. Never guess which of two
  /// identically named systems the game meant.
  Future<List<FleetLocation>> fleetLocations(final String fid) async {
    final db = await _database();
    if (db == null || fid.isEmpty) return const [];
    final rows = await db.rawQuery(
      'SELECT snapshot FROM galaxy_fleet WHERE commander_id = '
      '(SELECT id FROM commander WHERE fid = ?)',
      [fid],
    );
    if (rows.isEmpty) return const [];
    final fleet = FleetManifest(
      jsonDecode(rows.single['snapshot'] as String) as Map<String, dynamic>,
    );
    final locations = fleet.locations();
    final names = {
      for (final item in locations)
        if (item.address == null) item.system,
    };
    if (names.isEmpty) return locations;
    final params = List.filled(names.length, '?').join(',');
    final systems = await db.rawQuery(
      'SELECT name, MIN(address) AS address FROM system WHERE name IN ($params) '
      'GROUP BY name HAVING COUNT(*) = 1',
      names.toList(),
    );
    return fleet.locations({
      for (final system in systems)
        system['name'] as String: system['address'].toString(),
    });
  }

  /// Updates known systems by address, leaving the visit history alone.
  Future<void> upsertSystems(final Iterable<GalaxySystem> systems) =>
      _writeSystems(systems);

  /// Adds external systems whose addresses are not known yet.
  Future<void> insertExternalSystems(final Iterable<GalaxySystem> systems) =>
      _writeSystems(systems, external: true);

  Future<void> _writeSystems(
    final Iterable<GalaxySystem> systems, {
    final bool external = false,
  }) async {
    if (systems.isEmpty) return;
    final db = await _database();
    if (db == null) return;
    try {
      final observations = <int, _SystemObservation>{};
      for (final system in systems) {
        final observation = _positionedSystem(system);
        if (observation == null) continue;
        if (external) {
          observations.putIfAbsent(observation.address, () => observation);
        } else {
          final previous = observations[observation.address];
          observations[observation.address] = (
            address: observation.address,
            name: observation.name,
            position: observation.position,
            cell: observation.cell,
            starClass: observation.starClass ?? previous?.starClass,
          );
        }
      }
      if (observations.isEmpty) return;
      final cells = await db.transaction(
        (txn) => _storeSystems(
          txn,
          observations.values.toList(),
          external: external,
        ),
      );
      cellChanges.publish(cells);
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: systems cannot be stored: $error');
    }
  }

  static const _upsertSystemSql =
      '$_insertSystemSql DO UPDATE SET '
      'name = excluded.name, '
      'x = COALESCE(excluded.x, system.x), '
      'y = COALESCE(excluded.y, system.y), '
      'z = COALESCE(excluded.z, system.z), '
      'cell = COALESCE(excluded.cell, system.cell), '
      'star_class = COALESCE(excluded.star_class, system.star_class) '
      'WHERE system.name IS NOT excluded.name '
      'OR (excluded.x IS NOT NULL AND system.x IS NOT excluded.x) '
      'OR (excluded.y IS NOT NULL AND system.y IS NOT excluded.y) '
      'OR (excluded.z IS NOT NULL AND system.z IS NOT excluded.z) '
      'OR (excluded.cell IS NOT NULL AND system.cell IS NOT excluded.cell) '
      'OR (excluded.star_class IS NOT NULL AND system.star_class IS NOT excluded.star_class)';

  static Future<Set<int>> _storeSystems(
    final Transaction txn,
    final List<_SystemObservation> systems, {
    final bool external = false,
  }) async {
    if (systems.isEmpty) return {};
    final oldCells = <int, int>{};
    if (!external) {
      // Include the old cell for a position correction and for metadata-only
      // updates to a star whose coordinates are already known.
      for (var start = 0; start < systems.length; start += 512) {
        final ids = systems
            .getRange(start, math.min(start + 512, systems.length))
            .map((system) => system.address);
        for (final row in await txn.rawQuery(
          'SELECT address, cell FROM system WHERE address IN (${ids.join(',')}) AND cell IS NOT NULL',
        )) {
          oldCells[row['address'] as int] = row['cell'] as int;
        }
      }
    }
    final batch = txn.batch();
    final sql = external ? _insertExternalSystemSql : _upsertSystemSql;
    for (final system in systems) {
      batch.rawUpdate(sql, _systemValues(system));
    }
    final counts = await batch.apply();
    final changed = <int>{};
    for (final (index, system) in systems.indexed) {
      if (counts[index] == 0) continue;
      if (oldCells[system.address] case final old?) changed.add(old);
      if (system.cell case final cell?) changed.add(cell);
    }
    return changed;
  }

  /// Stream a catalogue in the import isolate. Publish new cells only after
  /// each batch commits, including batches before cancellation or failure.
  static Future<void> writeCatalogue(
    final String path,
    final Stream<String> lines, {
    required final GalaxySystem? Function(String line) decode,
    required final String dumpOf,
    required final void Function(Set<int> cells) onCommit,
  }) async {
    final db = sqlite3.open(path, mode: OpenMode.readWrite);
    try {
      db.execute('PRAGMA busy_timeout = 10000');
      final insert = db.prepare(_insertExternalSystemSql);
      try {
        final changed = <int>{};
        var inBatch = 0;
        void commit() {
          db.execute('COMMIT');
          onCommit(Set.of(changed));
          changed.clear();
          inBatch = 0;
        }

        var complete = false;
        await for (final line in lines) {
          if (line.trim() == ']') complete = true;
          final system = decode(line);
          if (system == null) continue;
          final observation = _positionedSystem(system);
          if (observation == null) continue;
          if (inBatch == 0) db.execute('BEGIN IMMEDIATE');
          insert.execute(_systemValues(observation));
          if (db.updatedRows != 0) changed.add(observation.cell!);
          if (++inBatch == 10000) commit();
        }
        if (!complete) {
          throw const FormatException('Incomplete EDSM systems dump');
        }
        if (inBatch != 0) commit();
      } finally {
        insert.close();
      }
      final count = db
          .select(
            'SELECT COUNT(*) AS systems FROM system WHERE cell IS NOT NULL',
          )
          .single['systems'];
      db.execute(
        'INSERT OR REPLACE INTO edsm_catalogue (id, systems, dump_of) VALUES (1, ?, ?)',
        [count, dumpOf],
      );
    } finally {
      db.close();
    }
  }

  /// Systems visited by [commander] (their FID), newest visit first.
  /// A null FID includes visits from every commander.
  Future<List<GalaxySystem>> all({final String? commander}) async {
    final db = await _database();
    if (db == null) return const [];
    try {
      final rows = await db.rawQuery(
        'SELECT s.address, s.name, s.x, s.y, s.z, s.star_class, v.visits, v.last_visit '
        'FROM (SELECT system_address, COUNT(*) AS visits, MAX(at) AS last_visit '
        'FROM visit '
        '${commander == null ? '' : 'WHERE commander_id = (SELECT id FROM commander WHERE fid = ?) '}'
        'GROUP BY system_address) v JOIN system s ON s.address = v.system_address '
        'WHERE s.cell IS NOT NULL ORDER BY v.last_visit DESC',
        [?commander],
      );
      return [
        for (final row in rows)
          GalaxySystem(
            address: row['address'] as int,
            name: row['name'] as String,
            x: (row['x'] as num).toDouble(),
            y: (row['y'] as num).toDouble(),
            z: (row['z'] as num).toDouble(),
            starClass: row['star_class'] as String?,
            visits: row['visits'] as int,
            lastVisit: DateTime.fromMillisecondsSinceEpoch(
              (row['last_visit'] as int) * 1000,
              isUtc: true,
            ),
          ),
      ];
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: visited systems cannot be read: $error');
      return const [];
    }
  }

  Future<void> close() async {
    await _importing;
    final db = _db ?? await _opening;
    _db = null;
    await db?.close();
  }

  Future<Database?> _database() async =>
      _db ?? await (_opening ??= _open().whenComplete(() => _opening = null));

  Future<Database?> _open() async {
    try {
      sqfliteFfiInit();
      final file = _file();
      await file.parent.create(recursive: true);
      return _db = await databaseFactoryFfi.openDatabase(
        file.path,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) async {
            await db.execute('PRAGMA busy_timeout = 10000');
            await db.rawQuery('PRAGMA journal_mode = WAL');
            await db.execute('PRAGMA foreign_keys = ON');
          },
          onCreate: (db, _) => _create(db),
          onOpen: (db) async {
            await db.execute(
              'CREATE INDEX IF NOT EXISTS visit_commander_time '
              'ON visit (commander_id, at DESC, system_address DESC)',
            );
            await db.execute(
              'CREATE TABLE IF NOT EXISTS galaxy_fleet ('
              'commander_id INTEGER PRIMARY KEY REFERENCES commander(id), snapshot TEXT NOT NULL)',
            );
          },
          onUpgrade: (db, from, _) async {
            if (from < 3) {
              // Rebuild from the journals, including the import cursor.
              for (final table in [
                'journal_read',
                'visit',
                'system',
                'visited_system',
              ]) {
                await db.execute('DROP TABLE IF EXISTS $table');
              }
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
      'CREATE TABLE system (address INTEGER PRIMARY KEY, name TEXT NOT NULL, '
      'x REAL, y REAL, z REAL, cell INTEGER, star_class TEXT)',
    );
    await db.execute('CREATE INDEX system_name ON system (name)');
    await db.execute(
      'CREATE INDEX system_cell ON system (cell) WHERE cell IS NOT NULL',
    );
    await db.execute(
      'CREATE TABLE commander (id INTEGER PRIMARY KEY, fid TEXT NOT NULL UNIQUE, '
      'name TEXT)',
    );
    await db.execute(
      'CREATE TABLE visit (commander_id INTEGER NOT NULL REFERENCES commander(id), '
      'system_address INTEGER NOT NULL REFERENCES system(address), at INTEGER NOT NULL, '
      'PRIMARY KEY (commander_id, system_address, at)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE TABLE journal_read (id INTEGER PRIMARY KEY, file TEXT NOT NULL, '
      'offset INTEGER NOT NULL, commander_id INTEGER REFERENCES commander(id), '
      'last_system_address INTEGER)',
    );
    await db.execute(
      'CREATE TABLE edsm_catalogue (id INTEGER PRIMARY KEY, '
      'systems INTEGER NOT NULL, dump_of TEXT NOT NULL)',
    );
  }
}

typedef _Visit = ({String fid, int address, int at, bool isLocation});

typedef _SystemObservation = ({
  int address,
  String name,
  GalaxySystem? position,
  int? cell,
  String? starClass,
});

_SystemObservation? _positionedSystem(final GalaxySystem system) {
  final address = system.address;
  final cell = galaxyCell(system.x, system.y, system.z);
  if (address == null || address < 0 || cell == null) return null;
  return (
    address: address,
    name: system.name,
    position: system,
    cell: cell,
    starClass: _starClass(system.starClass),
  );
}

List<Object?> _systemValues(final _SystemObservation system) => [
  system.address,
  system.name,
  system.position?.x,
  system.position?.y,
  system.position?.z,
  system.cell,
  system.starClass,
];

String? _starClass(final Object? value) {
  final text = value is String ? value.trim() : null;
  return text?.isNotEmpty == true ? text : null;
}

Future<Map<String, FleetManifest>> _backfillFleets(
  final List<JournalLogFileName> journals,
  final JournalLogFileName cursor,
  final int offset,
) async {
  final fleets = <String, FleetManifest>{};
  DateTime? session;
  String? fid;
  for (final journal in journals) {
    if (journal.isNewerThan(cursor)) break;
    final read = await _readJournal(
      journal.file,
      from: 0,
      fid: session == journal.started ? fid : null,
      fleets: fleets,
      fleetOnly: true,
      until: journal.compareTo(cursor) == 0 ? offset : null,
    );
    session = journal.started;
    fid = read?.fid;
  }
  return fleets;
}

/// Processes only complete lines after [from]. The commander carries over
/// to the next part of the same session until the journal identifies another.
Future<
  ({
    Map<String, String?> commanders,
    Map<int, _SystemObservation> systems,
    List<_Visit> visits,
    Set<String> fleets,
    int end,
    String? fid,
  })?
>
_readJournal(
  final File file, {
  required final int from,
  required String? fid,
  required Map<String, FleetManifest> fleets,
  bool fleetOnly = false,
  int? until,
}) async {
  final commanders = <String, String?>{?fid: null};
  final systems = <int, _SystemObservation>{};
  final visits = <_Visit>[];
  final updated = <String>{};
  try {
    final last = await endOfLastLine(file);
    final end = until == null ? last : math.min(last, until);
    if (end > from) {
      final lines = file
          .openRead(from, end)
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.contains('"Commander"') &&
            (fleetOnly ||
                (!line.contains('"StarPos"') &&
                    !line.contains('"StartJump"') &&
                    !line.contains('"FSDTarget"'))) &&
            !FleetManifest.journalLine.hasMatch(line)) {
          continue;
        }
        final Object? json;
        try {
          json = jsonDecode(line);
        } on FormatException {
          continue;
        }
        if (json is! Map<String, dynamic>) continue;
        final event = json['event'];
        if (event == 'Commander' || event == 'LoadGame') {
          if (json['FID'] case final String id when id.isNotEmpty) {
            fid = id;
            final name = event == 'Commander'
                ? json['Name']
                : json['Commander'];
            commanders[id] = name is String && name.isNotEmpty
                ? name
                : commanders[id];
          }
        }
        if (fid != null &&
            (event == 'Commander' || FleetManifest.events.contains(event))) {
          fleets.putIfAbsent(fid, FleetManifest.new).apply(json);
          updated.add(fid);
        }
        if (fleetOnly) continue;
        switch (event) {
          case 'StartJump' when json['JumpType'] == 'Hyperspace':
          case 'FSDTarget':
            final address = json['SystemAddress'];
            final name = json['event'] == 'FSDTarget'
                ? (json['Name'] ?? json['StarSystem'])
                : json['StarSystem'];
            if (address is! int ||
                address < 0 ||
                name is! String ||
                name.isEmpty) {
              continue;
            }
            final previous = systems[address];
            systems[address] = (
              address: address,
              name: name,
              position: previous?.position,
              cell: previous?.cell,
              starClass: _starClass(json['StarClass']) ?? previous?.starClass,
            );
          case 'FSDJump' || 'CarrierJump' || 'Location':
            final system = JumpLog.systemOf(json);
            if (system == null) continue;
            final address = system.address;
            if (address == null || address < 0) continue;
            final cell = galaxyCell(system.x, system.y, system.z);
            if (cell == null) continue;
            systems[address] = (
              address: address,
              name: system.name,
              position: system,
              cell: cell,
              starClass:
                  _starClass(system.starClass) ?? systems[address]?.starClass,
            );
            final who = fid;
            final at = DateTime.tryParse('${json['timestamp']}');
            if (who == null || at == null) continue;
            visits.add((
              fid: who,
              address: address,
              at: at.millisecondsSinceEpoch ~/ 1000,
              isLocation: json['event'] == 'Location',
            ));
        }
      }
    }
    return (
      commanders: commanders,
      systems: systems,
      visits: visits,
      fleets: updated,
      end: end > from ? end : from,
      fid: fid,
    );
  } on FileSystemException {
    return null;
  }
}
