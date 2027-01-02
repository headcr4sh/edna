import 'dart:async' show StreamSubscription, TimeoutException, Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/edastro/edastro.dart' show edastroHost, edastroLimiter;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/rate_limiter.dart';
import 'package:edna/player_journal/journal_game.dart' show JournalGame;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;
import 'package:edna/version.dart' show ednaUserAgent, ednaVersion;
import 'package:flutter/foundation.dart'
    show ChangeNotifier, debugPrint, kDebugMode, visibleForTesting;
import 'package:http/http.dart' as http;

/// The journal events E.D.N.A. may hand to EDAstro, each with the only fields
/// that go along - the ones EDMC sends for the first three
/// (`plugins/edastro_core.py`), nothing about the commander. EDAstro names
/// the events it wants at `/api/accepting`; only those of this list it names
/// are sent.
const Map<String, List<String>> edastroEventFields = {
  'ScanOrganic': [
    'timestamp',
    'event',
    'ScanType',
    'Genus',
    'Genus_Localised',
    'Species',
    'Species_Localised',
    'Variant',
    'Variant_Localised',
    'SystemAddress',
    'Body',
  ],
  'CarrierStats': [
    'timestamp',
    'event',
    'Callsign',
    'Name',
    'CarrierID',
    'AllowNotorious',
    'PendingDecommission',
    'DockingAccess',
    'FuelLevel',
    'Crew',
  ],
  'CarrierJumpRequest': [
    'timestamp',
    'event',
    'SystemName',
    'SystemAddress',
    'CarrierID',
    'Body',
    'BodyID',
    'DepartureTime',
  ],
  // The station, never the state of the commander (`Wanted`, `ActiveFine`,
  // `Taxi`, `Multicrew`, ...).
  'Docked': [
    'timestamp',
    'event',
    'StationName',
    'StationType',
    'MarketID',
    'StarSystem',
    'SystemAddress',
    'DistFromStarLS',
    'LandingPads',
    'StationServices',
    'StationEconomies',
    'StationGovernment',
    'StationAllegiance',
    'StationFaction',
  ],
};

/// Sends EDAstro the journal events it collects - organisms scanned, fleet
/// carriers, dockings - if the player switched it on
/// (`EdnaAppSettings.edastroSendData`), the way EDMC and EDDiscovery do.
///
/// * Only the events of [edastroEventFields] EDAstro asks for at the moment
///   (`/api/accepting`, asked once an hour at most), with only those fields.
/// * Nothing of before the opt-in, nothing sent twice when the journal is
///   replayed (`EdnaAppSettings.edastroSentUntil`), nothing of a beta, of
///   the legacy game, or of an Operation or CQC (game 4.5).
/// * Batches of at most [batchSize], one a minute at most, through
///   `edastroLimiter`. What EDAstro refuses is dropped; what could not be
///   sent waits for the next try - after an hour if the address is wrong or
///   closed to E.D.N.A. (403, 404, a redirect), and later and later while
///   EDAstro fails or does not answer.
/// * Debug builds send to EDAstro's test address, `/api/journal.test`.
///
/// Runs where the journal is read only. See `doc/edastro.md`.
class EdastroUpload with ChangeNotifier implements JournalConsumer {
  EdastroUpload({
    final http.Client Function()? client,
    final EdnaAppSettings? settings,
    this.interval = const Duration(minutes: 1),
    final RateLimiter? limiter,
    final bool? test,
  }) : _client = (() => LoggingClient((client ?? http.Client.new)())),
       _settingsOverride = settings,
       _limiter = limiter ?? edastroLimiter,
       journalPath = (test ?? kDebugMode)
           ? '/api/journal.test'
           : '/api/journal';

  static final EdastroUpload instance = EdastroUpload();

  static const int batchSize = 50;

  /// At most this many events wait; the oldest go first.
  static const int maxQueued = 500;

  /// How long EDAstro is left alone after an answer which says that the
  /// address is wrong or closed to E.D.N.A. (403, 404, a redirect, ...).
  static const Duration blockedPause = Duration(hours: 1);

  /// How long the list of the events EDAstro asks for is believed.
  static const Duration acceptingTtl = Duration(hours: 1);

  /// Where the events go: the test address in debug builds.
  final String journalPath;
  final Duration interval;
  final http.Client Function() _client;
  final EdnaAppSettings? _settingsOverride;
  final RateLimiter _limiter;

  EdnaAppSettings get _settings => _settingsOverride ?? EdnaAppSettings();

  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  Timer? _timer;
  bool _sending = false;
  final List<Map<String, Object?>> _queue = [];

  final JournalGame _game = JournalGame();
  bool? _odyssey;

  Set<String>? _accepting;
  DateTime? _acceptingAt;

  /// How many events EDAstro took since the start, and the last problem.
  int sent = 0;
  String? error;
  DateTime? at;

  @visibleForTesting
  List<Map<String, Object?>> get queue => List.unmodifiable(_queue);

  @override
  String get checkpointName => 'edastro';

  @override
  Object? toCheckpoint() => {
    'game': _game.toJson(),
    'odyssey': ?_odyssey,
    'queue': _queue,
  };

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    _game.restore(saved['game']);
    _odyssey = saved['odyssey'] as bool?;
    // Switched off since: what waited is not sent any more.
    if (!_settings.edastroSendData) return;
    final until = _settings.edastroSentUntil;
    for (final e in (saved['queue'] as List).cast<Map<String, Object?>>()) {
      final at = DateTime.tryParse('${e['timestamp']}');
      if (until != null && (at == null || !at.isAfter(until))) continue;
      _queue.add(e);
    }
    if (_queue.isNotEmpty) {
      _timer ??= Timer(interval, () => unawaited(flush()));
    }
  }

  @override
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _subscription = source.commanderEvents().listen(
      onEvent,
      onDone: () => unawaited(flush()),
      onError: (final Object e) =>
          debugPrint('E.D.N.A. EDAstro: the journal cannot be followed: $e'),
    );
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    _queue.clear();
    _odyssey = null;
    _game.clear();
  }

  /// Takes one event of the journal; public for tests.
  void onEvent(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    final name = json['event'];
    _game.track(json);
    if (json['Odyssey'] is bool) _odyssey = json['Odyssey'] as bool;
    final fields = edastroEventFields[name];
    if (fields == null || !_settings.edastroSendData || !_game.isLive) return;
    final until = _settings.edastroSentUntil;
    if (until != null && !record.timestamp.isAfter(until)) return;
    _queue.add({
      for (final f in fields)
        if (json.containsKey(f)) f: json[f],
    });
    while (_queue.length > maxQueued) {
      _queue.removeAt(0);
    }
    _timer ??= Timer(interval, () => unawaited(flush()));
  }

  /// Sends what waits, a batch at a time.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _queue.isEmpty) return;
    if (!_settings.edastroSendData) {
      _queue.clear();
      return;
    }
    if (!ExternalAccess.allowed) {
      _timer = Timer(interval, () => unawaited(flush()));
      return;
    }
    _sending = true;
    final client = _client();
    try {
      final accepting = await _acceptedEvents(client);
      _queue.removeWhere((e) => !accepting.contains(e['event']));
      if (_queue.isEmpty) return;
      final batch = _queue.take(batchSize).toList();
      final outcome = await _post(client, batch);
      if (outcome != _Outcome.retry) {
        _queue.removeRange(0, batch.length);
        final newest = batch
            .map((e) => DateTime.tryParse('${e['timestamp']}'))
            .whereType<DateTime>()
            .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
        if (newest != null) _settings.edastroSentUntil = newest;
      }
      if (outcome == _Outcome.sent) {
        sent += batch.length;
        error = null;
      }
    } on Object catch (e) {
      // No answer in time: EDAstro may be busy - not asked again soon.
      if (e is TimeoutException) _limiter.failed();
      error = '$e';
      debugPrint('E.D.N.A. EDAstro: upload failed: $e');
    } finally {
      _sending = false;
      client.close();
      at = DateTime.now();
      notifyListeners();
      if (_queue.isNotEmpty) {
        _timer ??= Timer(interval, () => unawaited(flush()));
      }
    }
  }

  /// The events EDAstro asks for now, of those E.D.N.A. may send.
  Future<Set<String>> _acceptedEvents(final http.Client client) async {
    final at = _acceptingAt;
    if (_accepting case final known?
        when at != null && DateTime.now().difference(at) < acceptingTtl) {
      return known;
    }
    final uri = Uri.https(edastroHost, '/api/accepting');
    final response = await RateLimitedClient(client, _limiter)
        .get(uri, headers: {'User-Agent': ednaUserAgent})
        .timeout(const Duration(seconds: 20));
    final body = response.statusCode == 200 ? _json(response.body) : null;
    if (body is! List) {
      if (response.statusCode >= 500) _limiter.failed();
      throw http.ClientException(
        'EDAstro did not tell which events it accepts '
        '(${response.statusCode}).',
        uri,
      );
    }
    _acceptingAt = DateTime.now();
    return _accepting = {
      for (final e in body)
        if (edastroEventFields.containsKey(e)) e as String,
    };
  }

  Future<_Outcome> _post(
    final http.Client client,
    final List<Map<String, Object?>> batch,
  ) async {
    final uri = Uri.https(edastroHost, journalPath);
    final response = await RateLimitedClient(client, _limiter)
        .post(
          uri,
          headers: {
            'User-Agent': ednaUserAgent,
            'Content-Type': 'application/json',
          },
          body: jsonEncode([
            {
              'appName': 'E.D.N.A.',
              'appVersion': ednaVersion,
              'odyssey': ?_odyssey,
            },
            ...batch,
          ]),
        )
        .timeout(const Duration(seconds: 20));
    final status = response.statusCode;
    if (status >= 500 || status == 429) {
      if (status != 503 && status != 429) _limiter.failed();
      error = 'EDAstro answered $status';
      return _Outcome.retry;
    }
    // A redirect, or the address gone or closed to E.D.N.A.: nothing to do
    // with the events. They wait, and EDAstro is left alone for an hour.
    if (status != 200 &&
        const {301, 302, 307, 308, 401, 403, 404, 410}.contains(status)) {
      _limiter.failed(retryAfter: blockedPause);
      error = 'EDAstro answered $status';
      debugPrint('E.D.N.A. $error, not asked again for an hour');
      return _Outcome.retry;
    }
    final body = _json(response.body);
    final code = body is Map ? '${body['status']}' : null;
    // 200: at least one event taken; 401: none wanted, but nothing wrong.
    if (status == 200 && (code == '200' || code == '401')) {
      return _Outcome.sent;
    }
    error =
        'EDAstro refused ${batch.length} events: $status '
        '${body is Map ? body['message'] : ''}';
    debugPrint('E.D.N.A. $error');
    return _Outcome.refused;
  }

  static Object? _json(final String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }
}

enum _Outcome { sent, refused, retry }
