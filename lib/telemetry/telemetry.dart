import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonEncode, utf8;
import 'dart:io' show File, Platform, gzip;

import 'package:edna/debug/app_log.dart' show log;
import 'package:edna/debug/log_store.dart';
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/l10n/tr.dart' show TrLocale, tr;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/rate_limiter.dart' show RateLimiter, RateLimited;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/player_journal/game_process.dart' show inFlatpak;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart';
import 'package:flutter/foundation.dart'
    show ChangeNotifier, kDebugMode, kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;

/// The attributes of the `edna.info` metric: the state of E.D.N.A. and of
/// the game, see [telemetryState].
typedef TelemetryState = Map<String, Object?> Function();

/// Sends the log of E.D.N.A. and the state of it and of the game to an
/// OpenTelemetry endpoint of the player's - a collector, usually - over
/// OTLP/HTTP, encoded as JSON (see doc/opentelemetry.md).
///
/// Off by default; only a server instance sends, see `EdnaAppSettings`.
/// Where the preferences leave something open, the environment variables of
/// the OpenTelemetry SDKs fill it in: `OTEL_EXPORTER_OTLP_ENDPOINT`,
/// `OTEL_EXPORTER_OTLP_HEADERS`, `OTEL_SERVICE_NAME` and
/// `OTEL_RESOURCE_ATTRIBUTES`.
///
/// * Logs: every entry of the log (see [LogStore]) from the moment it is
///   switched on, in batches every [logInterval]. At most [maxQueued] wait;
///   beyond that the oldest are dropped.
/// * Metrics: `edna.info`, a gauge of 1 whose attributes tell the state,
///   every [metricInterval].
///
/// What the endpoint does not take for now (429, 502, 503, 504, no answer)
/// waits for a pause which doubles up to five minutes, or as long as its
/// `Retry-After` asks; what it refuses is dropped.
class Telemetry extends ChangeNotifier {
  Telemetry({final http.Client? client, final TelemetryState? state})
    : _client = client ?? http.Client(),
      _state = state ?? telemetryState;

  static final Telemetry instance = Telemetry();

  /// Where a collector listens for OTLP/HTTP, unless told otherwise.
  static const String defaultEndpoint = 'http://localhost:4318';

  static const int maxQueued = 2048;
  static const int maxBatch = 512;
  static Duration logInterval = const Duration(seconds: 5);
  static Duration metricInterval = const Duration(minutes: 1);

  final http.Client _client;
  final TelemetryState _state;
  final RateLimiter _limiter = RateLimiter(
    'OpenTelemetry',
    firstPause: const Duration(seconds: 5),
    maxPause: const Duration(minutes: 5),
  );

  bool _enabled = false;
  bool _logs = false;
  bool _metrics = false;
  Uri? _endpoint;
  Map<String, String> _headers = const {};
  final List<LogEntry> _queue = [];
  Timer? _logTimer;
  Timer? _metricTimer;
  bool _sendingLogs = false;

  /// The base address exports go to, `null` while off or if it is none.
  Uri? get endpoint => _enabled ? _endpoint : null;

  /// When the endpoint took an export last.
  DateTime? lastSent;

  /// Why the last export failed, `null` if it did not.
  String? error;

  /// Sends what [logs] and [metrics] allow to [endpoint] (`''` for the
  /// default) if [enabled], with [headers] (`key=value,...`); stops
  /// otherwise.
  void configure({
    required final bool enabled,
    required final String endpoint,
    required final String headers,
    required final bool logs,
    required final bool metrics,
  }) {
    final base = endpoint.isNotEmpty
        ? endpoint
        : HostEnvironment.variable('OTEL_EXPORTER_OTLP_ENDPOINT') ??
              defaultEndpoint;
    final url = isEndpoint(base) ? Uri.parse(base) : null;
    final on = enabled && !kIsWeb && url != null;
    final changed =
        on != _enabled ||
        url != _endpoint ||
        logs != _logs ||
        metrics != _metrics;
    _headers = parseHeaders(
      headers.isNotEmpty
          ? headers
          : HostEnvironment.variable('OTEL_EXPORTER_OTLP_HEADERS') ?? '',
    );
    if (!changed) return;
    _enabled = on;
    _endpoint = url;
    _logs = on && logs;
    _metrics = on && metrics;
    error = enabled && url == null
        ? tr('Not an http or https address: {url}', {'url': base})
        : null;
    _limiter.reset();

    LogStore.instance.tap = _logs ? _enqueue : null;
    if (!_logs) {
      _queue.clear();
      _logTimer?.cancel();
      _logTimer = null;
    }
    _metricTimer?.cancel();
    _metricTimer = null;
    if (_metrics) {
      unawaited(sendMetrics());
      _metricTimer = Timer.periodic(
        metricInterval,
        (_) => unawaited(sendMetrics()),
      );
    }
    notifyListeners();
  }

  /// Whether [endpoint] is an address to send to.
  static bool isEndpoint(final String endpoint) {
    final url = Uri.tryParse(endpoint);
    return url != null &&
        (url.scheme == 'http' || url.scheme == 'https') &&
        url.host.isNotEmpty;
  }

  /// The headers of [text] as `OTEL_EXPORTER_OTLP_HEADERS` has them:
  /// `key=value` pairs, separated by commas, values URL-encoded.
  static Map<String, String> parseHeaders(final String text) => {
    for (final pair in text.split(','))
      if (pair.indexOf('=') case final i when i > 0)
        pair.substring(0, i).trim(): _decode(pair.substring(i + 1).trim()),
  };

  /// [headers] as [parseHeaders] reads them.
  static String formatHeaders(final Map<String, String> headers) => [
    for (final e in headers.entries) '${e.key}=${Uri.encodeComponent(e.value)}',
  ].join(',');

  static String _decode(final String value) {
    try {
      return Uri.decodeComponent(value);
    } on ArgumentError {
      return value;
    }
  }

  void _enqueue(final LogEntry entry) {
    _queue.add(entry);
    if (_queue.length > maxQueued) {
      _queue.removeRange(0, _queue.length - maxQueued);
    }
    _logTimer ??= Timer(logInterval, () => unawaited(sendLogs()));
  }

  /// Sends a batch of the waiting log entries.
  @visibleForTesting
  Future<void> sendLogs() async {
    _logTimer = null;
    if (!_logs || _sendingLogs || _queue.isEmpty) return;
    _sendingLogs = true;
    final batch = _queue.take(maxBatch).toList();
    try {
      final done = await _send('logs', {
        'resourceLogs': [
          {
            'resource': _resource(),
            'scopeLogs': [
              {
                'scope': _scope,
                'logRecords': [for (final e in batch) logRecord(e)],
              },
            ],
          },
        ],
      });
      if (done) {
        _queue.removeRange(0, batch.length.clamp(0, _queue.length));
      }
    } finally {
      _sendingLogs = false;
    }
    if (_logs && _queue.isNotEmpty) {
      final wait = _limiter.blockedUntil?.difference(DateTime.now());
      _logTimer ??= Timer(
        wait ?? (_queue.length >= maxBatch ? Duration.zero : logInterval),
        () => unawaited(sendLogs()),
      );
    }
  }

  /// Sends `edna.info` once.
  @visibleForTesting
  Future<void> sendMetrics() async {
    if (!_metrics) return;
    final now = _nanos(DateTime.now());
    await _send('metrics', {
      'resourceMetrics': [
        {
          'resource': _resource(),
          'scopeMetrics': [
            {
              'scope': _scope,
              'metrics': [
                {
                  'name': 'edna.info',
                  'description':
                      'The state of E.D.N.A. and of Elite Dangerous; always '
                      '1, the state is in the attributes.',
                  'gauge': {
                    'dataPoints': [
                      {
                        'timeUnixNano': now,
                        'asInt': '1',
                        'attributes': attributes(_state()),
                      },
                    ],
                  },
                },
              ],
            },
          ],
        },
      ],
    });
  }

  /// Posts [body] to the path of [signal]; `true` if it is done with,
  /// taken or refused, `false` if it is to be sent again later.
  Future<bool> _send(final String signal, final Object body) async {
    final base = _endpoint;
    if (base == null) return true;
    final path = base.path.endsWith('/') ? base.path : '${base.path}/';
    final url = base.replace(path: '${path}v1/$signal');
    try {
      ExternalAccess.check(url);
      await _limiter.acquire();
      final response = await _client
          .post(
            url,
            headers: {
              ..._headers,
              'Content-Type': 'application/json',
              'Content-Encoding': 'gzip',
              'User-Agent': ednaUserAgent,
            },
            body: gzip.encode(utf8.encode(jsonEncode(body))),
          )
          .timeout(const Duration(seconds: 30));
      final status = response.statusCode;
      if (_limiter.observe(status, response.headers)) {
        _failed(url, 'HTTP $status');
        return false;
      }
      if (status >= 200 && status < 300) {
        lastSent = DateTime.now();
        if (error != null) log('Sending to $url again', name: 'Telemetry');
        error = null;
        notifyListeners();
        return true;
      }
      // Bad gateway, gateway timeout: worth trying again.
      if (status == 502 || status == 504) {
        _limiter.failed();
        _failed(url, 'HTTP $status');
        return false;
      }
      _failed(url, 'HTTP $status: ${LogEntry.cut(response.body, 200)}');
      return true;
    } on RateLimited {
      return false;
    } on Object catch (e) {
      _limiter.failed();
      _failed(url, '$e');
      return false;
    }
  }

  /// Logs the first failure of a row; the rest are only shown.
  void _failed(final Uri url, final String why) {
    if (error == null) {
      log('Could not send to $url: $why', name: 'Telemetry', level: 900);
    }
    error = why;
    notifyListeners();
  }

  static final Map<String, Object?> _scope = {
    'name': 'edna',
    'version': ednaServiceVersion,
  };

  /// Who sends: the resource of OpenTelemetry, with the attributes of its
  /// semantic conventions.
  Map<String, Object?> _resource() {
    final env = HostEnvironment.variable;
    String? instanceId;
    try {
      instanceId = EdnaTrust().identity.id;
    } on StateError {
      instanceId = null;
    }
    // Those of the environment win, as with the SDKs of OpenTelemetry.
    final fromEnv = parseHeaders(env('OTEL_RESOURCE_ATTRIBUTES') ?? '');
    return {
      'attributes': attributes({
        'service.version': ednaServiceVersion,
        'service.instance.id': instanceId,
        'host.name': HostEnvironment.hostname(),
        'host.arch': hostArch(),
        'os.type': osType(),
        'os.version': Platform.operatingSystemVersion,
        'telemetry.sdk.name': 'edna',
        'telemetry.sdk.language': 'dart',
        'telemetry.sdk.version': ednaServiceVersion,
        ...fromEnv,
        'service.name':
            env('OTEL_SERVICE_NAME') ?? fromEnv['service.name'] ?? 'edna',
      }),
    };
  }

  /// [entry] as an OTLP log record.
  static Map<String, Object?> logRecord(final LogEntry entry) => {
    'timeUnixNano': _nanos(entry.at),
    'observedTimeUnixNano': _nanos(entry.at),
    'severityNumber': switch (entry.level) {
      LogLevel.debug => 5,
      LogLevel.info => 9,
      LogLevel.warning => 13,
      LogLevel.error => 17,
    },
    'severityText': switch (entry.level) {
      LogLevel.debug => 'DEBUG',
      LogLevel.info => 'INFO',
      LogLevel.warning => 'WARN',
      LogLevel.error => 'ERROR',
    },
    'body': {'stringValue': entry.message},
    'attributes': attributes({
      'edna.log.stream': entry.stream.name,
      'edna.log.detail': entry.detail,
    }),
  };

  /// [values] as OTLP attributes; `null` values are left out.
  static List<Map<String, Object?>> attributes(
    final Map<String, Object?> values,
  ) => [
    for (final MapEntry(:key, :value) in values.entries)
      if (value != null)
        {
          'key': key,
          'value': switch (value) {
            final bool b => {'boolValue': b},
            final int i => {'intValue': '$i'},
            final double d => {'doubleValue': d},
            _ => {'stringValue': '$value'},
          },
        },
  ];

  static String _nanos(final DateTime at) =>
      '${at.microsecondsSinceEpoch * 1000}';

  @override
  void dispose() {
    if (LogStore.instance.tap == _enqueue) LogStore.instance.tap = null;
    _logTimer?.cancel();
    _metricTimer?.cancel();
    super.dispose();
  }
}

/// The attributes of `edna.info`: E.D.N.A. as it is installed and runs,
/// and the game as its journal tells - nothing about the commander.
Map<String, Object?> telemetryState() {
  final session = SessionStorage();
  final header = session.fileheader;
  final load = session.loadGame;
  return {
    'edna.version': ednaServiceVersion,
    'edna.commit': ednaCommit,
    'edna.build': ednaBuildNumber,
    'edna.installation.method': installationMethod(),
    'edna.language': TrLocale.language,
    'os.type': osType(),
    'os.version': Platform.operatingSystemVersion,
    // Not known before the journal is read.
    'elite_dangerous.running': session.isLoading ? null : session.isGameRunning,
    'elite_dangerous.version': header?.gameVersion,
    'elite_dangerous.build': header?.build,
    'elite_dangerous.language': header?.language,
    'elite_dangerous.odyssey': load?.odyssey,
    'elite_dangerous.horizons': load?.horizons,
    'elite_dangerous.game_mode': load?.gameMode,
  };
}

/// The operating system as the semantic conventions of OpenTelemetry name
/// it (`os.type`).
String osType() => Platform.isMacOS
    ? 'darwin'
    : Platform.isIOS || Platform.isAndroid
    ? 'linux'
    : Platform.operatingSystem;

/// The processor architecture as `host.arch` names it, `null` if unknown.
String? hostArch() {
  final arch = RegExp(r'_(\w+)"').firstMatch(Platform.version)?.group(1);
  return switch (arch) {
    'x64' => 'amd64',
    'arm64' => 'arm64',
    'arm' => 'arm32',
    'ia32' => 'x86',
    'riscv64' => 'riscv64',
    _ => arch,
  };
}

/// How E.D.N.A. was installed: `development` (a debug build), `flatpak`,
/// `deb`, `rpm`, `tarball` (Linux), `zip` (Windows), `app` (macOS), `apk`
/// (Android), `source` when built from the source by someone else than
/// the release pipeline.
String installationMethod() {
  if (kDebugMode) return 'development';
  if (Platform.isLinux) {
    if (inFlatpak()) return 'flatpak';
    if (Platform.resolvedExecutable.startsWith('/opt/edna/')) {
      return File('/var/lib/dpkg/info/edna.list').existsSync() ? 'deb' : 'rpm';
    }
  }
  if (ednaCommit == null) return 'source';
  return Platform.isLinux
      ? 'tarball'
      : Platform.isWindows
      ? 'zip'
      : Platform.isMacOS
      ? 'app'
      : Platform.isAndroid
      ? 'apk'
      : Platform.operatingSystem;
}
