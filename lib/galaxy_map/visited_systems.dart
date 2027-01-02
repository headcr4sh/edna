import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:isolate' show Isolate, ReceivePort, SendPort;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List, Uint32List;

import 'package:edna/carrier/carrier_orders.dart';
import 'package:edna/carrier/carrier_tracker.dart' show CarrierTracker;
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/carrier/fleet_carrier_store.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/codex/codex_find_store.dart' show CodexFindStore;
import 'package:edna/colonisation/construction_store.dart';
import 'package:edna/colonisation/plan_store.dart';
import 'package:edna/data/checkpoint_store.dart' show CheckpointStore;
import 'package:edna/data/edna_database.dart' show EdnaDatabase;
import 'package:edna/data/edna_database_native.dart' show EdnaDatabaseNative;
import 'package:edna/player_journal/journal_reader.dart';
import 'package:edna/player_journal/journal_state.dart' show JournalState;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/ship/ship_tracker.dart' show ShipTracker;
import 'package:edna/player_state/state_table_store.dart' show StateTableStore;
import 'package:edna/status/status_store.dart' show StatusStore;
import 'package:edna/hostile/commander_db.dart' show CommanderDb;
import 'package:edna/hostile/encounter_tracker.dart'
    show EncounterTracker, JournalEncounters;
import 'package:edna/data/kept_state_store.dart';
import 'package:edna/earnings/session_history_store.dart';
import 'package:edna/frontier/capi_model.dart' show CapiCarrier;
import 'package:edna/fleet/fleet.dart' show OwnedShip;
import 'package:edna/fleet/fleet_manifest.dart';
import 'package:edna/galaxy_map/commander_key.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/catalogue_gzip.dart' show GzipPoint;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart' show galaxyCell;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/journal_writer.dart';
import 'package:edna/galaxy_map/procedural_names.dart';
import 'package:edna/galaxy_map/system_address.dart' show parseSystemAddress;
import 'package:edna/mining/edtools_res.dart' show ResKind;
import 'package:edna/mining/res_sightings.dart'
    show ResSighting, ResSightingTracker;
import 'package:edna/mining/res_store.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/player_journal/companion_file.dart';
import 'package:edna/player_journal/companion_files.dart';
import 'package:edna/player_journal/event_record/player_journal_event_record.dart';
import 'package:edna/player_journal/journal_event_catalogue.dart'
    show journalEventDefinition;
import 'package:edna/player_journal/journal_log_file.dart';
import 'package:edna/player_journal/telepresence.dart';
import 'package:edna/player_state/player_state_store.dart';
import 'package:edna/player_state/player_state.dart';
import 'package:edna/player_state/player_states.dart';
import 'package:edna/system_map/body_store.dart';
import 'package:edna/system_map/scan_events.dart';
import 'package:edna/system_map/scan_progress_store.dart';
import 'package:edna/system_map/station_store.dart';
import 'package:edna/system_map/system_body.dart'
    show SystemBody, SystemScanRows, resourceReserveLevels;
import 'package:edna/system_map/system_station.dart';
import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, mapEquals, visibleForTesting;
import 'package:sqlite3/sqlite3.dart' show jsonb, sqlite3;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, OpenDatabaseOptions, SqfliteDatabaseExecutorExt, Transaction;

/// Where the file of [VisitedSystems] is looked for; variable for tests.
File Function() visitedSystemsFile = () => ednaDataFile('galaxy.db');

/// The database was last opened by a newer version of E.D.N.A.
final class GalaxySchemaTooNew implements Exception {
  const GalaxySchemaTooNew(this.found, this.supported);

  final int found;
  final int supported;

  @override
  String toString() =>
      'Galaxy database schema $found exceeds supported version $supported';
}

/// How far [VisitedSystems.importJournals] got among the remaining files.
typedef JournalImport = ({int done, int files});

/// Progress through bytes after the stored cursor. `index` is
/// one-based and counts only files with new data. Both byte counts cover
/// the entire import, not just the current file.
typedef JournalByteProgress = ({
  String file,
  int index,
  int files,
  int bytes,
  int totalBytes,
});

/// Rows prepared by one Spansh parser.
typedef CatalogueBatch = ({Object systems, String sectors, Uint32List cells});

/// Commit consecutive parser batches and report inserted rows per batch.
typedef CatalogueWrite = Future<List<int>> Function(List<CatalogueBatch>);

/// One resumable position in a specific generation of a Spansh file.
typedef CatalogueResume = ({
  String path,
  DateTime modified,
  String? etag,
  int total,
  int processed,
  int added,
  GzipPoint point,
});

const _insertSectorsSql =
    'INSERT OR IGNORE INTO sector (id, name) '
    'SELECT value ->> 0, value ->> 1 FROM json_each(?)';

String _encodeSectors(final Iterable<int> ids) => jsonEncode([
  for (final id in ids)
    if (sectorLabel(id).isNotEmpty) [id, sectorLabel(id)],
]);

const _insertSystemSql =
    'INSERT INTO system (address, name, x, y, z, cell, star_class) '
    'VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(address)';

/// External data never replaces a system we already know.
const _insertExternalSystemSql = '$_insertSystemSql DO NOTHING';

/// Known systems and commander visits, with a resumable journal import.
class VisitedSystems {
  VisitedSystems({
    final File Function()? file,
    final GalaxyCellChanges? cellChanges,
  }) : _file = file ?? (() => visitedSystemsFile()),
       _startup = false,
       cellChanges = cellChanges ?? GalaxyCellChanges();

  VisitedSystems._startup(File file)
    : _file = (() => file),
      _startup = true,
      cellChanges = GalaxyCellChanges();

  static final instance = VisitedSystems(cellChanges: GalaxyCellChanges.local);

  @visibleForTesting
  static const schemaVersion = 37;

  final File Function() _file;
  final bool _startup;
  Database? _db;
  Future<Database?>? _opening;
  Future<int>? _importing;

  final GalaxyCellChanges cellChanges;

  /// The version of this journal importer, from
  /// `assets/journal-importer.json` (see [loadJournalImporterVersion]): a
  /// position in `journal_read` reached by a lower `importer_version` is
  /// forgotten, and the import starts from the first journal. 0: unknown,
  /// nothing is read again.
  int importerVersion = 0;
  final _stationTypes = <(int, String), String?>{};
  (String, int)? _stationCursor;

  /// Which of them `station_hint` has, `null` if that is not known.
  Map<(int, String), String?>? _stationTypesSaved;

  /// The states of the commanders, as far as the journal is read.
  PlayerStates? _players;

  /// Told what is known of the commander who played last, and which parts of
  /// it changed: after they are saved, and first of all once they are loaded.
  void Function(PlayerState state, Set<PlayerPart> parts)? get onPlayer =>
      _onPlayer;
  void Function(PlayerState state, Set<PlayerPart> parts)? _onPlayer;
  set onPlayer(void Function(PlayerState, Set<PlayerPart>)? value) {
    _onPlayer = value;
    _shown = null;
  }

  /// The state [onPlayer] was told of last.
  PlayerState? _shown;

  void _tellPlayer(final Set<PlayerPart> changed) {
    final state = _players?.state;
    if (_onPlayer == null) return;
    if (state == null) {
      if (_shown != null && _players != null) {
        _shown = null;
        final empty = PlayerState();
        _onPlayer!(empty, empty.parts.keys.toSet());
      }
      return;
    }
    // Another commander, or read back from the database.
    final parts = identical(state, _shown) ? changed : state.parts.keys.toSet();
    _shown = state;
    if (parts.isNotEmpty) _onPlayer!(state, parts);
  }

  /// Counts the imports which brought more than the state of the commander:
  /// systems, bodies, stations, the fleet, the carrier, construction sites.
  final ValueNotifier<int> imports = ValueNotifier(0);

  /// Counts the imports which kept Resource Extraction Sites, see
  /// [resSightings].
  final ValueNotifier<int> resChanges = ValueNotifier(0);

  /// The systems of those kept, until the journal tells where they are.
  final _unplacedRes = <int>{};

  /// Counts the imports which kept something of other commanders, see
  /// [commanders].
  final ValueNotifier<int> commanderChanges = ValueNotifier(0);

  /// The keys of the commanders met, once an import asked for them.
  Set<String>? _metCommanders;

  /// System addresses with new local scan data, published after commit.
  Stream<Set<int>> get scanChanges => cellChanges.scans;

  Future<bool> editSystemReserves(int address, String? level) async {
    if (address <= 0 ||
        level != null && !resourceReserveLevels.contains(level)) {
      return false;
    }
    final db = await _database();
    if (db == null) return false;
    await BodyStore.editSystemReserves(db, address, level);
    cellChanges.publishScans({address});
    return true;
  }

  Future<void> detachStations(int address, int bodyId) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    if (await StationStore.detach(db, address, bodyId) > 0) {
      cellChanges.publishScans({address});
    }
  }

  Future<ColonyPlan> colonyPlan(
    String fid,
    int address,
    Map<String, Object?> params,
  ) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    final result = await db.transaction(
      (txn) => PlanStore.request(txn, fid, address, params),
    );
    if (params.containsKey('facility') ||
        params.containsKey('pause') ||
        params.containsKey('delete') ||
        params.containsKey('demolition') ||
        (params.containsKey('blueprint') && params['blueprint'] != 'preview') ||
        params.containsKey('slots')) {
      cellChanges.publishScans({address});
    }
    return result;
  }

  Future<String?> stationType(int market) async {
    final db = await _database();
    return db == null ? null : StationStore.typeByMarket(db, market);
  }

  Future<bool> editStation(int market, String? name) async {
    final db = await _database();
    if (db == null) return false;
    final address = await StationStore.edit(db, market, name);
    if (address == null) return false;
    cellChanges.publishScans({address});
    return true;
  }

  /// A consistent snapshot of local measurements and one commander's progress.
  Future<SystemScanRows> scans(final int address, final String? fid) async {
    final db = await _database();
    if (db == null) {
      return (
        reserveLevel: null,
        bodies: const <SystemBody>[],
        stations: const <SystemStation>[],
        progress: const <Map<String, dynamic>>[],
      );
    }
    return EdnaDatabase.snapshot(db.path, (reader) async {
      return (
        reserveLevel: await BodyStore.systemReserves(reader, address),
        bodies: await BodyStore.read(reader, address),
        stations: await StationStore.read(reader, address),
        progress: await ScanProgressStore.read(reader, address, fid),
      );
    });
  }

  /// The shared file, also used by read-only connections in other isolates.
  File get databaseFile => _file();

  /// Opens the shared schema before another connection uses its path.
  Future<String> openPath() async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    return db.path;
  }

  /// Checks the existing database before startup can write any settings.
  static Future<void> checkSchemaAtStartup() async {
    final file = visitedSystemsFile();
    if (!await file.exists()) return;
    _verifySchema(
      EdnaDatabaseNative.read(
        file.path,
        (db) => db.select('PRAGMA user_version').single['user_version'] as int,
      ),
    );
  }

  /// Runs before the live writer opens. Keep file I/O, parsing and SQLite
  /// on one worker, sending only progress to the startup screen. The worker
  /// cannot read the asset bundle: [importerVersion] is handed over.
  ///
  /// [until] is where the session is going to begin, see
  /// `SessionCheckpoints.load`: what comes after it is left to the session,
  /// which hands it over, see [importJournals].
  static Future<int> importAtStartup(
    Directory directory, {
    required void Function(JournalByteProgress) onBytes,
    final int importerVersion = 0,
    final JournalPosition? until,
  }) => instance._importInWorker(
    visitedSystemsFile(),
    directory,
    onBytes: onBytes,
    importerVersion: importerVersion,
    until: until,
  );

  Future<int> _importInWorker(
    final File file,
    final Directory directory, {
    required final void Function(JournalByteProgress) onBytes,
    required final int importerVersion,
    final bool fromStart = false,
    final JournalPosition? until,
  }) async {
    final updates = ReceivePort();
    final port = updates.sendPort;
    updates.cast<JournalByteProgress>().listen(onBytes);
    try {
      final materials = ConstructionMaterials.current;
      final (added, stations) = await Isolate.run(() {
        ConstructionMaterials.current = materials;
        return _replay(
          file,
          directory,
          port,
          importerVersion,
          fromStart,
          until,
        );
      });
      _stationCursor = stations.cursor;
      _stationTypesSaved = null;
      _stationTypes
        ..clear()
        ..addAll(stations.types);
      _metCommanders = null;
      return added;
    } finally {
      updates.close();
    }
  }

  static Future<
    (int, ({(String, int)? cursor, Map<(int, String), String?> types}) stations)
  >
  _replay(
    File file,
    Directory directory,
    SendPort port,
    int importerVersion,
    bool fromStart,
    JournalPosition? until,
  ) async {
    final store = VisitedSystems._startup(file)
      ..importerVersion = importerVersion;
    final interval = Stopwatch();
    var index = 0;
    try {
      final added = await store._queued(
        () => store._import(
          directory,
          null,
          null,
          (p) {
            if (p.index == index &&
                p.bytes < p.totalBytes &&
                interval.elapsedMilliseconds < 500) {
              return;
            }
            index = p.index;
            interval
              ..reset()
              ..start();
            port.send(p);
          },
          fromStart: fromStart,
          until: until,
        ),
      );
      return (
        added,
        (cursor: store._stationCursor, types: store._stationTypes),
      );
    } finally {
      await store.close();
    }
  }

  /// Adds visits since the last saved offset, returning the number added.
  /// [onBytes] snapshots the pending byte ranges for the startup display.
  /// Live updates skip this preflight and only report [progress] per file.
  ///
  /// With [live] the journals are read just as far as the session has. Nothing
  /// is read while it returns `null`. The position does not go on for events
  /// of which nothing is kept, unless [all].
  Future<int> importJournals(
    final Directory directory, {
    final JournalState? Function()? live,
    final void Function(JournalImport progress)? progress,
    final void Function(JournalByteProgress progress)? onBytes,
    final bool all = false,
  }) async {
    // Asked once it is its turn: the session went on meanwhile.
    return _queued(() async {
      final state = live?.call();
      if (live != null && state == null) return 0;
      return _import(directory, state, progress, onBytes, all: all);
    });
  }

  /// Tells [onPlayer] what is saved, if there is no journal to import.
  Future<void> showPlayer() => _queued(() async {
    final db = await _database();
    if (db == null) return 0;
    await _loadPlayers(db);
    _tellPlayer(const {});
    return 0;
  });

  Future<PlayerStates> _loadPlayers(final Database db) async {
    if (_players case final players?) return players;
    final row = (await db.rawQuery(
      'SELECT file, offset, commander_id AS fid FROM journal_read '
      'WHERE id = 1',
    )).firstOrNull;
    final players = await PlayerStateStore.load(
      db,
      current: row?['fid'] as String?,
      position: row == null
          ? null
          : (row['file']! as String, row['offset']! as int),
    );
    await PlayerStateStore.takeKept(db, players);
    return _players = players;
  }

  /// Without a database nothing is kept, but the session goes on.
  void _takeOnly(final JournalState live) {
    final players = _players ??= PlayerStates();
    final changed = <PlayerPart>{};
    for (final record in live.records) {
      final json = record.rawJson;
      if (json['event'] == 'ClearSavedGame') {
        if (json['FID'] case final String id when id.isNotEmpty) {
          players.forget(id);
        }
        continue;
      }
      if (_commanderOf(json) case final fid?) {
        if (json['event'] == 'NewCommander') players.forget(fid);
        players.current = fid;
      }
      if (players.current case final fid?) {
        changed.addAll(players.apply(fid, json, record.companion));
      }
    }
    if (live.position case final position?) live.onRead?.call(position);
    _tellPlayer(changed);
  }

  /// Reads every journal again from the first one, as Preferences > General
  /// asks, in a worker like [importAtStartup] while the live imports wait;
  /// what is kept stays.
  Future<int> readJournalsAgain(
    final Directory directory, {
    required final void Function(JournalByteProgress) onBytes,
  }) async {
    final added = await _queued(
      () => _importInWorker(
        _file(),
        directory,
        onBytes: onBytes,
        importerVersion: importerVersion,
        fromStart: true,
      ),
    );
    _players = null;
    resChanges.value++;
    commanderChanges.value++;
    return added;
  }

  // The type hints are saved with the cursor. A cursor of before schema 37
  // has none: recover just those of the visit, up to that exact cursor, once.
  // Never apply old transactions or borrow hints from later events.
  Future<void> _restoreStationTypes(
    List<JournalLogFileName> journals,
    JournalLogFileName cursor,
    int offset,
  ) async {
    _stationTypes.clear();
    JournalLogFileName? previous;
    var remote = false;
    for (final part in journals) {
      if (part.isNewerThan(cursor)) break;
      if (part.started != cursor.started) continue;
      if (!_continuesSession(previous, part)) {
        _stationTypes.clear();
        remote = false;
      }
      final read = await _readJournal(
        part.file,
        from: 0,
        until: part.compareTo(cursor) == 0 ? offset : null,
        fid: null,
        telepresence: remote,
        stationTypes: _stationTypes,
        stationContextOnly: true,
      );
      previous = read == null ? null : part;
      remote = read?.telepresence ?? false;
    }
    if (!_continuesSession(previous, cursor)) _stationTypes.clear();
  }

  /// What later events are understood with; `null` if it cannot be used.
  static Object? _encounterContext(final Object? saved) {
    if (saved is! String) return null;
    try {
      final json = jsonDecode(saved) as Object?;
      JournalEncounters(const {}).restoreContext(json);
      return json;
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: no context of the encounters: $error');
      return null;
    }
  }

  Future<int> _queued(final Future<int> Function() run) async {
    // A second caller must read the cursor after the first committed it.
    var pending = _importing;
    while (pending != null) {
      await pending;
      pending = _importing;
    }
    final importing = run();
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
    final JournalState? live,
    final void Function(JournalImport)? progress,
    final void Function(JournalByteProgress)? onBytes, {
    final bool fromStart = false,
    final bool all = false,
    final JournalPosition? until,
  }) async {
    final db = await _database();
    if (db == null) {
      if (live != null) _takeOnly(live);
      return 0;
    }
    var added = 0;
    StartupJournalWriter? startup;
    Future<T> writeFile<T>(
      Future<T> Function(JournalWriter) write, {
      bool commit = true,
    }) async {
      if (!_startup) {
        return db.transaction((txn) => write(JournalWriter.live(txn)));
      }
      // Use the ordinary schema and cursor handling. Switch connections
      // only if there is actually a file to write, never in a transaction.
      if (startup == null) {
        final path = db.path;
        await db.close();
        _db = null;
        startup = StartupJournalWriter(path);
      }
      return startup!.transaction(write, commit: commit);
    }

    var resKept = false;
    var commandersKept = false;
    var complete = false;
    var more = false;
    final changed = <PlayerPart>{};
    final companions = CompanionFiles(directory);
    try {
      final stored = (await db.rawQuery(
        'SELECT * FROM journal_read WHERE id = 1',
      )).firstOrNull;
      // A position an older importer reached is forgotten: every journal
      // is read again from the first one. The position keeps the version
      // of the importer which reached it, so a reading which stopped goes
      // on from there, and one which reached the newest journal is done.
      final readBy = stored?['importer_version'] as int? ?? 0;
      final row = fromStart || readBy < importerVersion ? null : stored;
      final version = math.max(readBy, importerVersion);
      // When the reading from the first journal began, until it reaches
      // the newest one; when the last one did.
      final fullReadStarted = row == null
          ? DateTime.now().millisecondsSinceEpoch
          : row['full_read_started'] as int?;
      final fullReadAt = stored?['full_read_at'] as int?;
      final migration = fullReadStarted == null
          ? null
          : await _CareerMigration.load(db);
      var readAll = true;
      final cursor = _cursorFile(row);
      final offset = row?['offset'] as int? ?? 0;
      final reached = cursor == null ? null : (cursor.toString(), offset);
      if (_players?.position != reached) _players = null;
      final fresh = _players == null;
      final players = _players ??= await PlayerStateStore.load(
        db,
        current: row?['commander_id'] as String?,
        position: reached,
      );
      // Logs of older versions wait for their commander to be known.
      var named = fresh;
      players.since = fullReadStarted;
      // The cursor covers the active commander. Restore anyone else lazily
      // on their first Location, then keep their position across sessions.
      final lastAddresses = <String, int>{
        if (row case {
          'commander_id': final String fid,
          'last_system_address': final int address,
        })
          fid: address,
      };
      // FSS can emit many bursts in one system. When the live reader is
      // still on our cursor file, only its tail needs reading. On rotation
      // always discover and sort every intervening file.
      final position = live?.position;
      final active = position == null
          ? null
          : JournalLogFileName.of(File(position.path));
      final restoreTypes =
          cursor != null && _stationCursor != (cursor.toString(), offset);
      final typesSaved = row?['station_hints'] == 1;
      final journals =
          cursor != null &&
              (!restoreTypes || typesSaved || cursor.part == 1) &&
              active != null &&
              active.file.parent.path == directory.path &&
              active.compareTo(cursor) == 0
          ? [active]
          : await journalLogFiles(playerJournalPath: directory);
      final colonies = <String, ColonisationTracker>{
        for (final entry in (await ConstructionStore.load(db)).entries)
          entry.key: entry.value,
      };
      var resetCarrier = row == null;
      final carriers = resetCarrier
          ? <String, FleetCarrierJournal>{}
          : await FleetCarrierStore.load(db);
      final marketReads = _CarrierMarketReads(
        companions,
        resetCarrier ? await FleetCarrierStore.observations(db) : {},
      );
      // The session has the events since the cursor, all of them.
      final buffered =
          active != null &&
              live?.recordsFrom != null &&
              live!.recordsFrom! <=
                  (cursor != null && active.compareTo(cursor) == 0 ? offset : 0)
          ? live.records
          : null;
      final announced = buffered != null && journals.length == 1
          ? const <CompanionFile, Map<String, dynamic>>{}
          : await _announcedFiles(companions);
      // Not ahead of the session, which may not have gone on to a newer file
      // - or is going to begin in the last one.
      final end = position ?? until;
      final last =
          active ??
          (end == null ? null : JournalLogFileName.of(File(end.path)));
      bool isLast(final JournalLogFileName file) =>
          last != null && file.compareTo(last) == 0;
      final files = journals
          .skipWhile((file) => cursor != null && file.compareTo(cursor) < 0)
          .takeWhile((file) => last == null || !file.isNewerThan(last))
          .where(
            (file) =>
                until == null ||
                !isLast(file) ||
                until.end > (cursor?.compareTo(file) == 0 ? offset : 0),
          )
          .toList();
      final reachesNewest =
          until == null &&
          (active == null || !journals.any((f) => f.isNewerThan(active)));
      var previous = cursor;
      var fid = row?['commander_id'] as String?;
      var scanAddress = row?['scan_system_address'] as int?;
      var telepresence = row?['telepresence'] == 1;
      var resDrop = ResKind.values.asNameMap()[row?['res_drop']];
      var encounterContext = _encounterContext(row?['encounter_context']);
      final met = _metCommanders ??= {
        for (final c in await db.query('met_commander', columns: ['key']))
          c['key']! as String,
      };
      var stationDrop = row?['station_drop'] as String?;

      // Snapshot lengths only. The reader finds the last complete line
      // as it parses and leaves later appends for the live import.
      final ends = <int>[];
      var totalBytes = 0;
      var pendingFiles = 0;
      if (onBytes != null) {
        for (final file in files) {
          final from = cursor?.compareTo(file) == 0 ? offset : 0;
          final int end;
          try {
            final length = _startup
                ? file.file.lengthSync()
                : await file.file.length();
            end = until != null && isLast(file)
                ? math.min(length, until.end)
                : length;
          } on FileSystemException {
            // Fall back to the regular reader so a missing file cannot
            // prevent importing the ones before it.
            ends.clear();
            break;
          }
          ends.add(end);
          if (end > from) {
            totalBytes += end - from;
            pendingFiles++;
          }
        }
      }
      var processed = 0;
      var fileNumber = 0;
      // Only the startup worker batches files. Keep each commander's
      // changes in memory until the same commit as the journal cursor.
      final pendingPlayers = <String>{};
      var pendingVisits = 0;
      var batchFiles = 0;
      var batchBytes = 0;
      for (final (index, file) in files.indexed) {
        final atCursor = cursor?.compareTo(file) == 0;
        final from = atCursor ? offset : 0;
        final end = ends.isEmpty ? null : ends[index];
        final pending = end != null && end > from;
        final isActive = active != null && file.compareTo(active) == 0;
        if (isActive && atCursor) {
          // The session read again what is saved since an earlier run.
          live!.onRead?.call((
            path: position!.path,
            end: math.min(offset, position.end),
          ));
        }
        void report(final int bytes) => onBytes?.call((
          file: file.toString(),
          index: fileNumber,
          files: pendingFiles,
          bytes: processed + bytes,
          totalBytes: totalBytes,
        ));
        if (pending) {
          fileNumber++;
          report(0);
        }
        final sameSession = _continuesSession(previous, file);
        _stationCursor = null;
        if (!sameSession) {
          _stationTypes.clear();
        } else if (index == 0 && restoreTypes) {
          if (typesSaved) {
            _stationTypesSaved = await StationStore.readHints(db);
            _stationTypes
              ..clear()
              ..addAll(_stationTypesSaved!);
          } else {
            await _restoreStationTypes(journals, cursor, offset);
            // At once: the cursor may not move for long.
            await writeFile((txn) async {
              StationStore.writeHints(txn.execute, _stationTypes);
              txn.execute('UPDATE journal_read SET station_hints = 1', []);
              await txn.flush();
            });
            _stationTypesSaved = Map.of(_stationTypes);
          }
        }
        final read = await _readJournal(
          file.file,
          migration: migration,
          stationTypes: _stationTypes,
          carriers: carriers,
          colonies: colonies,
          marketReads: marketReads,
          from: from,
          knownEnd: end,
          until: isLast(file) ? (position ?? until)!.end : null,
          records: isActive ? buffered : null,
          onBytes: pending ? report : null,
          players: players,
          onPlayer: (fid, json, file) => changed.addAll(
            players.apply(fid, json, file ?? _announced(json, announced)),
          ),
          fid: sameSession ? fid : null,
          scanAddress: sameSession ? scanAddress : null,
          resDrop: sameSession ? resDrop : null,
          metCommanders: met,
          encounterContext: sameSession ? encounterContext : null,
          stationDrop: sameSession ? stationDrop : null,
          telepresence: sameSession && telepresence,
        );
        // Keep the cursor before a file that could not be read, so it is retried.
        if (read == null) {
          readAll = false;
          break;
        }
        if (read.commanders.isNotEmpty) named = true;
        if (read.more) more = true;
        // Music, chat and the like are no reason to write: the position goes on
        // with the next event which is kept.
        final keep = all || !isActive || read.any || !atCursor;
        if (keep && (!atCursor || read.end != offset)) {
          batchFiles++;
          batchBytes += read.end - from;
          final commit =
              !_startup ||
              ends.isEmpty ||
              index + 1 == files.length ||
              batchFiles >= 50 ||
              batchBytes + ends[index + 1] > 32 * 1024 * 1024;
          pendingPlayers.addAll(read.commanders.keys);
          final states = <StateChanges>[];
          final (count, cells, scans) = await writeFile((txn) async {
            if (resetCarrier) FleetCarrierStore.resetJournal(txn);
            for (final MapEntry(key: fid, value: reset)
                in read.deleted.entries) {
              if (reset == _Reset.replayed) {
                await CommanderKey.replayReset(txn, fid);
              } else {
                txn.execute('DELETE FROM commander WHERE fid = ?', [fid]);
              }
              lastAddresses.remove(fid);
            }
            // The live writer batches statements. Lookups for Location and
            // scans below must already see the deletion in this transaction.
            if (read.deleted.isNotEmpty) await txn.flush();
            for (final MapEntry(key: fid, value: name)
                in read.commanders.entries) {
              txn.execute(
                'INSERT INTO commander (fid, name, created_at) VALUES (?, ?, ?) '
                'ON CONFLICT(fid) DO UPDATE SET name = COALESCE(excluded.name, commander.name), '
                'created_at = COALESCE(excluded.created_at, commander.created_at)',
                [fid, name, players.createdAt[fid]?.millisecondsSinceEpoch],
              );
            }
            for (final (fid, change) in read.claims) {
              ConstructionStore.setClaim(txn, fid, change);
            }
            final changedCells = await _storeSystems(
              txn,
              read.systems.values.toList(),
            );
            final changedScans = await _storeScans(txn, read.scans);
            await StationStore.write(txn, read.stations, changedScans);
            ResStore.write(txn.execute, read.res);
            CommanderDb.write(txn.execute, read.encounters);
            for (final visit in read.visits) {
              final fid = visit.fid;
              if (visit.isLocation) {
                // Read from the first journal, the last visit kept is no
                // earlier one: as on the very first import, there is none.
                if (cursor != null && !lastAddresses.containsKey(fid)) {
                  final last = await txn.query(
                    'SELECT system_address FROM visit WHERE commander_id = ? '
                    'ORDER BY at DESC LIMIT 1',
                    [fid],
                  );
                  if (last.isNotEmpty) {
                    lastAddresses[fid] = last.single['system_address'] as int;
                  }
                }
                if (lastAddresses[fid] == visit.address) continue;
              }
              lastAddresses[fid] = visit.address;
              txn.update(
                'INSERT INTO visit (commander_id, system_address, at, transport, carrier) '
                'VALUES (?, ?, ?, ?, ?) '
                'ON CONFLICT(commander_id, system_address, at) '
                'DO UPDATE SET transport = excluded.transport, '
                'carrier = excluded.carrier '
                // Else read again, it would count as a new visit.
                'WHERE (visit.transport IS NULL '
                'AND excluded.transport IS NOT NULL) '
                'OR (visit.carrier IS NULL AND excluded.carrier IS NOT NULL)',
                [fid, visit.address, visit.at, visit.transport, visit.carrier],
              );
            }
            for (final fid in read.carriers) {
              FleetCarrierStore.write(txn, fid, carriers[fid]!);
            }
            if (commit) {
              if (!mapEquals(_stationTypes, _stationTypesSaved)) {
                StationStore.writeHints(txn.execute, _stationTypes);
              }
              for (final fid in pendingPlayers) {
                final state = players.commanders[fid];
                if (state == null) continue;
                if (PlayerStateStore.write(txn.execute, fid, state)
                    case final changes?) {
                  states.add(changes);
                }
              }
              txn.execute(
                'INSERT OR REPLACE INTO journal_read '
                '(id, file, offset, commander_id, last_system_address, scan_system_address, telepresence, res_drop, station_drop, importer_version, '
                'full_read_started, full_read_at, station_hints, encounter_context) '
                'VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?)',
                [
                  file.toString(),
                  read.end,
                  read.fid,
                  lastAddresses[read.fid],
                  read.scanAddress,
                  read.telepresence ? 1 : 0,
                  read.resDrop?.name,
                  read.stations.pending,
                  version,
                  fullReadStarted,
                  fullReadAt,
                  jsonEncode(read.encounters.contextToJson()),
                ],
              );
            }
            final results = await txn.flush();
            for (final (fid, change) in read.claims) {
              if (change.claimed) {
                await PlanStore.seedClaim(txn, fid, change.address);
              }
            }
            // Both the live batch and startup writer must see the final
            // station rows before handing over the plans, in this transaction.
            await ConstructionStore.reconcile(
              txn,
              read.stations,
              colonies,
              read.colonies,
              changedScans,
            );
            for (final fid in read.colonies) {
              ConstructionStore.write(txn.execute, fid, colonies[fid]!);
            }
            await txn.flush();
            final count = results.fold<int>(0, (sum, count) => sum + count);
            return (count, changedCells, changedScans);
          }, commit: commit);
          pendingVisits += count;
          if (commit) {
            for (final changes in states) {
              changes.saved();
            }
            players.position = (file.toString(), read.end);
            _stationTypesSaved = Map.of(_stationTypes);
            added += pendingVisits;
            pendingPlayers.clear();
            batchBytes = batchFiles = pendingVisits = 0;
          }
          if (isActive) {
            live!.onRead?.call((path: position!.path, end: read.end));
          }
          resetCarrier = false;
          for (final fid in read.carriers) {
            carriers[fid]!.clearWritten();
          }
          if (read.deleted.isNotEmpty && count == 0) {
            cellChanges.publishVisits();
          }
          cellChanges.publish(cells);
          cellChanges.publishScans(scans);
          if (read.res.isNotEmpty) resKept = true;
          // The game may tell of a RES before the jump into its system.
          _unplacedRes.addAll(read.res.map((s) => s.address));
          for (final system in read.systems.values) {
            if (system.position != null &&
                _unplacedRes.remove(system.address)) {
              resKept = true;
            }
          }
          if (!read.encounters.isEmpty) {
            met.addAll(read.encounters.met.keys);
            commandersKept = true;
          }
        }
        _stationCursor = (file.toString(), keep ? read.end : offset);
        previous = file;
        fid = read.fid;
        scanAddress = read.scanAddress;
        resDrop = read.resDrop;
        encounterContext = read.encounters.contextToJson();
        stationDrop = read.stations.pending;
        telepresence = read.telepresence;
        progress?.call((done: index + 1, files: files.length));
        if (pending) {
          // Progress measures bytes read. The final file ends a transaction.
          report(end - from);
          processed += end - from;
        }
      }
      if (readAll &&
          reachesNewest &&
          fullReadStarted != null &&
          (migration == null || migration.reached(players.position))) {
        final states = <StateChanges>[];
        await writeFile((txn) async {
          txn.execute(
            'UPDATE journal_read SET full_read_at = ?, full_read_started = NULL '
            'WHERE id = 1',
            [DateTime.now().millisecondsSinceEpoch],
          );
          if (migration != null) {
            txn.execute('DROP TABLE legacy_journal_cursor', []);
          }
          states.addAll(await _purgeCarriers(txn, players));
          if (colonies.isNotEmpty &&
              (await txn.query(
                "SELECT 1 FROM sqlite_master WHERE type='table' AND name='legacy_colonisation'",
              )).isNotEmpty) {
            final legacy = (await txn.query(
              'SELECT snapshot FROM legacy_colonisation',
            )).single;
            final choices = ColonisationState.tryFromJson(
              jsonDecode(legacy['snapshot'] as String),
            );
            for (final entry in colonies.entries) {
              final tracker = entry.value;
              for (final removed in choices.removed.entries) {
                if (tracker.state.depots.any(
                  (d) =>
                      d.marketId == removed.key &&
                      !d.updated.isAfter(removed.value),
                )) {
                  tracker.remove(removed.key, now: removed.value);
                }
              }
              for (final site in choices.depots) {
                tracker.setEnabled(site.marketId, site.enabled);
                tracker.move(site.marketId, null);
              }
              ConstructionStore.write(txn.execute, entry.key, tracker);
            }
            txn.execute('DROP TABLE legacy_colonisation', []);
          }
          await txn.flush();
        });
        for (final changes in states) {
          changes.saved();
        }
        if (states.isNotEmpty) changed.add(PlayerPart.fleet);
      }
      // The worker has closed its connection: the next import does it.
      if (named && !_startup && await PlayerStateStore.takeKept(db, players)) {
        changed.addAll(const {PlayerPart.codex, PlayerPart.factions});
      }
      complete = true;
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: the journal cannot be imported: $error');
    } finally {
      // Shown even if it cannot be saved now.
      _tellPlayer(changed);
      // Ahead of what is saved: read again from there.
      if (!complete) _players = null;
      companions.dispose();
      startup?.close();
    }
    if (resKept) resChanges.value++;
    if (commandersKept) commanderChanges.value++;
    if (more) imports.value++;
    return added;
  }

  /// The files next to the journal: they belong to the last event of their
  /// kind, all earlier contents are gone.
  static Future<Map<CompanionFile, Map<String, dynamic>>> _announcedFiles(
    final CompanionFiles companions,
  ) async => {
    for (final file in const [
      CompanionFile.cargo,
      CompanionFile.modulesInfo,
      CompanionFile.backpack,
      CompanionFile.market,
      CompanionFile.outfitting,
      CompanionFile.shipyard,
      CompanionFile.shipLocker,
    ])
      file: ?await companions.read(file),
  };

  /// The one of [files] the event [json] announced.
  static Map<String, dynamic>? _announced(
    final Map<String, dynamic> json,
    final Map<CompanionFile, Map<String, dynamic>> files,
  ) {
    final file =
        files[journalEventDefinition('${json['event']}')?.companionFile];
    return file != null && file['timestamp'] == json['timestamp'] ? file : null;
  }

  /// Serialize user edits with journal imports so a late depot update cannot
  /// overwrite a change in cargo priority or bring back a removed site.
  Future<ColonisationState?> colonisation(
    String fid, {
    bool Function(ColonisationTracker)? edit,
    ColonyClaimChange? claim,
  }) async {
    ColonisationState? result;
    await _queued(() async {
      final db = await _database();
      if (db == null) return 0;
      final saved = (await ConstructionStore.load(db, fid))[fid];
      if (claim != null) {
        await db.transaction((transaction) async {
          final txn = JournalWriter.live(transaction);
          await _addCommander(transaction, fid);
          ConstructionStore.setClaim(txn, fid, claim);
          if (claim.claimed) {
            await PlanStore.seedClaim(txn, fid, claim.address);
          }
          await txn.flush();
        });
      } else if (saved != null && edit?.call(saved) == true) {
        await db.transaction((transaction) async {
          final txn = JournalWriter.live(transaction);
          ConstructionStore.write(txn.execute, fid, saved);
          await txn.flush();
        });
      }
      final state = saved?.state ?? const ColonisationState();
      final systems = await db.rawQuery(
        'SELECT system_address, market_id FROM colony '
        'LEFT JOIN planned_demolition USING (commander_id, system_address) '
        'WHERE commander_id='
        '?',
        [fid],
      );
      result = ColonisationState(
        claim: state.claim,
        depots: state.depots,
        plans: await PlanStore.shoppingPlans(db, fid),
        removed: state.removed,
        ownedSystems: {
          for (final row in systems) row['system_address'].toString(),
        },
        demolitions: {
          for (final row in systems)
            if (row['market_id'] case final int market) market,
        },
      );
      return 0;
    });
    return result;
  }

  Future<bool> editFacility(
    String? fid,
    int market,
    Map<String, Object?> fields,
  ) async {
    int? address;
    await _queued(() async {
      final db = await _database();
      if (db == null) return 0;
      await db.transaction((transaction) async {
        final saved = fid == null
            ? null
            : (await ConstructionStore.load(transaction, fid))[fid];
        final txn = JournalWriter.live(transaction);
        final before = saved?.state;
        address = await ConstructionStore.editStation(
          txn,
          market,
          fields,
          fid,
          saved,
        );
        if (fid != null && saved != null && !identical(before, saved.state)) {
          ConstructionStore.write(txn.execute, fid, saved);
        }
        await txn.flush();
      });
      return 0;
    });
    if (address == null) return false;
    cellChanges.publishScans({address!});
    return true;
  }

  /// Forgets the carriers whose time is over, in the fleets of [players], too.
  static Future<List<StateChanges>> _purgeCarriers(
    final JournalWriter txn,
    final PlayerStates players, {
    final String? fid,
  }) async => [
    for (final (:fid, :market) in await FleetCarrierStore.purgeDecommissioned(
      txn,
      fid: fid,
    ))
      if (players.commanders[fid] case final state?
          when state.forgetCarrier(market))
        ?PlayerStateStore.write(txn.execute, fid, state),
  ];

  Future<FleetCarrierSnapshot?> fleetCarrier(final String fid) async {
    FleetCarrierSnapshot? state;
    await _queued(() async {
      final db = await _database();
      if (db != null) {
        state = await FleetCarrierStore.read(db, fid);
        final expiry = state?.carrier.decommission;
        if (expiry != null && !expiry.isAfter(DateTime.now())) {
          final players = await _loadPlayers(db);
          final states = await db.transaction((transaction) async {
            final txn = JournalWriter.live(transaction);
            final states = await _purgeCarriers(txn, players, fid: fid);
            await txn.flush();
            return states;
          });
          for (final changes in states) {
            changes.saved();
          }
          if (states.isNotEmpty) _tellPlayer({PlayerPart.fleet});
          state = null;
        }
      }
      return 0;
    });
    return state;
  }

  Future<bool> correctCarrierCargo(
    String fid,
    int market,
    String symbol,
    int expected,
    int quantity,
  ) async {
    var saved = false;
    await _queued(() async {
      final db = await _database();
      if (db != null) {
        saved = await db.transaction(
          (txn) => FleetCarrierStore.correctCargo(
            txn,
            fid,
            market,
            symbol,
            expected,
            quantity,
          ),
        );
      }
      return 0;
    });
    return saved;
  }

  Future<Map<String, Object?>?> carrierHistory(
    String fid,
    int market,
    Map<String, Object?> filter,
  ) async {
    Map<String, Object?>? page;
    await _queued(() async {
      final db = await _database();
      if (db != null) {
        page = await FleetCarrierStore.readHistory(db, fid, market, filter);
      }
      return 0;
    });
    return page;
  }

  /// See [SessionHistoryStore.read].
  Future<Object?> sessionHistory(
    String fid,
    Map<String, Object?> params,
  ) async {
    Object? answer;
    await _queued(() async {
      final db = await _database();
      if (db != null) answer = await SessionHistoryStore.read(db, fid, params);
      return 0;
    });
    return answer;
  }

  Future<(int, int?, int?, int?)?> fleetCarrierRevision(
    final String fid,
  ) async {
    final db = await _database();
    return db == null ? null : FleetCarrierStore.revision(db, fid);
  }

  /// The online refresh shares the journal writer queue, so no projection is
  /// based on a snapshot which changed mid-import.
  Future<bool> storeFrontierCarrier(
    final String fid,
    final (int, int?, int?, int?) expected,
    final CapiCarrier carrier,
    final Map<String, Object?> details,
    final DateTime at,
  ) async {
    var changed = false;
    await _queued(() async {
      final db = await _database();
      if (db != null) {
        changed = await db.transaction(
          (txn) => FleetCarrierStore.replaceFrontier(
            txn,
            fid,
            expected,
            carrier,
            details,
            at,
          ),
        );
      }
      return 0;
    });
    return changed;
  }

  /// The checkpoint of the session, see `SessionCheckpoints`.
  Map<String, String> readCheckpoint() {
    final file = _file();
    return file.existsSync()
        ? EdnaDatabaseNative.read(file.path, CheckpointStore.read)
        : {};
  }

  Future<void> writeCheckpoint(
    final Map<String, String> states, {
    required final bool anew,
  }) async {
    final db = await _database();
    if (db == null) return;
    await db.transaction(
      (txn) => CheckpointStore.write(txn, states, anew: anew),
    );
  }

  /// Keeps [status] as the latest of the commander [fid].
  Future<void> saveStatus(final String fid, final Status status) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    await db.transaction((txn) async {
      await _addCommander(txn, fid);
      final batch = txn.batch();
      StatusStore.write(batch.execute, fid, status);
      await batch.commit(noResult: true);
    });
  }

  /// The latest status kept of the commander [fid].
  Future<Status?> lastStatus(final String fid) async {
    final db = await _database();
    return db == null ? null : StatusStore.read(db, fid);
  }

  /// The commanders the player met; `null` if the database cannot be opened.
  Future<CommanderDb?> commanders() => CommanderDb.open(_database);

  static Future<void> _addCommander(Transaction txn, String fid) => txn.execute(
    'INSERT INTO commander (fid) VALUES (?) ON CONFLICT DO NOTHING',
    [fid],
  );

  /// Keeps [addresses], the systems the game's `VisitedStarsCache.dat` of
  /// [fid] lists, in place of those of the import before. Kept by address:
  /// [all] shows a system once a catalogue or the journal tells where it is.
  Future<FrontierVisitImport?> storeFrontierVisits(
    final String fid,
    final Iterable<int> addresses,
    final DateTime at,
  ) async {
    FrontierVisitImport? stored;
    await _queued(() async {
      final db = await _database();
      if (db == null) return 0;
      final valid = {
        for (final a in addresses)
          if (a >= 0) a,
      };
      stored = await db.transaction((txn) async {
        await _addCommander(txn, fid);
        await txn.delete(
          'frontier_visit',
          where: 'commander_id = ?',
          whereArgs: [fid],
        );
        final batch = txn.batch();
        for (final address in valid) {
          batch.rawInsert(
            'INSERT INTO frontier_visit (commander_id, system_address) '
            'VALUES (?, ?)',
            [fid, address],
          );
        }
        await batch.commit(noResult: true);
        final fresh =
            (await txn.rawQuery(
                  'SELECT COUNT(*) AS n FROM frontier_visit WHERE commander_id = ? '
                  'AND system_address NOT IN '
                  '(SELECT system_address FROM visit WHERE commander_id = ?)',
                  [fid, fid],
                )).single['n']
                as int;
        final result = (
          fid: fid,
          at: at,
          systems: valid.length,
          newSystems: fresh,
        );
        await txn.execute(
          'INSERT OR REPLACE INTO frontier_visit_import '
          '(commander_id, at, systems, new_systems) VALUES (?, ?, ?, ?)',
          [fid, at.millisecondsSinceEpoch, valid.length, fresh],
        );
        return result;
      });
      return stored?.newSystems ?? 0;
    });
    return stored;
  }

  /// The newest import of Frontier's list of visited systems, see
  /// [storeFrontierVisits].
  Future<FrontierVisitImport?> lastFrontierVisits() async {
    final db = await _database();
    if (db == null) return null;
    final row = (await db.rawQuery(
      'SELECT commander_id AS fid, at, systems, new_systems '
      'FROM frontier_visit_import ORDER BY at DESC LIMIT 1',
    )).firstOrNull;
    if (row == null) return null;
    return (
      fid: row['fid'] as String,
      at: DateTime.fromMillisecondsSinceEpoch(row['at'] as int),
      systems: row['systems'] as int,
      newSystems: row['new_systems'] as int,
    );
  }

  /// The request for that list which is under way.
  Future<FrontierVisitRequest?> frontierRequest() async {
    final db = await _database();
    final row = (await db?.query('frontier_visit_request'))?.firstOrNull;
    if (row == null) return null;
    return (
      requested: DateTime.fromMillisecondsSinceEpoch(
        row['requested_at']! as int,
      ),
      checked: switch (row['checked_at']) {
        final int at => DateTime.fromMillisecondsSinceEpoch(at),
        _ => null,
      },
    );
  }

  /// Keeps [request], so that it goes on after a restart; `null` forgets it.
  Future<void> keepFrontierRequest(final FrontierVisitRequest? request) async {
    if (await _database() case final db?) {
      await _writeFrontierRequest(db, request);
    }
  }

  static Future<void> _writeFrontierRequest(
    final Database db,
    final FrontierVisitRequest? request,
  ) => request == null
      ? db.execute('DELETE FROM frontier_visit_request')
      : db.execute(
          'INSERT OR REPLACE INTO frontier_visit_request VALUES (1, ?, ?)',
          [
            request.requested.millisecondsSinceEpoch,
            request.checked?.millisecondsSinceEpoch,
          ],
        );

  static Future<Set<int>> _storeScans(
    final JournalWriter txn,
    final List<_Scan> scans,
  ) async {
    final changed = <int>{};
    // Limit each message to the SQLite worker even for very long sessions.
    // All batches still belong to the same file transaction.
    for (var start = 0; start < scans.length; start += 128) {
      final events = scans.getRange(start, math.min(start + 128, scans.length));
      // Body rows must exist before their commander and signal rows.
      final bodies = BodyStore(txn.execute);
      for (final scan in events) {
        if (bodies.add(scan.address, scan.event)) changed.add(scan.address);
      }
      bodies.flush();
      final progress = ScanProgressStore(txn.execute);
      for (final scan in events) {
        final before = txn.length;
        progress.add(scan.address, scan.fid, scan.event);
        if (txn.length > before) changed.add(scan.address);
      }
      progress.flush();
      await txn.flush();
    }
    return changed;
  }

  /// What the journals say about the ships of exactly one commander.
  Future<FleetManifest?> fleetManifest(final String fid) async {
    final db = await _database();
    if (db == null) return null;
    return (await _loadPlayers(db)).commanders[fid]?.fleet;
  }

  /// Last confirmed positions for exactly one commander: of [ships], or of
  /// those the journals tell. StoredShips often gives only a name for remote
  /// ships. Never guess which of two identically named systems the game meant.
  Future<List<FleetLocation>> fleetLocations(
    final String fid, {
    final List<OwnedShip>? ships,
  }) async {
    final db = await _database();
    if (db == null) return const [];
    final fleet =
        await fleetManifest(fid) ?? (ships == null ? null : FleetManifest());
    if (fleet == null) return const [];
    final locations = fleet.locations(ships: ships);
    final names = {
      for (final item in locations)
        if (item.address == null) item.system,
    };
    if (names.isEmpty) return locations;
    final procedural = names
        .map(ProceduralPrefix.parse)
        .whereType<ProceduralPrefix>()
        .toList();
    final candidates = <int>{};
    if (procedural.isNotEmpty) {
      final sectors = await db.rawQuery(
        'SELECT id, name FROM sector WHERE name IN (SELECT value FROM json_each(?))',
        [jsonEncode(procedural.map((p) => p.sector).toSet().toList())],
      );
      final byName = {
        for (final row in sectors)
          (row['name'] as String).toLowerCase(): row['id'] as int,
      };
      for (final parsed in procedural) {
        final id = byName[parsed.sector];
        if (id == null) continue;
        if (parsed.address(id) case final int address) {
          candidates.add(address);
        }
      }
    }
    final systems = await db.rawQuery(
      'SELECT name, address FROM system WHERE name IN (SELECT value FROM json_each(?)) '
      'UNION ALL SELECT name, address FROM system WHERE name IS NULL '
      'AND address IN (SELECT value FROM json_each(?))',
      [jsonEncode(names.toList()), jsonEncode(candidates.toList())],
    );
    final unique = <String, String?>{};
    for (final row in systems) {
      final address = row['address'] as int;
      final key = systemName(address, row['name'] as String?).toLowerCase();
      unique[key] = unique.containsKey(key) ? null : address.toString();
    }
    return fleet.locations(
      ships: ships,
      addresses: {for (final name in names) name: ?unique[name.toLowerCase()]},
    );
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
          JournalWriter.live(txn),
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
      'WHERE system.name COLLATE BINARY IS NOT excluded.name '
      'OR (excluded.x IS NOT NULL AND system.x IS NOT excluded.x) '
      'OR (excluded.y IS NOT NULL AND system.y IS NOT excluded.y) '
      'OR (excluded.z IS NOT NULL AND system.z IS NOT excluded.z) '
      'OR (excluded.cell IS NOT NULL AND system.cell IS NOT excluded.cell) '
      'OR (excluded.star_class IS NOT NULL AND system.star_class IS NOT excluded.star_class)';

  static Future<Set<int>> _storeSystems(
    final JournalWriter txn,
    final List<_SystemObservation> systems, {
    final bool external = false,
  }) async {
    if (systems.isEmpty) return {};
    final oldCells = <int, int>{};
    // No map is listening during startup. Keep per-file lists of addresses
    // out of the prepared statement cache as well.
    if (!external && txn is! StartupJournalWriter) {
      // Include the old cell for a position correction and for metadata-only
      // updates to a star whose coordinates are already known.
      for (var start = 0; start < systems.length; start += 512) {
        final ids = systems
            .getRange(start, math.min(start + 512, systems.length))
            .map((system) => system.address);
        for (final row in await txn.query(
          'SELECT address, cell FROM system WHERE address IN (${ids.join(',')}) AND cell IS NOT NULL',
        )) {
          oldCells[row['address'] as int] = row['cell'] as int;
        }
      }
    }
    final sql = external ? _insertExternalSystemSql : _upsertSystemSql;
    final sectors = <int>{};
    for (final system in systems) {
      txn.update(sql, _systemValues(system, sectors));
    }
    if (sectors.isNotEmpty) {
      txn.execute(_insertSectorsSql, [_encodeSectors(sectors)]);
    }
    final counts = await txn.flush();
    final changed = <int>{};
    for (final (index, system) in systems.indexed) {
      if (counts[index] == 0) continue;
      if (oldCells[system.address] case final old?) changed.add(old);
      if (system.cell case final cell?) changed.add(cell);
    }
    return changed;
  }

  /// Prepare the rows in the import isolate before sending them to the writer.
  static CatalogueBatch encodeCatalogueBatch(
    final Iterable<GalaxySystem> systems, {
    required final Set<int> seenSectors,
  }) {
    final sectors = <int>{};
    final rows = <List<Object?>>[];
    final cells = <int>[];
    for (final system in systems) {
      final observation = _positionedSystem(system);
      if (observation == null) continue;
      rows.add(_systemValues(observation, sectors));
      cells.add(observation.cell!);
    }
    return (
      systems: sqlite3.version.versionNumber >= 3045000
          ? jsonb.encode(rows)
          : jsonEncode(rows),
      // The full dump can cover the same sectors in thousands of batches.
      sectors: _encodeSectors(sectors.where(seenSectors.add)),
      cells: Uint32List.fromList(cells),
    );
  }

  /// Serialize Spansh with journal writes. Nothing holds a transaction open
  /// while waiting for the network, decoding or checkpointing.
  Future<void> importCatalogue(
    Future<void> Function(CatalogueWrite write) produce,
    DateTime dumpOf, {
    required bool Function() cancelled,
    required DateTime checkedAt,
  }) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    if (cancelled()) return;
    final previous =
        (await db.rawQuery('PRAGMA wal_autocheckpoint')).single.values.single
            as int;
    Future<void>? checkpoint;
    var inserted = 0;
    var valid = false;
    try {
      // Keep a fallback threshold while checkpointing in the background.
      await db.rawQuery('PRAGMA wal_autocheckpoint = 262144');
      await produce((batches) async {
        if (batches.every((batch) => batch.cells.isEmpty)) {
          return List.filled(batches.length, 0);
        }
        valid = true;
        final added = await _writeCatalogueBatches(db, batches);
        for (final count in added) {
          inserted += count;
        }
        // Nearby batches revisit many of the same index pages. Let SQLite
        // copy just the latest version of each page to the main database.
        if (inserted >= 600000) {
          await checkpoint;
          checkpoint = _checkpoint(db.path)..ignore();
          inserted = 0;
        }
        // Give the journal and cancellation listeners a turn before the
        // next batch, even when all parser results are already available.
        await Future<void>.delayed(Duration.zero);
        return added;
      });
      if (!valid && !cancelled()) {
        throw const FormatException('Spansh dump has no usable systems');
      }
    } finally {
      try {
        await checkpoint;
        if (inserted > 0) await _checkpoint(db.path);
      } finally {
        await db.rawQuery('PRAGMA wal_autocheckpoint = $previous');
      }
    }
    if (!cancelled()) {
      await _finishCatalogueImport(db, dumpOf, checkedAt, cancelled);
    }
  }

  // SQLite 3.51+ can keep each nested row in binary form while extracting
  // its columns, avoiding a round trip through text for every system.
  static final _catalogueRows = sqlite3.version.versionNumber >= 3051000
      ? 'jsonb_each'
      : 'json_each';
  static final _insertCatalogueSql =
      'INSERT INTO system (address, name, x, y, z, cell, star_class) '
      'SELECT value ->> 0, value ->> 1, value ->> 2, value ->> 3, '
      'value ->> 4, value ->> 5, value ->> 6 FROM $_catalogueRows(?) WHERE true '
      'ON CONFLICT(address) DO NOTHING';

  Future<List<int>> _writeCatalogueBatches(
    Database db,
    List<CatalogueBatch> batches,
  ) async {
    // Consecutive systems often change the same cell index pages. Commit
    // those pages just once, preserving insertion order and per-block counts.
    final returnCells = cellChanges.hasCellListeners;
    final transaction = db.batch();
    for (final batch in batches) {
      if (batch.sectors != '[]') {
        transaction.execute(_insertSectorsSql, [batch.sectors]);
      }
      if (returnCells) {
        transaction.rawQuery('$_insertCatalogueSql RETURNING cell', [
          batch.systems,
        ]);
      } else {
        transaction.rawUpdate(_insertCatalogueSql, [batch.systems]);
      }
    }
    final results = await transaction.commit();
    if (!returnCells) {
      // SQLite returns an affected-row count per INSERT. If a map opened
      // during this transaction, invalidate the candidate cells it may have
      // read before the commit. With no listener the iterable stays lazy.
      final added = results.whereType<int>().toList();
      cellChanges.publish(
        batches.indexed
            .where((entry) => added[entry.$1] > 0)
            .expand((entry) => entry.$2.cells),
      );
      return added;
    }
    final rows = results.whereType<List<Map<String, Object?>>>().toList();
    cellChanges.publish(
      rows.expand((block) => block.map((row) => row['cell'] as int)),
    );
    return [for (final block in rows) block.length];
  }

  // A passive checkpoint copies committed pages without waiting for readers.
  // Never run an INSERT through a second connection.
  static Future<void> _checkpoint(String path) => Isolate.run(() {
    final connection = EdnaDatabaseNative.openWriter(path);
    try {
      connection.execute('PRAGMA main.wal_checkpoint(PASSIVE)');
    } finally {
      connection.close();
    }
  });

  /// Advance the dump date only after the importer commits its final batch.
  Future<void> _finishCatalogueImport(
    Database db,
    DateTime dumpOf,
    DateTime checkedAt,
    bool Function() cancelled,
  ) async {
    final path = db.path;
    // Count millions of systems without occupying the write connection.
    final count = await Isolate.run(
      () => EdnaDatabaseNative.read(
        path,
        (db) =>
            db
                    .select(
                      'SELECT COUNT(*) AS systems FROM system WHERE cell IS NOT NULL',
                    )
                    .single['systems']
                as int,
      ),
    );
    if (cancelled()) return;
    await db.transaction((txn) async {
      await txn.execute(
        'INSERT OR REPLACE INTO spansh_catalogue (id, systems, dump_of, checked_at) VALUES (1, ?, ?, ?)',
        [
          count,
          dumpOf.toUtc().toIso8601String(),
          checkedAt.toUtc().toIso8601String(),
        ],
      );
      await txn.delete('spansh_resume');
    });
  }

  /// Always saved after the corresponding systems commit. A crash can
  /// replay a few batches, but cannot leave a gap in the catalogue.
  Future<void> saveCatalogueResume(CatalogueResume? resume) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    if (resume == null) {
      await db.delete('spansh_resume');
      return;
    }
    final point = resume.point;
    await db.execute(
      'INSERT OR REPLACE INTO spansh_resume '
      '(id, path, modified, etag, total, processed, added, offset, bits, value, crc, length, dictionary) '
      'VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        resume.path,
        resume.modified.toUtc().toIso8601String(),
        resume.etag,
        resume.total,
        resume.processed,
        resume.added,
        point.offset,
        point.bits,
        point.value,
        point.crc,
        point.length,
        point.window,
      ],
    );
  }

  /// A conditional request also counts toward the daily check after restart.
  Future<void> markCatalogueChecked(DateTime now) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    await db.execute(
      'UPDATE spansh_catalogue SET checked_at = ? WHERE id = 1',
      [now.toUtc().toIso8601String()],
    );
  }

  Future<Map<String, String>> carrierNames(List<String> callsigns) async {
    final db = await _database();
    if (db == null || callsigns.isEmpty) return const {};
    final rows = await db.rawQuery(
      'SELECT callsign, name FROM carrier_name WHERE callsign IN (SELECT value FROM json_each(?))',
      [jsonEncode(callsigns)],
    );
    return {
      for (final row in rows) row['callsign'] as String: row['name'] as String,
    };
  }

  /// The Resource Extraction Sites the journal told of, see [ResStore];
  /// none while the store cannot be opened.
  Future<List<ResSighting>> resSightings() async {
    final db = await _database();
    if (db == null) return const [];
    return ResStore.read(db, systemName);
  }

  /// When the import last got through every journal from the first one;
  /// `null` if it has not yet, or the store cannot be opened.
  Future<DateTime?> lastFullRead() async {
    final db = await _database();
    if (db == null) return null;
    final rows = await db.rawQuery(
      'SELECT full_read_at FROM journal_read WHERE id = 1',
    );
    return switch (rows.firstOrNull?['full_read_at']) {
      final int at => DateTime.fromMillisecondsSinceEpoch(at),
      _ => null,
    };
  }

  /// A carrier's jump request gives the system address without a position.
  Future<GalaxySystem?> position(int address) async {
    final db = await _database();
    if (db == null) return null;
    final rows = await db.rawQuery(
      'SELECT address, name, x, y, z, star_class AS starClass '
      'FROM system WHERE address = ? AND cell IS NOT NULL',
      [address],
    );
    final row = rows.firstOrNull;
    if (row == null) return null;
    return GalaxySystem.tryFromJson({
      ...row,
      'name': systemName(address, row['name'] as String?),
    });
  }

  /// Last recorded arrival in [address] by [fid], in UTC. An unavailable
  /// database throws so that only a missing visit yields null.
  Future<DateTime?> lastVisit(final int address, final String fid) async =>
      (await visitHistory(address, fid)).lastVisit;

  /// The latest journal arrival and whether Frontier lists [address] as
  /// visited by [fid]. Frontier's list has no usable arrival timestamps.
  Future<({DateTime? lastVisit, bool frontierVisit})> visitHistory(
    final int address,
    final String fid,
  ) async {
    final db = await _database();
    if (db == null) throw StateError('Galaxy database could not be opened');
    final rows = await db.rawQuery(
      'SELECT (SELECT at FROM visit WHERE commander_id = ?1 '
      'AND system_address = ?2 ORDER BY at DESC LIMIT 1) AS at, '
      'EXISTS (SELECT 1 FROM frontier_visit WHERE commander_id = ?1 '
      'AND system_address = ?2) AS frontier_visit',
      [fid, address],
    );
    final row = rows.firstOrNull;
    final at = row?['at'] as int?;
    return (
      lastVisit: at == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true),
      frontierVisit: row?['frontier_visit'] == 1,
    );
  }

  /// Systems visited by [commander] (their FID), newest visit first, then
  /// those only Frontier's list knows (see [storeFrontierVisits]), without
  /// visits and last visit. A null FID includes visits from every commander.
  Future<List<GalaxySystem>> all({final String? commander}) async {
    final db = await _database();
    if (db == null) return const [];
    final only = commander == null ? '' : 'WHERE commander_id = ?';
    try {
      final rows = await db.rawQuery(
        'SELECT s.address, s.name, s.x, s.y, s.z, s.star_class, v.visits, v.last_visit, v.transport, '
        'coalesce(c.name, v.carrier) AS carrier '
        // SQLite takes the other columns from the row of the maximum.
        'FROM (SELECT system_address, COUNT(*) AS visits, MAX(at) AS last_visit, transport, carrier '
        'FROM visit $only '
        'GROUP BY system_address '
        // What only Frontier's list of visited systems knows, without when.
        'UNION ALL SELECT DISTINCT system_address, NULL, NULL, NULL, NULL '
        'FROM frontier_visit WHERE ${commander == null ? '' : 'commander_id = ? AND '}'
        'system_address NOT IN (SELECT system_address FROM visit $only)) v '
        'JOIN system s ON s.address = v.system_address '
        'LEFT JOIN carrier_name c ON c.callsign = v.carrier '
        'WHERE s.cell IS NOT NULL '
        'ORDER BY v.last_visit IS NULL, v.last_visit DESC',
        [?commander, ?commander, ?commander],
      );
      return [
        for (final row in rows)
          GalaxySystem(
            address: row['address'] as int,
            name: systemName(row['address'] as int, row['name'] as String?),
            x: (row['x'] as num).toDouble(),
            y: (row['y'] as num).toDouble(),
            z: (row['z'] as num).toDouble(),
            starClass: row['star_class'] as String?,
            visits: row['visits'] as int?,
            lastVisit: switch (row['last_visit']) {
              final int at => DateTime.fromMillisecondsSinceEpoch(
                at * 1000,
                isUtc: true,
              ),
              _ => null,
            },
            transport: row['transport'] as String?,
            carrier: row['carrier'] as String?,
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

  static void _verifySchema(final int found) {
    if (found > schemaVersion) {
      throw GalaxySchemaTooNew(found, schemaVersion);
    }
  }

  Future<Database?> _open() async {
    try {
      var rebuilt = false;
      return _db = await EdnaDatabase.open(
        _file(),
        inWorker: _startup,
        OpenDatabaseOptions(
          version: schemaVersion,
          onConfigure: (db) async {
            final version = await db.getVersion();
            _verifySchema(version);
            await db.execute('PRAGMA busy_timeout = 10000');
            await db.rawQuery('PRAGMA journal_mode = WAL');
            // Bulk imports touch scattered pages in the cell index.
            await db.execute('PRAGMA cache_size = -262144');
            // Tables others refer to are replaced, see [CommanderKey.migrate].
            await db.execute(
              'PRAGMA foreign_keys = ${version < 34 ? 'OFF' : 'ON'}',
            );
          },
          onCreate: (db, _) async {
            await _create(db);
            await KeptStateStore.takeFiles(db, _file().parent);
            await CommanderDb.takeFile(db, _file().parent);
          },
          // sqflite otherwise writes the lower version, even without a migration.
          onDowngrade: (_, from, _) async => _verifySchema(from),
          onUpgrade: (db, from, _) async {
            if (from < 5) {
              await _rebuild(db);
              await KeptStateStore.takeFiles(db, _file().parent);
              await CommanderDb.takeFile(db, _file().parent);
              rebuilt = true;
              return;
            }
            if (from >= 20 && from < 34) await _CareerMigration.begin(db);
            await CommanderKey.migrate(db);
            // Intermediate schema 33 builds timestamped individual claims.
            if (await StateTableStore.has(db, 'colony', 'claimed_at')) {
              await db.execute('ALTER TABLE colony DROP COLUMN claimed_at');
            }
            if (from < 6) await _createSpanshTables(db);
            if (from < 7) {
              await db.execute(
                'ALTER TABLE journal_read ADD COLUMN telepresence INTEGER NOT NULL DEFAULT 0',
              );
            }
            if (from < 8) {
              await ResStore.create(db);
              await db.execute(
                'ALTER TABLE journal_read ADD COLUMN res_drop TEXT',
              );
              await db.execute(
                'ALTER TABLE journal_read '
                'ADD COLUMN importer_version INTEGER NOT NULL DEFAULT 0',
              );
              await db.execute(
                'ALTER TABLE journal_read ADD COLUMN full_read_started INTEGER',
              );
              await db.execute(
                'ALTER TABLE journal_read ADD COLUMN full_read_at INTEGER',
              );
            }
            if (from < 9) await FleetCarrierStore.create(db);
            if (from < 10) await _createFrontierVisitTables(db);
            if (from < 11) {
              await db.execute(
                'ALTER TABLE journal_read ADD COLUMN station_drop TEXT',
              );
            }
            if (from < 12) {
              if (from == 11) await db.execute('DROP TABLE station');
              await StationStore.create(db);
            }
            if (from < 13) await StationStore.createEdits(db);
            if (from < 14) {
              await db.execute(
                'ALTER TABLE commander_system DROP COLUMN non_body_count',
              );
            }
            if (from < 15) {
              await BodyStore.migrateSystemDetails(db);
              await ConstructionStore.create(db);
              // Keep legacy choices until the replay identifies each site's
              // commander, including when the import is interrupted.
              final legacy = await KeptStateStore.readFile(
                _file().parent,
                'colonisation.json',
              );
              if (legacy is Map) {
                await db.execute(
                  'CREATE TABLE legacy_colonisation (snapshot TEXT NOT NULL)',
                );
                await db.insert('legacy_colonisation', {
                  'snapshot': jsonEncode(legacy),
                });
              }
              await db.delete('journal_read');
            }
            if (from < 20) await PlanStore.create(db);
            if (from < 19) await StationStore.createCarrierNames(db);
            // Replay once to learn the start of each career. The cursor is
            // still available if the journals are no longer on this machine.
            if (from >= 23) {
              await db.execute('UPDATE journal_read SET importer_version = 7');
            }
            if (from < 33) {
              // Had only the ship flown, and not all engineering changed.
              for (final table
                  in ShipTracker.tables.single.withKeys().toList().reversed) {
                await db.execute('DROP TABLE IF EXISTS ${table.$1.name}');
              }
              await PlayerStateStore.create(db);
              await SessionHistoryStore.create(db);
              await CodexFindStore.create(db);
              await SessionHistoryStore.upgrade(db);
              for (final (table, column) in const [
                ('commander_payment', 'system TEXT'),
                ('commander_payment', 'station TEXT'),
                ('visit', 'transport TEXT'),
                ('visit', 'carrier TEXT'),
              ]) {
                await StateTableStore.addColumn(db, table, column);
              }
              await PlayerStateStore.takeFleets(db);
              await BodyStore.takeJson(db);
              await StationStore.takeJson(db);
              await FleetCarrierStore.takeJson(db);
            }
            if (from < 27) {
              await FleetCarrierStore.takeSnapshots(db);
              await ConstructionStore.takeSnapshots(db, identify: from < 20);
            }
            if (from < 22) {
              await KeptStateStore.takeFiles(db, _file().parent);
            }
            if (from < 29) {
              await CommanderDb.create(db);
              await CommanderDb.takeFile(db, _file().parent);
            }
            if (from < 31) {
              await StateTableStore.create(db, StatusStore.table);
              await StatusStore.takeGameState(db);
              await _createFrontierRequest(db);
              await _takeFrontierRequest(db);
              await KeptStateStore.dropIfEmpty(db);
            }
            // 35 and 36 were never released.
            if (from < 37) {
              await CheckpointStore.create(db);
              await StationStore.createHints(db);
              for (final column in [
                'station_hints INTEGER NOT NULL DEFAULT 0',
                'encounter_context TEXT',
              ]) {
                await StateTableStore.addColumn(db, 'journal_read', column);
              }
              if (await StateTableStore.has(
                db,
                'journal_read',
                'station_types',
              )) {
                await db.execute(
                  'ALTER TABLE journal_read DROP COLUMN station_types',
                );
              }
            }
          },
          onOpen: (db) async {
            await db.execute('PRAGMA foreign_keys = ON');
            if (rebuilt) {
              // DROP leaves the old catalogue's pages on the free list.
              // VACUUM must run after the schema transaction commits.
              try {
                await db.execute('VACUUM');
                await db.rawQuery('PRAGMA wal_checkpoint(PASSIVE)');
              } on Object catch (error) {
                debugPrint('E.D.N.A. galaxy: cannot reclaim space: $error');
              }
            }
            await db.execute(
              'CREATE INDEX IF NOT EXISTS visit_commander_time '
              'ON visit (commander_id, at DESC, system_address DESC)',
            );
          },
        ),
      );
    } on GalaxySchemaTooNew {
      rethrow;
    } on Object catch (error) {
      debugPrint('E.D.N.A. galaxy: the store cannot be opened: $error');
      return null;
    }
  }

  /// Replay local journals from the start and leave the Spansh download to
  /// the player. Drop children first, including any unfinished v3 backfill.
  static Future<void> _rebuild(final Database db) async {
    for (final table in [
      'journal_read',
      'visit',
      'frontier_visit',
      'frontier_visit_import',
      'visited_system',
      'sector',
      'edsm_catalogue',
      'spansh_catalogue',
      'spansh_resume',
      ...CommanderDb.tables,
      for (final (table, _) in PlayerStateStore.tables.reversed) table.name,
      'player_state',
      ...SessionHistoryStore.tables,
      CodexFindStore.table,
      'galaxy_fleet',
      'colony_blueprint',
      'planned_demolition',
      'planned_facility',
      'colony_slots',
      for (final (table, _) in ConstructionStore.table.withKeys()) table.name,
      'colony',
      'station_details',
      'galaxy_colonisation',
      'fleet_carrier_order_item',
      'fleet_carrier_order',
      'fleet_carrier_observation_item',
      'fleet_carrier_observation',
      'fleet_carrier_move',
      'fleet_carrier_history',
      'fleet_carrier_frontier',
      for (final (table, _) in FleetCarrierStore.table.withKeys()) table.name,
      'carrier_name',
      'res',
      'station_edit',
      'station_hint',
      'station_economy',
      'station_service',
      'station',
      'commander_organism',
      'body_organism',
      'body_signal',
      'commander_body',
      'commander_system',
      'system_details',
      'body_ring',
      'body_material',
      'body_gas',
      'body',
      'commander',
    ]) {
      await db.execute('DROP TABLE IF EXISTS $table');
    }
    // Avoid writing a second copy of the multi-GB catalogue to the WAL
    // on builds that zero every freed page. Restore the connection setting.
    final mode = (await db.rawQuery(
      'PRAGMA secure_delete',
    )).single.values.single;
    await db.rawQuery('PRAGMA secure_delete = OFF');
    try {
      await db.execute('DROP TABLE IF EXISTS system');
    } finally {
      await db.rawQuery('PRAGMA secure_delete = ${mode == 2 ? 'FAST' : mode}');
    }
    await _create(db);
  }

  static Future<void> _create(final Database db) async {
    await db.execute(
      'CREATE TABLE system (address INTEGER PRIMARY KEY, name TEXT COLLATE NOCASE, '
      'x REAL, y REAL, z REAL, cell INTEGER, star_class TEXT)',
    );
    await db.execute(
      'CREATE INDEX system_name ON system (name) WHERE name IS NOT NULL',
    );
    await db.execute(
      'CREATE TABLE sector (id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE)',
    );
    await db.execute('CREATE INDEX sector_name ON sector (name)');
    await db.execute(
      'CREATE INDEX system_cell ON system (cell) WHERE cell IS NOT NULL',
    );
    await CommanderKey.create(db);
    await db.execute(
      'CREATE TABLE visit (commander_id TEXT NOT NULL REFERENCES commander(fid) ON DELETE CASCADE, '
      'system_address INTEGER NOT NULL REFERENCES system(address), at INTEGER NOT NULL, transport TEXT, carrier TEXT, '
      'PRIMARY KEY (commander_id, system_address, at)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE TABLE journal_read (id INTEGER PRIMARY KEY, file TEXT NOT NULL, '
      'offset INTEGER NOT NULL, commander_id TEXT REFERENCES commander(fid) ON DELETE SET NULL, '
      'last_system_address INTEGER, scan_system_address INTEGER, '
      'telepresence INTEGER NOT NULL DEFAULT 0, res_drop TEXT, '
      'importer_version INTEGER NOT NULL DEFAULT 0, '
      'full_read_started INTEGER, full_read_at INTEGER, station_drop TEXT, '
      'station_hints INTEGER NOT NULL DEFAULT 0, encounter_context TEXT)',
    );
    await BodyStore.create(db);
    await StationStore.create(db);
    await StationStore.createEdits(db);
    await StationStore.createCarrierNames(db);
    await StationStore.createHints(db);
    await ConstructionStore.create(db);
    await PlanStore.create(db);
    await StateTableStore.create(db, StatusStore.table);
    await CheckpointStore.create(db);
    await PlayerStateStore.create(db);
    await SessionHistoryStore.create(db);
    await CodexFindStore.create(db);
    await CommanderDb.create(db);
    await ScanProgressStore.create(db);
    await ResStore.create(db);
    await FleetCarrierStore.create(db);
    await _createSpanshTables(db);
    await _createFrontierVisitTables(db);
    await _createFrontierRequest(db);
  }

  /// The systems the game's `VisitedStarsCache.dat` lists, as the Frontier
  /// Companion API hands it out, and when it was imported: apart from the
  /// arrivals of the journal, as it says only that a system was visited.
  static Future<void> _createFrontierVisitTables(final Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS frontier_visit (commander_id TEXT NOT NULL '
      // Most systems are not in `system` until a catalogue or the journal
      // tells where they are: no placeholder row keeps that from it.
      'REFERENCES commander(fid) ON DELETE CASCADE, system_address INTEGER NOT NULL, PRIMARY KEY (commander_id, system_address)) '
      'WITHOUT ROWID',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS frontier_visit_import (commander_id TEXT NOT NULL PRIMARY KEY '
      'REFERENCES commander(fid) ON DELETE CASCADE, at INTEGER NOT NULL, systems INTEGER NOT NULL, '
      'new_systems INTEGER NOT NULL)',
    );
  }

  /// The list asked for at Frontier, while it has not been handed out.
  static Future<void> _createFrontierRequest(final Database db) => db.execute(
    'CREATE TABLE IF NOT EXISTS frontier_visit_request (id INTEGER PRIMARY '
    'KEY CHECK (id = 1), requested_at INTEGER NOT NULL, checked_at INTEGER)',
  );

  static Future<void> _takeFrontierRequest(final Database db) async {
    if (!await KeptStateStore.exists(db)) return;
    final row = (await db.rawQuery(
      "SELECT json(json) AS json FROM kept_state WHERE owner = 'frontier'",
    )).firstOrNull;
    if (row != null) {
      final json = jsonDecode(row['json']! as String);
      if (json case {'requestedAt': final String requested}) {
        if (DateTime.tryParse(requested) case final at?) {
          await _writeFrontierRequest(db, (
            requested: at,
            checked: DateTime.tryParse('${json['checkedAt']}'),
          ));
        }
      }
      await db.execute("DELETE FROM kept_state WHERE owner = 'frontier'");
    }
  }

  // Some development builds already wrote Spansh state under v5. Keep it
  // and leave any earlier EDSM catalogue available for offline lookups.
  static Future<void> _createSpanshTables(final Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS spansh_catalogue (id INTEGER PRIMARY KEY, '
      'systems INTEGER NOT NULL, dump_of TEXT NOT NULL, checked_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS spansh_resume (id INTEGER PRIMARY KEY, '
      'path TEXT NOT NULL, modified TEXT NOT NULL, etag TEXT, total INTEGER NOT NULL, '
      'processed INTEGER NOT NULL, added INTEGER NOT NULL, offset INTEGER NOT NULL, '
      'bits INTEGER NOT NULL, value INTEGER NOT NULL, crc INTEGER NOT NULL, '
      'length INTEGER NOT NULL, dictionary BLOB NOT NULL)',
    );
  }
}

JournalLogFileName? _cursorFile(final Map<String, Object?>? row) =>
    row == null ? null : JournalLogFileName.of(File(row['file'] as String));

/// When Frontier was asked for the list of visited systems, and when last
/// whether it is ready.
typedef FrontierVisitRequest = ({DateTime requested, DateTime? checked});

/// An import of Frontier's list of visited systems: how many it listed and
/// how many of them the journal had no arrival in.
typedef FrontierVisitImport = ({
  String fid,
  DateTime at,
  int systems,
  int newSystems,
});

typedef _Scan = ({String? fid, int address, Map<String, dynamic> event});

/// How the commander got there: `ship`, `taxi`, `carrier` or not known, and
/// the callsign of the `carrier`.
typedef _Visit = ({
  String fid,
  int address,
  int at,
  bool isLocation,
  String? transport,
  String? carrier,
});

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

List<Object?> _systemValues(
  final _SystemObservation system,
  final Set<int> sectors,
) {
  final name = storedSystemName(system.address, system.name);
  // A named system can be the only known address in its sector.
  if (system.address >= 0 && system.address < 1 << 55) {
    sectors.add(systemSector(system.address));
  }
  return [
    system.address,
    name,
    system.position?.x,
    system.position?.y,
    system.position?.z,
    system.cell,
    system.starClass,
  ];
}

String? _starClass(final Object? value) {
  final text = value is String ? value.trim() : null;
  return text?.isNotEmpty == true ? text : null;
}

bool _continuesSession(
  final JournalLogFileName? previous,
  final JournalLogFileName file,
) =>
    previous != null &&
    previous.started == file.started &&
    file.part <= previous.part + 1;

// Skip decoding unrelated events, including large inventory and route lists.
RegExp _eventPattern(final Set<String> names) =>
    RegExp(r'"event"[ \t]*:[ \t]*"(?:' + names.join('|') + r')"');

const _arrivals = {'Location', 'FSDJump', 'CarrierJump'};
final _stationEvents = {
  ...JournalTelepresence.events,
  ..._arrivals,
  'Commander',
  'StartJump',
  'FSSSignalDiscovered',
};
final _stationContextLine = _eventPattern(_stationEvents);

/// The events which tell of Resource Extraction Sites, see
/// [ResSightingTracker]. Only the RES symbols below need decoding here.
const _resEvents = {
  'FSSSignalDiscovered',
  'SupercruiseDestinationDrop',
  'SupercruiseExit',
  'SupercruiseEntry',
};
final _moreEvents = {
  'Commander',
  'NewCommander',
  'ClearSavedGame',
  ...FleetManifest.events,
  ..._arrivals,
  ...CarrierTracker.events,
  ...ColonisationTracker.events,
  ...storedScanEvents,
  ...storedStationEvents,
  ..._resEvents,
  'StartJump',
  'FSDTarget',
};
final _journalEvents = {
  // Most signals are of no interest, see [_journalLine].
  ..._moreEvents.difference(const {'FSSSignalDiscovered'}),
  ...JournalTelepresence.events,
  ...PlayerState.events,
  ...EncounterTracker.events.difference(EncounterTracker.chatty),
};

/// Events which are mostly of no interest: only the lines of them which match.
final _filtered = {
  'FSSSignalDiscovered': _signalLine,
  for (final event in EncounterTracker.chatty) event: EncounterTracker.named,
};

/// Who the event [json] says is playing.
String? _commanderOf(final Map<String, dynamic> json) => switch (json) {
  {'event': 'Commander' || 'NewCommander' || 'LoadGame', 'FID': final String id}
      when id.isNotEmpty =>
    id,
  _ => null,
};
final _signalLine = RegExp(
  r'"SignalType"[ \t]*:[ \t]*"(?:'
  '${StationObservations.signalTypes.keys.join('|')}|FleetCarrier)"'
  r'|"IsStation"[ \t]*:[ \t]*true'
  r'|"SignalName"[ \t]*:[ \t]*"\$MULTIPLAYER_SCENARIO(?:14|77|78|79)_TITLE;"',
);

final _journalLine = RegExp(
  '${_eventPattern(_journalEvents).pattern}|${_signalLine.pattern}'
  '|${EncounterTracker.named.pattern}',
);

// The game normally writes a fixed header. Only trust the event name
// immediately following that timestamp, never a nested event in the payload.
// Nonstandard spacing, field order and escapes take the general path.
const _timePrefix = '{ "timestamp":"';
const _stampLength = 20;

String? _eventName(Uint8List data, int start, int end) {
  const event = '", "event":"';
  final stamp = start + _timePrefix.length;
  final key = stamp + _stampLength;
  final name = key + event.length;
  if (name >= end) return null;
  for (var i = 0; i < _timePrefix.length; i++) {
    if (data[start + i] != _timePrefix.codeUnitAt(i)) return null;
  }
  for (var i = stamp; i < key; i++) {
    final c = data[i];
    if (c < 32 || c == 34 || c == 92 || c >= 128) return null;
  }
  for (var i = 0; i < event.length; i++) {
    if (data[key + i] != event.codeUnitAt(i)) return null;
  }
  for (var i = name; i < end; i++) {
    if (data[i] == 34) return String.fromCharCodes(data, name, i);
    if (data[i] == 92 || data[i] > 127) return null;
  }
  return null;
}

final class _CarrierMarketReads {
  _CarrierMarketReads(this.files, this.observations);

  final CompanionFiles files;
  final Map<CarrierObservation, CarrierOrderChange> observations;
  final _latest = <CompanionFile, Map<String, dynamic>?>{};

  Future<void> read(
    FleetCarrierJournal journal,
    Map<String, dynamic> event,
    int market, [
    Map<String, dynamic>? companion,
  ]) async {
    final timestamp = DateTime.tryParse('${event['timestamp']}')?.toUtc();
    if (timestamp == null) return;
    final bartender = event['event'] == 'FCMaterials';
    final board = bartender ? CarrierMarket.bartender : CarrierMarket.commodity;
    final key = (market, board, timestamp);
    var change =
        observations[key] ??
        CarrierOrderChange.fromCompanion(board, event['Items']);
    if (change == null) {
      final file = bartender ? CompanionFile.fcMaterials : CompanionFile.market;
      if (companion == null && !_latest.containsKey(file)) {
        _latest[file] = await files.read(file);
      }
      var json = companion ?? _latest[file];
      bool matches(Map<String, dynamic>? value) =>
          value?['MarketID'] == market &&
          DateTime.tryParse('${value?['timestamp']}')?.toUtc() == timestamp &&
          value?['Items'] is List;
      if (!matches(json) &&
          DateTime.now().toUtc().difference(timestamp) < files.liveWindow) {
        final record = PlayerJournalEventRecord.fromJson(event);
        await files.attach(record);
        json = record.companion;
        if (matches(json)) _latest[file] = json;
      }
      if (matches(json)) {
        change = CarrierOrderChange.fromCompanion(board, json!['Items']);
      }
    }
    if (change == null) return;
    if (!observations.containsKey(key)) {
      observations[key] = change;
      journal.observations.add((market, timestamp, change));
    }
    journal.orders.add((market, timestamp, change));
    journal.tracker.observeMarket(change);
  }
}

/// The pre-34 cursor stays fixed while journal_read advances, even across a
/// restart halfway through the upgrade. Without a usable cursor, protect
/// existing plans for the first replay rather than guessing their age.
final class _CareerMigration {
  const _CareerMigration(this.file, this.offset);

  final JournalLogFileName? file;
  final int offset;

  static Future<void> begin(Database db) async {
    if ((await db.query('commander', limit: 1)).isEmpty) return;
    await db.execute(
      'CREATE TABLE legacy_journal_cursor AS '
      'SELECT file, offset FROM journal_read WHERE id = 1',
    );
  }

  static Future<_CareerMigration?> load(Database db) async {
    if (!await StateTableStore.has(db, 'legacy_journal_cursor', 'file')) {
      return null;
    }
    final row = (await db.query('legacy_journal_cursor')).firstOrNull;
    return _CareerMigration(_cursorFile(row), row?['offset'] as int? ?? 0);
  }

  /// Last byte already processed by the old importer in this file.
  int through(File log, int limit) {
    final boundary = file;
    if (boundary == null) return limit;
    final order = JournalLogFileName.of(log)!.compareTo(boundary);
    if (order < 0) return limit;
    return order == 0 ? offset : 0;
  }

  bool reached((String, int)? position) {
    if (position == null) return false;
    final boundary = file;
    if (boundary == null) return true;
    final order = JournalLogFileName.of(File(position.$1))!.compareTo(boundary);
    return order > 0 || (order == 0 && position.$2 >= offset);
  }
}

enum _Reset { replayed, fresh }

/// Processes only complete lines after [from]. The commander carries over
/// to the next part of the same session until the journal identifies another.
Future<
  ({
    Map<String, String?> commanders,
    Map<int, _SystemObservation> systems,
    List<_Visit> visits,
    List<_Scan> scans,
    Set<String> carriers,
    Set<String> colonies,
    Map<String, _Reset> deleted,
    List<(String, ColonyClaimChange)> claims,
    int end,
    String? fid,
    int? scanAddress,
    bool telepresence,
    StationObservations stations,
    List<ResSighting> res,
    ResKind? resDrop,
    JournalEncounters encounters,
    bool any,
    bool more,
  })?
>
_readJournal(
  final File file, {
  required final int from,
  required String? fid,
  required bool telepresence,
  Map<String, FleetCarrierJournal>? carriers,
  Map<String, ColonisationTracker>? colonies,
  _CarrierMarketReads? marketReads,
  void Function(
    String fid,
    Map<String, dynamic> json,
    Map<String, dynamic>? file,
  )?
  onPlayer,
  PlayerStates? players,
  List<PlayerJournalEventRecord>? records,
  bool stationContextOnly = false,
  int? scanAddress,
  ResKind? resDrop,
  Set<String> metCommanders = const {},
  Object? encounterContext,
  String? stationDrop,
  Map<(int, String), String?>? stationTypes,
  int? until,
  int? knownEnd,
  _CareerMigration? migration,
  void Function(int)? onBytes,
}) async {
  final commanders = <String, String?>{?fid: null};
  final crew = JournalTelepresence(active: telepresence);
  final stations = StationObservations(stationDrop, stationTypes ?? {});
  final res = ResSightingTracker()..dropped = resDrop;
  final seen = <(int, ResKind, String), ResSighting>{};
  final systems = <int, _SystemObservation>{};
  final visits = <_Visit>[];
  final scans = <_Scan>[];
  final carrierUpdates = <String>{};
  final colonyUpdates = <String>{};
  final deleted = <String, _Reset>{};
  var historical = false;
  final claims = <(String, ColonyClaimChange)>[];
  final encounters = JournalEncounters(metCommanders);
  if (encounterContext != null) encounters.restoreContext(encounterContext);

  // A file can contain both careers. Discard its uncommitted personal
  // changes too, keeping the shared observations of bodies and stations.
  void forget(String id, DateTime at) {
    deleted[id] = historical ? _Reset.replayed : _Reset.fresh;
    players?.forget(id);
    commanders.remove(id);
    visits.removeWhere((v) => v.fid == id);
    claims.removeWhere((c) => c.$1 == id);
    stations.encounters.removeWhere((e) => e.fid == id);
    for (var i = 0; i < scans.length; i++) {
      final scan = scans[i];
      if (scan.fid == id) {
        scans[i] = (fid: null, address: scan.address, event: scan.event);
      }
    }
    carriers?.remove(id);
    carrierUpdates.remove(id);
    if (colonies?[id] case final tracker? when historical) {
      tracker.retainSince(at);
      colonyUpdates.add(id);
    } else {
      colonies?.remove(id);
      colonyUpdates.remove(id);
    }
    if (fid == id) {
      fid = null;
      scanAddress = null;
      res.dropped = null;
      stations.clearDrop();
      stations.siteParent = null;
      stationTypes?.clear();
    }
  }

  // Whether there was something to keep, and more than about the commander.
  var any = false;
  var more = false;
  final names = stationContextOnly ? _stationEvents : _journalEvents;
  final relevant = stationContextOnly ? _stationContextLine : _journalLine;
  try {
    final last = records != null ? until! : knownEnd ?? await file.length();
    final limit = until == null ? last : math.min(last, until);
    final cutoff = migration?.through(file, limit) ?? 0;
    var end = from;
    if (limit > from) {
      Future<void>? pendingMarket;
      void fold(Map<String, dynamic> json, [Map<String, dynamic>? companion]) {
        final wasRemote = crew.active;
        final remote = crew.ignores(json);
        final event = json['event'];
        // A drop on another pilot's ship is no drop of this one's exit.
        if (crew.active != wasRemote) {
          any = true;
          res.dropped = null;
          stations.clearDrop();
          stationTypes?.clear();
        }
        if (stationContextOnly) {
          if (!remote) stations.apply(json, null);
          return;
        }
        // A RES belongs to the galaxy, not to whoever's ship saw it: unlike
        // travel and scans, it is kept in multicrew too. Each event names
        // its system, but for the drop, which only waits for its exit.
        if (_resEvents.contains(event)) {
          if (res.apply(json) case final s?) seen[s.key] = s;
        }
        if (remote) return;
        if (event == 'ClearSavedGame') {
          // A legacy name alone is not a stable identity.
          final id = json['FID'];
          final at = DateTime.tryParse('${json['timestamp']}');
          if (id is String && id.isNotEmpty && at != null) {
            final start = players?.createdAt[id];
            if (start == null || at.isAfter(start)) forget(id, at);
          }
          return;
        }
        if (EncounterTracker.events.contains(event)) encounters.apply(json);
        if (event == 'Commander' ||
            event == 'NewCommander' ||
            event == 'LoadGame') {
          if (_commanderOf(json) case final id?) {
            final start = players?.createdAt[id];
            final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
            if (start != null && at != null && at.isBefore(start)) {
              // No personal owner for the rest of this old session. Shared
              // galaxy data still goes through the normal import below.
              fid = null;
              scanAddress = null;
              return;
            }
            if (event == 'NewCommander') {
              if (at == null) return;
              // On the first replay of an older database we may see the
              // original creation of the very career we already have.
              final previous = start ?? players?.commanders[id]?.first;
              final afterCursor = migration != null && !historical;
              if ((previous != null && previous.isBefore(at)) ||
                  (start == null && afterCursor)) {
                forget(id, at);
              }
              players?.createdAt[id] = at;
            }
            if (id != fid) {
              scanAddress = null;
              players?.logIn(id, fid);
            }
            fid = id;
            final name = json[event == 'LoadGame' ? 'Commander' : 'Name'];
            commanders[id] = name is String && name.isNotEmpty
                ? name
                : commanders[id];
          } else if (event != 'LoadGame') {
            fid = null;
            scanAddress = null;
          }
        }
        final commander = fid;
        if (commander != null && PlayerState.events.contains(event)) {
          onPlayer?.call(commander, json, companion);
        }
        if (event == 'FSSSignalDiscovered' ||
            storedStationEvents.contains(event) ||
            _arrivals.contains(event) ||
            event == 'StartJump' ||
            event == 'Commander' ||
            event == 'LoadGame') {
          stations.apply(json, scanAddress, commander);
        }
        if (colonies != null &&
            commander != null &&
            ColonisationTracker.events.contains(event)) {
          final tracker = colonies.putIfAbsent(
            commander,
            ColonisationTracker.new,
          );
          final parent = event == 'Docked' ? stations.siteParent : null;
          if (tracker.applyJournal(
            parent == null ? json : {...json, 'siteParent': parent},
            onClaim: (change) {
              // The old importer already applied these ownership changes.
              // Replaying a release could undo a later manual claim.
              if (!historical || migration?.file == null) {
                claims.add((commander, change));
              }
            },
          )) {
            colonyUpdates.add(commander);
          }
        }
        if (carriers != null &&
            commander != null &&
            CarrierTracker.events.contains(event)) {
          final carrier = carriers.putIfAbsent(
            commander,
            FleetCarrierJournal.new,
          );
          carrier.apply(json);
          carrierUpdates.add(commander);
          final market = carrier.tracker.state.id;
          if ((event == 'Market' || event == 'FCMaterials') &&
              market != null &&
              json['MarketID'] == market) {
            pendingMarket = marketReads?.read(carrier, json, market, companion);
          }
        }
        // Older scans omitted SystemAddress. Only a confirmed arrival can
        // supply it. Neither a jump target nor a remote scan moves the ship.
        if (_arrivals.contains(event)) {
          scanAddress = parseSystemAddress(json['SystemAddress']);
        } else if (storedScanEvents.contains(event)) {
          final address = json['SystemAddress'] == null
              ? scanAddress
              : parseSystemAddress(json['SystemAddress']);
          if (address != null && address >= 0) {
            scans.add((fid: fid, address: address, event: json));
          }
          return;
        }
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
              return;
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
            if (system == null) return;
            final address = system.address;
            if (address == null || address < 0) return;
            final cell = galaxyCell(system.x, system.y, system.z);
            if (cell == null) return;
            systems[address] = (
              address: address,
              name: system.name,
              position: system,
              cell: cell,
              starClass:
                  _starClass(system.starClass) ?? systems[address]?.starClass,
            );
            final at = DateTime.tryParse('${json['timestamp']}');
            if (commander == null || at == null) return;
            visits.add((
              fid: commander,
              address: address,
              at: at.millisecondsSinceEpoch ~/ 1000,
              isLocation: json['event'] == 'Location',
              transport: switch (json['event']) {
                'CarrierJump' => 'carrier',
                'FSDJump' => json['Taxi'] == true ? 'taxi' : 'ship',
                // Logged in elsewhere than before: nothing tells how.
                _ => null,
              },
              carrier: switch (json) {
                {
                  'event': 'CarrierJump',
                  'StationType': 'FleetCarrier',
                  'StationName': final String callsign,
                } =>
                  callsign,
                _ => null,
              },
            ));
        }
      }

      // One event of an unexpected shape must not stop the import for good.
      void take(Map<String, dynamic> json, [Map<String, dynamic>? companion]) {
        final event = '${json['event']}';
        if (_moreEvents.contains(event)) {
          any = more = true;
        } else if (PlayerState.events.contains(event)) {
          any = true;
        }
        try {
          fold(json, companion);
          if (!encounters.isEmpty) any = true;
        } on Object catch (error, stack) {
          PlayerJournalEventRecord.warnOnce(
            'import:$event',
            'Journal event "$event" could not be imported: $error\n$stack',
          );
        }
      }

      // Large snapshots often repeat unchanged apart from their timestamp.
      // Keep at most one per kind per file and still deliver every event.
      final snapshots =
          <String, ({String fields, Map<String, dynamic> json})>{};
      void readLine(String line, String? event) {
        const start = _timePrefix.length;
        const end = start + _stampLength;
        final cache = const {
          'ShipLocker',
          'Loadout',
          'StoredModules',
          'Materials',
        }.contains(event);
        if (cache) {
          final previous = snapshots[event];
          if (previous != null &&
              line.length == end + previous.fields.length &&
              line.endsWith(previous.fields)) {
            take({...previous.json, 'timestamp': line.substring(start, end)});
            return;
          }
        }
        final Object? json;
        try {
          json = jsonDecode(line);
        } on FormatException {
          return;
        }
        if (json is! Map<String, dynamic>) return;
        if (cache &&
            event != null &&
            (event != 'ShipLocker' || json['Items'] is List) &&
            json['timestamp'] == line.substring(start, end)) {
          snapshots[event] = (fields: line.substring(end), json: json);
        }
        take(json);
      }

      if (records != null) {
        for (final record in records) {
          final at = record.position!.end;
          if (at <= from || at > limit) continue;
          historical = at <= cutoff;
          take(record.rawJson, record.companion);
          if (pendingMarket case final Future<void> read) {
            pendingMarket = null;
            await read;
          }
        }
        end = limit;
      }

      final reader = JournalReader(file, from: end);
      var reached = from;
      await for (final lines
          in records != null
              ? const Stream<List<JournalLine>>.empty()
              : reader.read(until: limit)) {
        // The last block is reported by the caller only after commit.
        if (reached > from) onBytes?.call(reached - from);
        reached = reader.position;
        for (final line in lines) {
          final event = _eventName(line.data, line.start, line.stop);
          final known = names.contains(event);
          if (!known && event != null && !_filtered.containsKey(event)) {
            continue;
          }
          final text = line.text;
          if (!known) {
            final filter = event == null ? relevant : _filtered[event]!;
            if (!filter.hasMatch(text)) continue;
          }
          historical = line.end <= cutoff;
          readLine(text, event);
          if (pendingMarket case final Future<void> read) {
            pendingMarket = null;
            await read;
          }
        }
      }
      end = reader.end;
      // A file truncated after the snapshot must not advance the cursor.
      if (reader.position != limit) return null;
    }
    return (
      commanders: commanders,
      systems: systems,
      visits: visits,
      scans: scans,
      carriers: carrierUpdates,
      colonies: colonyUpdates,
      deleted: deleted,
      claims: claims,
      end: end,
      fid: fid,
      scanAddress: scanAddress,
      telepresence: crew.active,
      stations: stations,
      res: seen.values.toList(),
      resDrop: res.dropped,
      encounters: encounters,
      any: any,
      more: more,
    );
  } on FileSystemException {
    return null;
  }
}
