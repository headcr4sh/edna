import 'dart:async' show StreamIterator, TimeoutException, Timer;
import 'dart:collection' show Queue;
import 'dart:convert' show LineSplitter, jsonDecode, utf8;
import 'dart:io' show File, HttpDate, HttpStatus, SocketException;
import 'dart:isolate' show Isolate, ReceivePort, SendPort;
import 'dart:typed_data' show Uint8List;

import 'package:edna/debug/log_store.dart' show LogLevel, LogStore, LogStream;
import 'package:edna/galaxy_map/catalogue_client.dart' show CatalogueClient;
import 'package:edna/galaxy_map/catalogue_gzip.dart';
import 'package:edna/galaxy_map/catalogue_stats.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart' show galaxyCellsAround;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/procedural_names.dart' show systemName;
import 'package:edna/galaxy_map/visited_systems.dart'
    show CatalogueBatch, CatalogueResume, CatalogueWrite, VisitedSystems;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/rate_limiter.dart' show RateLimiter, retryAfterOf;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, immutable, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart' show OpenMode, sqlite3;

export 'package:edna/galaxy_map/catalogue_stats.dart' show CatalogueStats;

part 'catalogue_import.dart';
part 'catalogue_download.dart';

enum StarCatalogueTask { idle, importing, updating }

/// The state of the Spansh catalogue shown in Preferences.
@immutable
final class StarCatalogueState {
  const StarCatalogueState({
    this.systems = 0,
    this.dumpOf,
    this.task = StarCatalogueTask.idle,
    this.progress,
    this.stats,
    this.paused = false,
    this.error,
  });

  /// Systems with positions in the galaxy database at the last dump import.
  final int systems;
  final DateTime? dumpOf;
  final StarCatalogueTask task;
  final double? progress;
  final CatalogueStats? stats;
  final bool paused;
  final String? error;

  bool get installed => dumpOf != null;
  bool get needsFullDownload =>
      dumpOf == null ||
      StarCatalogue.updateDump(dumpOf!, DateTime.now()) == null;
}

/// Opt-in system positions from Spansh's static nightly files. Only a
/// successful full import enables automatic rolling updates.
class StarCatalogue {
  StarCatalogue({
    VisitedSystems? systems,
    http.Client Function()? client,
    RateLimiter? limiter,
    DateTime Function()? clock,
  }) : _systems = systems ?? VisitedSystems.instance,
       _client = client ?? CatalogueClient.new,
       _limiter = limiter ?? _downloadLimiter,
       _clock = clock ?? DateTime.now;

  static final StarCatalogue instance = StarCatalogue();
  static const _host = 'downloads.spansh.co.uk';
  static final fullDump = Uri.https(_host, '/systems.json.gz');
  static const Duration updateEvery = Duration(days: 1);

  /// Use the smallest rolling file containing the missing interval. Allow
  /// for generation time: Last-Modified can be hours past the last record.
  /// Never silently substitute the full download after a long absence.
  static Uri? updateDump(DateTime previous, DateTime now) {
    final end = now.toUtc().add(const Duration(hours: 12));
    final gap = end.difference(previous);
    bool withinMonths(int months) => !previous.isBefore(
      DateTime.utc(
        end.year,
        end.month - months,
        end.day,
        end.hour,
        end.minute,
        end.second,
      ),
    );
    final window = switch (gap) {
      <= const Duration(days: 1) => '1day',
      <= const Duration(days: 7) => '1week',
      <= const Duration(days: 14) => '2weeks',
      _ when withinMonths(1) => '1month',
      _ when withinMonths(6) => '6months',
      _ => null,
    };
    return window == null ? null : Uri.https(_host, '/systems_$window.json.gz');
  }

  final VisitedSystems _systems;
  final DateTime Function() _clock;
  final http.Client Function() _client;
  final RateLimiter _limiter;
  final state = ValueNotifier(const StarCatalogueState());

  http.Client? _http;
  bool _cancelled = false;
  bool _pausing = false;
  CatalogueResume? _saved;
  bool _legacyCatalogue = false;
  DateTime? _lastChecked;

  /// Load only the metadata. Existing EDSM rows remain available offline
  /// without authorizing any Spansh downloads.
  Future<void> load() async {
    if (state.value.task != StarCatalogueTask.idle) return;
    await _reload();
  }

  Future<void> _reload({String? error}) async {
    final before = state.value;
    if (_systems.databaseFile.existsSync()) {
      try {
        final path = await _systems.openPath();
        final meta = await Isolate.run(() => _readDumpState(path));
        if (state.value != before) return;
        _legacyCatalogue = meta.legacy;
        _lastChecked = meta.checkedAt;
        _saved = meta.resume;
        final meter = meta.resume == null
            ? null
            : _meter(meta.resume!.total, meta.resume);
        state.value = StarCatalogueState(
          systems: meta.systems,
          dumpOf: meta.dumpOf,
          paused: meter != null,
          progress: meter?.progress,
          stats: meter?.sample(Duration.zero),
          error: error,
        );
        return;
      } on Object catch (e) {
        debugPrint('E.D.N.A. stars: the catalogue cannot be read: $e');
      }
    }
    if (state.value != before) return;
    _legacyCatalogue = false;
    _lastChecked = null;
    _saved = null;
    state.value = StarCatalogueState(error: error);
  }

  /// The [limit] systems nearest to [center] within [radius] ly, nearest
  /// first. A null result allows the existing EDSM nearby lookup.
  Future<List<GalaxySystem>?> around(
    final GalaxySystem center, {
    final double radius = 100,
    final int limit = 400,
  }) async {
    if (!state.value.installed && !_legacyCatalogue) return null;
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

  /// Only the Download button requests the full file.
  Future<void> install() => _saved == null ? _run(fullDump) : resume();

  /// Resume only on explicit request, even if an automatic update is due.
  Future<void> resume() async {
    final saved = _saved;
    if (saved == null) return;
    final url = Uri.https(_host, saved.path);
    await _run(
      url,
      since: url == fullDump ? null : state.value.dumpOf,
      saved: saved,
    );
  }

  Future<void> updateIfDue({bool force = false}) async {
    final previous = state.value.dumpOf;
    if (previous == null ||
        state.value.task != StarCatalogueTask.idle ||
        _saved != null) {
      return;
    }
    final now = _clock();
    if (!force && now.difference(_lastChecked ?? previous) < updateEvery) {
      return;
    }
    final url = updateDump(previous, now);
    if (url != null) await _run(url, since: previous);
  }

  void pause() {
    if (state.value.task == StarCatalogueTask.idle) return;
    _pausing = true;
    _cancelled = true;
    _closeDownload();
  }

  Future<void> cancel() async {
    _pausing = false;
    _cancelled = true;
    _closeDownload();
    if (state.value.task == StarCatalogueTask.idle && _saved != null) {
      _set(StarCatalogueTask.importing);
      await _reload(error: await _discardResume());
    }
  }

  Future<String?> _discardResume() async {
    try {
      await _systems.saveCatalogueResume(null);
      _saved = null;
      return null;
    } on Object catch (error) {
      return '$error';
    }
  }

  void _closeDownload() {
    _http?.close();
    _http = null;
  }

  Future<void> _run(Uri url, {DateTime? since, CatalogueResume? saved}) async {
    if (state.value.task != StarCatalogueTask.idle) return;
    _cancelled = false;
    _pausing = false;
    _set(
      since == null ? StarCatalogueTask.importing : StarCatalogueTask.updating,
      progress: state.value.progress,
      stats: state.value.stats,
    );
    String? error;
    try {
      ExternalAccess.check(url);
      await _systems.openPath();
      final checkedAt = _clock();
      if (since != null) await _systems.markCatalogueChecked(checkedAt);
      if (_cancelled) return;
      final client = _http = _client();
      final download = _Download(client, url, _limiter, () => _http == null);
      final response = await download.open(since, saved);
      if (response == null || _cancelled) return;
      final size = saved?.total ?? response.contentLength!;
      await _import(
        download.read(response, size, saved?.point.offset ?? 0),
        download.modified,
        size,
        checkedAt,
        path: url.path,
        etag: response.headers['etag'],
        saved: saved,
      );
    } on Object catch (e) {
      if (!_cancelled) {
        error = e is _DumpChanged
            ? await _discardResume() ??
                  tr(
                    'The Spansh file has changed or cannot be resumed. Start a new download.',
                  )
            : '$e';
        debugPrint('E.D.N.A. stars: $error');
      }
    } finally {
      _closeDownload();
      if (_cancelled && !_pausing && _saved != null) {
        error = await _discardResume();
      }
      await _reload(error: error);
    }
  }

  void _set(StarCatalogueTask task, {double? progress, CatalogueStats? stats}) {
    final s = state.value;
    state.value = StarCatalogueState(
      systems: s.systems,
      dumpOf: s.dumpOf,
      task: task,
      progress: progress,
      stats: stats,
    );
  }

  /// Exercise the production pipeline without a network request.
  @visibleForTesting
  Future<void> importDump(File gz, {required DateTime dumpOf}) =>
      _import(gz.openRead(), dumpOf, gz.lengthSync(), dumpOf);

  static CatalogueMeter _meter(int size, CatalogueResume? saved) =>
      CatalogueMeter(
        size,
        offset: saved?.point.offset ?? 0,
        processed: saved?.processed ?? 0,
        added: saved?.added ?? 0,
      );

  Future<void> _import(
    Stream<List<int>> source,
    DateTime made,
    int size,
    DateTime checkedAt, {
    String? path,
    String? etag,
    CatalogueResume? saved,
  }) async {
    final meter = _meter(size, saved);
    final watch = Stopwatch()..start();
    var lastSave = Duration.zero;
    CatalogueResume? pending;
    Future<void> save() async {
      final checkpoint = pending;
      if (checkpoint == null) return;
      await _systems.saveCatalogueResume(checkpoint);
      _saved = checkpoint;
      pending = null;
      lastSave = watch.elapsed;
    }

    Future<void> committed(GzipPoint point) async {
      if (path == null) return;
      pending = (
        path: path,
        modified: made,
        etag: etag,
        total: size,
        processed: meter.processed,
        added: meter.added,
        point: point,
      );
      if (_saved == null ||
          watch.elapsed - lastSave >= const Duration(minutes: 1)) {
        await save();
      }
    }

    var finishing = false;
    void publish() {
      if (_cancelled) return;
      _set(
        state.value.task,
        progress: meter.progress,
        stats: meter.sample(watch.elapsed, finishing: finishing),
      );
    }

    final timer = Timer.periodic(const Duration(seconds: 1), (_) => publish());
    var completed = false;
    try {
      await _systems.importCatalogue(
        (write) async {
          await _processCatalogue(
            source,
            write,
            meter,
            () => _cancelled,
            _closeDownload,
            saved?.point,
            committed,
          );
          finishing = true;
          publish();
        },
        made,
        checkedAt: checkedAt,
        cancelled: () => _cancelled,
      );
      completed = !_cancelled;
    } finally {
      timer.cancel();
      if (!completed && (!_cancelled || _pausing)) await save();
    }
  }

  /// Parse one record. Corrupt JSON must fail the import before marking
  /// the catalogue current. Ignore unpositioned and internal systems.
  static GalaxySystem? parseDumpLine(String row) {
    final text = row.trim();
    if (!text.startsWith('{')) return null;
    final data = jsonDecode(
      text.endsWith(',') ? text.substring(0, text.length - 1) : text,
    );
    if (data is! Map<String, dynamic>) return null;
    final system = GalaxySystem.fromSpansh(data);
    return system?.address == null ? null : system;
  }
}

({
  int systems,
  DateTime? dumpOf,
  DateTime? checkedAt,
  bool legacy,
  CatalogueResume? resume,
})
_readDumpState(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final row = db
        .select(
          'SELECT systems, dump_of, checked_at FROM spansh_catalogue WHERE id = 1',
        )
        .firstOrNull;
    final saved = db
        .select('SELECT * FROM spansh_resume WHERE id = 1')
        .firstOrNull;
    final legacy =
        row == null &&
        db
            .select(
              "SELECT 1 FROM sqlite_master WHERE type='table' AND name='edsm_catalogue'",
            )
            .isNotEmpty &&
        db.select('SELECT 1 FROM edsm_catalogue WHERE id = 1').isNotEmpty;
    return (
      systems: row?['systems'] as int? ?? 0,
      dumpOf: row == null ? null : DateTime.parse(row['dump_of'] as String),
      checkedAt: row == null
          ? null
          : DateTime.parse(row['checked_at'] as String),
      legacy: legacy,
      resume: saved == null
          ? null
          : (
              path: saved['path'] as String,
              modified: DateTime.parse(saved['modified'] as String),
              etag: saved['etag'] as String?,
              total: saved['total'] as int,
              processed: saved['processed'] as int,
              added: saved['added'] as int,
              point: (
                offset: saved['offset'] as int,
                bits: saved['bits'] as int,
                value: saved['value'] as int,
                crc: saved['crc'] as int,
                length: saved['length'] as int,
                window: saved['dictionary'] as Uint8List,
              ),
            ),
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
          name: systemName(row['address'] as int, row['name'] as String?),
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
