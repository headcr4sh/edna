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
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/edsm/edsm_client.dart' show edsmLimiter;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart' show Database, OpenMode, sqlite3;

/// Where the file of [StarCatalogue] is looked for; variable for tests.
File Function() starCatalogueFile = () => ednaDataFile('stars.db');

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

  /// How many systems the catalogue holds; 0 while there is none.
  final int systems;

  /// When EDSM made the newest dump taken in.
  final DateTime? dumpOf;

  final StarCatalogueTask task;

  /// How far [task] got, 0 to 1, if known.
  final double? progress;

  /// Why the last task failed, `null` if it did not.
  final String? error;

  bool get installed => systems > 0;
}

/// The place of every star system EDSM knows - from EDSM's nightly dump
/// (<https://www.edsm.net/en/nightly-dumps>), without bodies or stations -
/// kept in SQLite, to find the systems around a place without asking EDSM.
///
/// Nothing is downloaded until the player asks for it in the settings: the
/// dump of all systems is about 4 GB, the catalogue takes about 7 GB on disk
/// (some 100 million systems). Once there, it is brought up to date at most once a day with the
/// dump of the systems of the last seven days, see [updateIfDue].
///
/// The systems are kept by cells of [cellLy] light years (see [cellOf]), the
/// index of a search around a place. Coordinates are kept in 1/32 ly, the
/// grid of the game. Only the server instance has a catalogue.
class StarCatalogue {
  StarCatalogue({final File Function()? file})
    : _file = file ?? (() => starCatalogueFile());

  static final StarCatalogue instance = StarCatalogue();

  final File Function() _file;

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
    final path = _file().path;
    if (!File(path).existsSync()) {
      state.value = const StarCatalogueState();
      return;
    }
    try {
      final meta = await Isolate.run(() => _readMeta(path));
      state.value = StarCatalogueState(
        systems: int.tryParse(meta['systems'] ?? '') ?? 0,
        dumpOf: DateTime.tryParse(meta['dump_of'] ?? ''),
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
    final path = _file().path;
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
  /// catalogue there is used until the new one is complete; a download cut
  /// short goes on where it stopped next time.
  Future<void> install() => _run(StarCatalogueTask.downloading, () async {
    final gz = File('${_file().path}.download.gz');
    final dumpOf = await _download(fullDump, gz, resume: true);
    if (dumpOf == null) return;
    _set(task: StarCatalogueTask.importing, progress: 0);
    try {
      await importDump(gz, full: true, dumpOf: dumpOf);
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

  /// Takes the dump [gz], which EDSM made at [dumpOf], into the catalogue:
  /// as all of it with [full], else as what is new.
  @visibleForTesting
  Future<void> importDump(
    final File gz, {
    required final bool full,
    required final DateTime dumpOf,
  }) async {
    final path = _file().path;
    if (!full) {
      await _import(path, gz.path, full: false, dumpOf: dumpOf);
      return;
    }
    await File(path).parent.create(recursive: true);
    final fresh = File('$path.new');
    if (fresh.existsSync()) fresh.deleteSync();
    await _import(fresh.path, gz.path, full: true, dumpOf: dumpOf);
    if (_cancelled) return;
    await fresh.rename(path);
    for (final suffix in ['-wal', '-shm']) {
      final stale = File('$path$suffix');
      if (stale.existsSync()) stale.deleteSync();
    }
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
      final gz = File('${_file().path}.update.gz');
      try {
        final made = await _download(
          weekDump,
          gz,
          resume: false,
          newerThan: dumpOf,
        );
        if (made == null || made == dumpOf) return;
        await importDump(gz, full: false, dumpOf: made);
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

  /// Deletes the catalogue and what was downloaded for it.
  Future<void> remove() async {
    if (state.value.task != StarCatalogueTask.idle) cancel();
    final path = _file().path;
    for (final suffix in [
      '',
      '-wal',
      '-shm',
      '.new',
      '.download.gz',
      '.download.gz.made',
      '.update.gz',
      '.update.gz.made',
    ]) {
      final f = File('$path$suffix');
      if (f.existsSync()) await f.delete();
    }
    state.value = const StarCatalogueState();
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

  /// Takes the systems of the dump [gzPath] into the catalogue at [dbPath],
  /// in a worker isolate: all anew with [full], else adding to it.
  Future<void> _import(
    final String dbPath,
    final String gzPath, {
    required final bool full,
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
      (port.sendPort, dbPath, gzPath, full, dumpOf.toIso8601String()),
      onExit: port.sendPort,
      errorsAreFatal: true,
    );
    try {
      await done.future;
    } finally {
      port.close();
    }
  }

  /// The edge of a cell, in light years.
  static const int cellLy = 64;

  /// The cell of the place [x], [y], [z] in 1/32 ly, see [StarCatalogue].
  static int cellOf(final int x, final int y, final int z) {
    int c(final int v) => (v / (cellLy * 32)).floor() + 2048;
    return (c(x) << 24) | (c(y) << 12) | c(z);
  }

  /// A system of a line of the dump, `null` for lines which are none (the
  /// brackets around the list) and for systems without id64.
  static ({int id64, String name, int x, int y, int z})? parseDumpLine(
    final String line,
  ) {
    var text = line.trim();
    if (text.endsWith(',')) text = text.substring(0, text.length - 1);
    if (!text.startsWith('{')) return null;
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map) return null;
    final id64 = json['id64'], name = json['name'], coords = json['coords'];
    if (id64 is! int || name is! String || coords is! Map) return null;
    final x = coords['x'], y = coords['y'], z = coords['z'];
    if (x is! num || y is! num || z is! num) return null;
    return (
      id64: id64,
      name: name,
      x: (x * 32).round(),
      y: (y * 32).round(),
      z: (z * 32).round(),
    );
  }
}

Map<String, String> _readMeta(final String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly)
    // While the catalogue is being added to, readers wait their turn.
    ..execute('PRAGMA busy_timeout = 10000');
  try {
    return {
      for (final row in db.select('SELECT key, value FROM meta'))
        row['key'] as String: row['value'] as String,
    };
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
  final cx = (x * 32).round(), cy = (y * 32).round(), cz = (z * 32).round();
  final r = (radius * 32).ceil();
  final edge = StarCatalogue.cellLy * 32;
  final cells = <int>[
    for (var i = ((cx - r) / edge).floor(); i <= ((cx + r) / edge).floor(); i++)
      for (
        var j = ((cy - r) / edge).floor();
        j <= ((cy + r) / edge).floor();
        j++
      )
        for (
          var k = ((cz - r) / edge).floor();
          k <= ((cz + r) / edge).floor();
          k++
        )
          StarCatalogue.cellOf(i * edge, j * edge, k * edge),
  ];
  final db = sqlite3.open(path, mode: OpenMode.readOnly)
    // While the catalogue is being added to, readers wait their turn.
    ..execute('PRAGMA busy_timeout = 10000');
  try {
    final rows = db.select(
      'SELECT name, x, y, z, '
      '(x - ?1) * (x - ?1) + (y - ?2) * (y - ?2) + (z - ?3) * (z - ?3) AS d '
      // The cells are numbers of our own making.
      'FROM star WHERE cell IN (${cells.join(',')}) '
      'AND d <= ?4 ORDER BY d LIMIT ?5',
      [cx, cy, cz, r * r, limit],
    );
    return [
      for (final row in rows)
        GalaxySystem(
          name: row['name'] as String,
          x: (row['x'] as int) / 32,
          y: (row['y'] as int) / 32,
          z: (row['z'] as int) / 32,
        ),
    ];
  } finally {
    db.close();
  }
}

/// Builds or adds to the catalogue, see [StarCatalogue._import]. Tells its
/// progress (a `double`), an error (a `String`) or that it is done (`null`)
/// through the port.
Future<void> _importWorker(
  final (SendPort, String, String, bool, String) args,
) async {
  final (port, dbPath, gzPath, full, dumpOf) = args;
  Database? db;
  try {
    db = sqlite3.open(dbPath);
    if (full) {
      db.execute('PRAGMA journal_mode = OFF');
      db.execute('PRAGMA synchronous = OFF');
      db.execute(
        'CREATE TABLE star (id64 INTEGER NOT NULL, name TEXT NOT NULL, '
        'x INTEGER NOT NULL, y INTEGER NOT NULL, z INTEGER NOT NULL, '
        'cell INTEGER NOT NULL)',
      );
      db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
    } else {
      db.execute('PRAGMA journal_mode = WAL');
    }
    final insert = db.prepare(
      'INSERT INTO star (id64, name, x, y, z, cell) VALUES (?, ?, ?, ?, ?, ?)',
    );
    // Adding to the catalogue: a system which is there gets its name (EDSM
    // renames now and then), its place is that of its id64.
    final rename = full
        ? null
        : db.prepare('UPDATE star SET name = ? WHERE cell = ? AND id64 = ?');
    final file = File(gzPath);
    final size = math.max(1, file.lengthSync());
    var read = 0;
    var inBatch = 0;
    var added = 0;
    var lastTold = 0.0;
    db.execute('BEGIN');
    final compressed = file.openRead().map((final chunk) {
      read += chunk.length;
      return chunk;
    });
    final lines = compressed
        .transform(gzip.decoder)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      final s = StarCatalogue.parseDumpLine(line);
      if (s == null) continue;
      final cell = StarCatalogue.cellOf(s.x, s.y, s.z);
      if (rename != null) {
        rename.execute([s.name, cell, s.id64]);
        if (db.updatedRows > 0) continue;
      }
      insert.execute([s.id64, s.name, s.x, s.y, s.z, cell]);
      added++;
      if (++inBatch == 100000) {
        db.execute('COMMIT');
        db.execute('BEGIN');
        inBatch = 0;
        final p = read / size;
        if (p - lastTold >= 0.001) {
          lastTold = p;
          port.send(full ? p * 0.95 : p);
        }
      }
    }
    db.execute('COMMIT');
    insert.close();
    rename?.close();
    if (full) {
      // One sort once all are in: much quicker than keeping it up to date
      // while adding.
      db.execute('CREATE INDEX star_cell ON star (cell)');
      db.execute('PRAGMA journal_mode = WAL');
    }
    final before = full
        ? 0
        : int.tryParse(
                '${db.select("SELECT value FROM meta WHERE key = 'systems'").firstOrNull?['value']}',
              ) ??
              0;
    final count = before + added;
    db.execute(
      'INSERT OR REPLACE INTO meta (key, value) VALUES '
      "('systems', ?), ('dump_of', ?)",
      ['$count', dumpOf],
    );
    db.close();
    db = null;
    // Told once the database is closed: it is read right away.
    port.send(null);
  } on Object catch (error) {
    db?.close();
    port.send('$error');
  }
}
