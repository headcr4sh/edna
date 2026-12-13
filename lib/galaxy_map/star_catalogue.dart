import 'dart:async';
import 'dart:convert' show LineSplitter, jsonDecode, utf8;
import 'dart:io'
    show
        File,
        FileMode,
        HttpClient,
        HttpClientResponse,
        HttpDate,
        HttpHeaders,
        HttpStatus,
        gzip;
import 'dart:isolate' show Isolate, ReceivePort, SendPort;
import 'dart:math' as math;

import 'package:edna/debug/log_store.dart' show LogLevel, LogStore, LogStream;
import 'package:edna/galaxy_map/galaxy_cells.dart'
    show galaxyCell, galaxyCellsAround;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/visited_systems.dart'
    show VisitedSystems, insertExternalSystemSql;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/edsm/edsm_client.dart' show edsmLimiter;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart' show OpenMode, sqlite3;

/// What [StarCatalogue] is doing.
enum StarCatalogueTask { idle, downloading, importing, updating }

/// The state of [StarCatalogue], shown in the settings.
@immutable
final class StarCatalogueState {
  const StarCatalogueState({
    this.systems = 0,
    this.dumpOf,
    this.task = StarCatalogueTask.idle,
    this.progress,
    this.error,
  });

  /// Systems with positions in the galaxy database at the last dump import.
  final int systems;

  /// When EDSM made the newest dump taken in.
  final DateTime? dumpOf;

  final StarCatalogueTask task;

  /// How far [task] got, 0 to 1, if known.
  final double? progress;

  /// Why the last task failed, `null` if it did not.
  final String? error;

  bool get installed => dumpOf != null;
}

/// The place of every star system EDSM knows - from EDSM's nightly dump
/// (<https://www.edsm.net/en/nightly-dumps>), without bodies or stations -
/// added to the galaxy database so nearby systems can be found locally.
///
/// Nothing is downloaded until the player asks for it in the settings: the
/// dump of all systems is about 4 GB. Once there, it is updated once a day with the
/// dump of the systems of the last seven days, see [updateIfDue].
class StarCatalogue {
  StarCatalogue({final VisitedSystems? systems})
    : _systems = systems ?? VisitedSystems.instance;

  static final StarCatalogue instance = StarCatalogue();

  final VisitedSystems _systems;

  static final Uri fullDump = Uri.https(
    'www.edsm.net',
    '/dump/systemsWithCoordinates.json.gz',
  );
  static final Uri weekDump = Uri.https(
    'www.edsm.net',
    '/dump/systemsWithCoordinates7days.json.gz',
  );

  /// How often the catalogue is brought up to date.
  static const Duration updateEvery = Duration(days: 1);

  final ValueNotifier<StarCatalogueState> state = ValueNotifier(
    const StarCatalogueState(),
  );

  HttpClient? _http;
  Isolate? _worker;
  bool _cancelled = false;

  /// Reads what the catalogue holds into [state].
  Future<void> load() async {
    final file = _systems.databaseFile;
    if (!file.existsSync()) {
      state.value = const StarCatalogueState();
      return;
    }
    try {
      final path = file.path;
      final meta = await Isolate.run(() => _readDumpState(path));
      state.value = StarCatalogueState(
        systems: meta?.systems ?? 0,
        dumpOf: meta?.dumpOf,
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. stars: the catalogue cannot be read: $error');
      state.value = const StarCatalogueState();
    }
  }

  /// The [limit] systems nearest to [center] within [radius] ly, nearest
  /// first; `null` while there is no catalogue.
  Future<List<GalaxySystem>?> around(
    final GalaxySystem center, {
    final double radius = 100,
    final int limit = 400,
  }) async {
    if (!state.value.installed) return null;
    final path = _systems.databaseFile.path;
    try {
      return await Isolate.run(
        () => _around(path, center.x, center.y, center.z, radius, limit),
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. stars: no systems around ${center.name}: $error');
      return null;
    }
  }

  /// Downloads the dump of all systems and builds the catalogue of it. The
  /// systems become available as batches are committed. A download cut short
  /// goes on where it stopped next time.
  Future<void> install() => _run(StarCatalogueTask.downloading, () async {
    final gz = File('${_systems.databaseFile.path}.edsm-download.gz');
    final dumpOf = await _download(fullDump, gz, resume: true);
    if (dumpOf == null) return;
    _set(task: StarCatalogueTask.importing, progress: 0);
    try {
      await importDump(gz, dumpOf: dumpOf);
    } on Object {
      // A dump which cannot be read is not gone on with next time, but
      // downloaded anew.
      if (!_cancelled) _forget(gz);
      rethrow;
    }
    if (!_cancelled) _forget(gz);
  });

  /// When EDSM made the dump which is being downloaded to [gz], as it said
  /// when the download started: a download is only gone on with if the dump
  /// is still that one (`If-Range`).
  static File _madeFile(final File gz) => File('${gz.path}.made');

  static void _forget(final File gz) {
    for (final f in [gz, _madeFile(gz)]) {
      if (f.existsSync()) f.deleteSync();
    }
  }

  /// Adds previously unknown systems from a dump EDSM made at [dumpOf].
  @visibleForTesting
  Future<void> importDump(
    final File gz, {
    required final DateTime dumpOf,
  }) async {
    final path = await _systems.openForCatalogue();
    if (!_cancelled) await _import(path, gz.path, dumpOf: dumpOf);
  }

  /// Takes in the dump of the systems of the last seven days, if the last
  /// one is a day old - or with [force].
  ///
  /// EDSM is asked only whether it made a newer one (`If-Modified-Since`):
  /// until it did, nothing is downloaded. After a failure the next try waits
  /// an hour, then twice as long each time, up to [updateEvery].
  Future<void> updateIfDue({final bool force = false}) async {
    final s = state.value;
    if (!s.installed || s.task != StarCatalogueTask.idle) return;
    final dumpOf = s.dumpOf;
    final now = DateTime.now();
    if (!force &&
        (dumpOf != null && now.difference(dumpOf) < updateEvery ||
            _retryAt != null && now.isBefore(_retryAt!))) {
      return;
    }
    var failed = false;
    await _run(StarCatalogueTask.updating, () async {
      final gz = File('${_systems.databaseFile.path}.edsm-update.gz');
      try {
        final made = await _download(
          weekDump,
          gz,
          resume: false,
          newerThan: dumpOf,
        );
        if (made == null || made == dumpOf) return;
        await importDump(gz, dumpOf: made);
      } on Object {
        failed = true;
        rethrow;
      } finally {
        _forget(gz);
      }
    });
    if (failed) {
      _retryPause = _retryPause == Duration.zero
          ? const Duration(hours: 1)
          : _retryPause * 2 > updateEvery
          ? updateEvery
          : _retryPause * 2;
      _retryAt = DateTime.now().add(_retryPause);
    } else {
      _retryPause = Duration.zero;
      _retryAt = null;
    }
  }

  /// Not to try [updateIfDue] again before, after it failed.
  DateTime? _retryAt;
  Duration _retryPause = Duration.zero;

  /// Stops what is being done; a download goes on where it stopped next time.
  void cancel() {
    _cancelled = true;
    _http?.close(force: true);
    _worker?.kill(priority: Isolate.immediate);
  }

  Future<void> _run(
    final StarCatalogueTask task,
    final Future<void> Function() body,
  ) async {
    if (state.value.task != StarCatalogueTask.idle) return;
    _cancelled = false;
    _set(task: task, progress: null, error: null);
    try {
      ExternalAccess.require('EDSM');
      await body();
      await load();
    } on Object catch (error) {
      await load();
      if (!_cancelled) {
        debugPrint('E.D.N.A. stars: $error');
        _set(error: '$error');
      }
    } finally {
      _http = null;
      _worker = null;
    }
  }

  void _set({
    final StarCatalogueTask? task,
    final double? progress,
    final String? error,
  }) {
    final s = state.value;
    state.value = StarCatalogueState(
      systems: s.systems,
      dumpOf: s.dumpOf,
      task: task ?? s.task,
      progress: progress,
      error: error,
    );
  }

  /// Downloads [url] to [to] - going on with what is there with [resume] -
  /// and returns when EDSM made it; `null` if it was cancelled, [newerThan]
  /// itself if EDSM made none since.
  ///
  /// Goes through [edsmLimiter], like every request to EDSM.
  Future<DateTime?> _download(
    final Uri url,
    final File to, {
    required final bool resume,
    final DateTime? newerThan,
  }) async {
    ExternalAccess.check(url);
    await to.parent.create(recursive: true);
    await edsmLimiter.acquire();
    final log = LogStore.instance;
    final stream = LogStream.ofHost(url.host);
    final http = _http = HttpClient()
      ..userAgent = ednaUserAgent
      ..connectionTimeout = const Duration(seconds: 30);
    final madeFile = _madeFile(to);
    // Gone on with only if it is known which dump the bytes there are of.
    final made = resume && to.existsSync() && madeFile.existsSync()
        ? madeFile.readAsStringSync()
        : null;
    final have = made != null ? to.lengthSync() : 0;
    final HttpClientResponse response;
    try {
      final request = await http.getUrl(url);
      if (have > 0) {
        request.headers
          ..set(HttpHeaders.rangeHeader, 'bytes=$have-')
          ..set('If-Range', made!);
      }
      if (newerThan != null) request.headers.ifModifiedSince = newerThan;
      log.add(stream, '→ GET $url${have > 0 ? ' from byte $have' : ''}');
      response = await request.close().timeout(const Duration(minutes: 1));
    } on Object {
      http.close(force: true);
      if (_cancelled) return null;
      rethrow;
    }
    final status = response.statusCode;
    edsmLimiter.observe(status, {
      for (final name in const [
        'retry-after',
        'x-rate-limit-remaining',
        'x-rate-limit-reset',
      ])
        if (response.headers.value(name) case final String value) name: value,
    });
    log.add(
      stream,
      '← $status GET $url',
      level: status >= 400 ? LogLevel.error : LogLevel.info,
    );
    if (status == HttpStatus.notModified && newerThan != null) {
      await response.drain<void>();
      return newerThan;
    }
    if (status == HttpStatus.requestedRangeNotSatisfiable && have > 0) {
      // All of it is there already - of the dump it was started with, or
      // EDSM would have sent the new one whole.
      await response.drain<void>();
      try {
        return HttpDate.parse(made!);
      } on FormatException {
        _forget(to);
        rethrow;
      }
    }
    if (status != HttpStatus.ok && status != HttpStatus.partialContent) {
      await response.drain<void>();
      throw Exception('EDSM answered $status for ${url.path}');
    }
    final append = status == HttpStatus.partialContent && have > 0;
    if (!append) {
      madeFile.writeAsStringSync(HttpDate.format(_madeAt(response)));
    }
    final total = (append ? have : 0) + response.contentLength;
    var got = append ? have : 0;
    final sink = to.openWrite(mode: append ? FileMode.append : FileMode.write);
    try {
      // A download which stalls is given up, and gone on with next time.
      await for (final chunk in response.timeout(const Duration(minutes: 1))) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) _set(progress: got / total);
      }
    } on Object {
      http.close(force: true);
      if (_cancelled) return null;
      rethrow;
    } finally {
      await sink.close();
    }
    if (_cancelled) return null;
    return _madeAt(response);
  }

  static DateTime _madeAt(final HttpClientResponse response) {
    final modified = response.headers.value(HttpHeaders.lastModifiedHeader);
    if (modified != null) {
      try {
        return HttpDate.parse(modified);
      } on FormatException {
        // Then now.
      }
    }
    return DateTime.now().toUtc();
  }

  /// Adds the systems in a worker isolate, using the shared database at [dbPath].
  Future<void> _import(
    final String dbPath,
    final String gzPath, {
    required final DateTime dumpOf,
  }) async {
    final port = ReceivePort();
    final done = Completer<void>();
    port.listen((final message) {
      switch (message) {
        case final double p:
          _set(progress: p);
        case final String error:
          if (!done.isCompleted) done.completeError(Exception(error));
        case null:
          if (!done.isCompleted) done.complete();
      }
    });
    _worker = await Isolate.spawn(
      _importWorker,
      (port.sendPort, dbPath, gzPath, dumpOf.toIso8601String()),
      onExit: port.sendPort,
      errorsAreFatal: true,
    );
    if (_cancelled) _worker?.kill(priority: Isolate.immediate);
    try {
      await done.future;
    } finally {
      port.close();
    }
  }

  /// A system of a line of the dump, `null` for lines which are none (the
  /// brackets around the list) and for systems without id64.
  static GalaxySystem? parseDumpLine(final String line) {
    var text = line.trim();
    if (text.endsWith(',')) text = text.substring(0, text.length - 1);
    if (!text.startsWith('{')) return null;
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    final system = GalaxySystem.fromEdsm(json);
    return system?.address == null ? null : system;
  }
}

({int systems, DateTime dumpOf})? _readDumpState(final String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final row = db
        .select('SELECT systems, dump_of FROM edsm_catalogue WHERE id = 1')
        .firstOrNull;
    return row == null
        ? null
        : (
            systems: row['systems'] as int,
            dumpOf: DateTime.parse(row['dump_of'] as String),
          );
  } finally {
    db.close();
  }
}

List<GalaxySystem> _around(
  final String path,
  final double x,
  final double y,
  final double z,
  final double radius,
  final int limit,
) {
  final cells = galaxyCellsAround(x, y, z, radius);
  if (cells.isEmpty) return const [];
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final rows = db.select(
      'SELECT address, name, x, y, z, star_class, '
      '(x - ?1) * (x - ?1) + (y - ?2) * (y - ?2) + (z - ?3) * (z - ?3) AS d '
      // The cells are integers calculated from the grid.
      "FROM system WHERE cell IN (${cells.join(',')}) "
      'AND d <= ?4 ORDER BY d, address LIMIT ?5',
      [x, y, z, radius * radius, limit],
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
        ),
    ];
  } finally {
    db.close();
  }
}

/// Adds the dump in batches so the journal writer can commit between batches.
/// The dump date advances only after the whole download has been imported.
Future<void> _importWorker(
  final (SendPort, String, String, String) args,
) async {
  final (port, dbPath, gzPath, dumpOf) = args;
  try {
    final db = sqlite3.open(dbPath, mode: OpenMode.readWrite);
    try {
      db.execute('PRAGMA busy_timeout = 10000');
      final insert = db.prepare(insertExternalSystemSql);
      try {
        final file = File(gzPath);
        final size = math.max(1, file.lengthSync());
        var read = 0;
        var inBatch = 0;
        var lastTold = 0.0;
        var complete = false;
        final compressed = file.openRead().map((final chunk) {
          read += chunk.length;
          return chunk;
        });
        final lines = compressed
            .transform(gzip.decoder)
            .transform(utf8.decoder)
            .transform(const LineSplitter());
        await for (final line in lines) {
          if (line.trim() == ']') complete = true;
          final system = StarCatalogue.parseDumpLine(line);
          if (system == null || system.address! < 0) continue;
          final cell = galaxyCell(system.x, system.y, system.z);
          if (cell == null) continue;
          if (inBatch == 0) db.execute('BEGIN IMMEDIATE');
          insert.execute([
            system.address,
            system.name,
            system.x,
            system.y,
            system.z,
            cell,
            system.starClass,
          ]);
          if (++inBatch == 10000) {
            db.execute('COMMIT');
            inBatch = 0;
            final progress = read / size;
            if (progress - lastTold >= 0.001) {
              lastTold = progress;
              port.send(progress);
            }
          }
        }
        if (!complete) {
          throw const FormatException('Incomplete EDSM systems dump');
        }
        if (inBatch != 0) db.execute('COMMIT');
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
    port.send(null);
  } on Object catch (error) {
    port.send('$error');
  }
}
