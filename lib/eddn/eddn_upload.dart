import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/commander_match.dart' show commanderKey;
import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/eddn/eddn_messages.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;
import 'package:edna/version.dart' show ednaServiceVersion, ednaVersion;
import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueNotifier, debugPrint, kDebugMode, kProfileMode;
import 'package:edna/player_journal/journal_format.dart'
    show JournalFormat, journalFormatOf;
import 'package:http/http.dart' as http;

/// What became of the last attempt to send to EDDN.
enum EddnUploadResult {
  /// Nothing tried yet.
  none,

  /// EDDN took the message.
  ok,

  /// EDDN could not be reached; the messages are tried again.
  failed,

  /// EDDN refused a message (an outdated or invalid one): it was dropped.
  refused,
}

/// The state of the EDDN upload, for the preferences, the info panel and -
/// as the `eddnUpload` state section - for clients.
final class EddnUploadStatus {
  const EddnUploadStatus({
    this.enabled = false,
    this.queued = 0,
    this.sent = 0,
    this.refused = 0,
    this.result = EddnUploadResult.none,
    this.at,
    this.heldBack,
  });

  /// The game version whose data is held back, being newer than E.D.N.A.
  /// was checked against; `null` while nothing is.
  final String? heldBack;

  final bool enabled;
  final int queued;

  /// Messages EDDN took, and refused, since E.D.N.A. started.
  final int sent;
  final int refused;
  final EddnUploadResult result;
  final DateTime? at;

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'queued': queued,
    'sent': sent,
    'refused': refused,
    'result': result.name,
    'at': ?at?.toUtc().toIso8601String(),
    'heldBack': ?heldBack,
  };

  static EddnUploadStatus? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    int count(final String key) => json[key] is int ? json[key] as int : 0;
    return EddnUploadStatus(
      enabled: json['enabled'] == true,
      queued: count('queued'),
      sent: count('sent'),
      refused: count('refused'),
      result:
          EddnUploadResult.values.asNameMap()[json['result']] ??
          EddnUploadResult.none,
      at: DateTime.tryParse('${json['at']}'),
      heldBack: json['heldBack'] is String ? json['heldBack'] as String : null,
    );
  }
}

/// The upload status of the server, on clients: from the `eddnUpload` state
/// section; `null` while the server does not tell.
final ValueNotifier<EddnUploadStatus?> serverEddnUploadStatus =
    ValueNotifier<EddnUploadStatus?>(null);

/// Sends what the player finds to EDDN, if they opted in
/// (`EdnaAppSettings.eddnSendData`): systems, bodies, signals and stations
/// of the journal, markets, outfitting, shipyards and plotted routes of its
/// companion files, see [EddnMessageBuilder].
///
/// * Only events from after the opt-in and of the last [maxAge] - what the
///   start replays of the journal is old news - and none of a beta or of the
///   legacy game.
/// * EDDN needs no key: the uploader is told by a hash of the commander name,
///   never the name itself.
/// * One message per request, in order. What could not be sent is tried
///   again, with a growing pause, and is kept over a restart; what EDDN
///   refuses is dropped.
/// * Builds made for testing send to the test schemas (`.../test`), as EDDN
///   asks of software under development, see [isTestBuild].
///
/// Runs where the journal is read only.
class EddnUpload with ChangeNotifier implements JournalQueue {
  EddnUpload({
    final http.Client Function()? client,
    this.url = 'https://eddn.edcd.io:4430/upload/',
    final EdnaAppSettings? settings,
    this.interval = const Duration(seconds: 10),
    final bool? testSchemas,
  }) : _client = (() => LoggingClient((client ?? http.Client.new)())),
       _settingsOverride = settings,
       testSchemas = testSchemas ?? isTestBuild;

  static final EddnUpload instance = EddnUpload();

  /// At most this many messages wait; the oldest go first.
  static const int maxQueued = 500;

  /// Events older than this are not queued: EDDN is for what is current.
  static const Duration maxAge = Duration(minutes: 5);

  /// Messages older than this when their turn comes are dropped rather than
  /// sent: what waited over a restart or a long outage is old news.
  static const Duration maxDelay = Duration(hours: 1);

  /// How long to wait after an answer which says that the address itself is
  /// wrong or closed to E.D.N.A. (403, 404, a redirect, ...): the messages
  /// stay, but EDDN is not asked again soon.
  static const Duration blockedPause = Duration(hours: 1);

  /// Whether this build is one for testing: a debug or profile build, one
  /// without a version (`ednaVersion`), or one built with
  /// `--dart-define=EDNA_EDDN_TEST=true`.
  static const bool isTestBuild =
      kDebugMode ||
      kProfileMode ||
      ednaVersion == 'undefined' ||
      bool.fromEnvironment('EDNA_EDDN_TEST');

  /// The `softwareVersion` of the header.
  static const String softwareVersion = ednaServiceVersion;

  final http.Client Function() _client;
  final String url;
  final Duration interval;
  final EdnaAppSettings? _settingsOverride;

  /// Whether the test schemas are used instead of the live ones.
  final bool testSchemas;

  EdnaAppSettings get _settings => _settingsOverride ?? EdnaAppSettings();

  final EddnMessageBuilder _builder = EddnMessageBuilder();
  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  Timer? _timer;
  bool _sending = false;
  Duration _backoff = Duration.zero;

  /// Complete EDDN messages (with `$schemaRef` and `header`).
  final List<Map<String, dynamic>> _queue = [];

  int _sent = 0;
  int _refused = 0;
  EddnUploadResult _result = EddnUploadResult.none;
  DateTime? _at;

  /// The game version whose messages are held back, see [onEvent]; told
  /// once in the log.
  String? _heldBackVersion;

  /// Schemas EDDN refused, each told once in the log.
  final Set<String> _refusedSchemas = {};

  EddnUploadStatus get status => EddnUploadStatus(
    enabled: _settings.eddnSendData,
    queued: _queue.length,
    sent: _sent,
    refused: _refused,
    result: _result,
    at: _at,
    heldBack: _heldBackVersion,
  );

  bool get isRunning => _subscription != null;

  /// The messages waiting, for tests.
  List<Map<String, dynamic>> get queue => List.unmodifiable(_queue);

  @override
  String get checkpointName => 'eddn';

  /// The queue has a place of its own, see [_persist].
  @override
  Object? toCheckpoint() => {
    'builder': _builder.toJson(),
    'replayedSignals': _replayedSignals,
  };

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    _builder.restore(saved['builder']);
    _replayedSignals = saved['replayedSignals'] as bool;
  }

  @override
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _queue.addAll([for (final s in _settings.eddnQueue) ?_decode(s)]);
    _settings.addListener(_onSettings);
    if (_queue.isNotEmpty) {
      _timer = Timer(interval, () => unawaited(flush()));
    }
    _subscription = source.commanderEvents().listen(
      onEvent,
      onDone: () => unawaited(flush()),
      onError: (final Object error) =>
          debugPrint('E.D.N.A. EDDN: the journal cannot be followed: $error'),
    );
  }

  void stop() {
    if (_persistTimer != null) _persist();
    _subscription?.cancel();
    _subscription = null;
    _settings.removeListener(_onSettings);
    _timer?.cancel();
    _timer = null;
    _queue.clear();
    _builder.clear();
    _replayedSignals = false;
  }

  void _onSettings() {
    if (!_settings.eddnSendData && _queue.isNotEmpty) {
      _queue.clear();
      _persist();
    }
    notifyListeners();
  }

  /// Whether the run of signals waiting in the builder has replayed ones.
  bool _replayedSignals = false;

  /// Takes one event of the journal; public for tests.
  void onEvent(final PlayerJournalEventRecord record) {
    final signal = record.rawJson['event'] == 'FSSSignalDiscovered';
    var messages = _builder.apply(record.rawJson, companion: record.companion);
    // Signals are sent with the event after them, which may be live while
    // they were replayed: such a run was sent before, or is too old.
    if (_replayedSignals && !signal) {
      messages = [
        for (final m in messages)
          if (m.schema != EddnSchema.fssSignalDiscovered) m,
      ];
    }
    _replayedSignals = signal && (_replayedSignals || record.replayed);
    if (messages.isEmpty || !_settings.eddnSendData) return;
    // What was played before E.D.N.A. started was sent then, or is too old
    // for EDDN now; what is left of it waits in the saved queue.
    if (record.replayed) return;
    final since = _settings.eddnSendDataSince;
    if (since != null && record.timestamp.isBefore(since)) return;
    if (DateTime.now().difference(record.timestamp) > maxAge) return;
    if (_builder.isBeta || _builder.isLegacy || _builder.isIsolated) return;
    final version = _builder.gameVersion;
    // A game newer than E.D.N.A. was checked against may write fields it
    // does not know to remove - personal ones among them. No data is better
    // than bad data: nothing is sent until E.D.N.A. knows the version.
    if (_heldBackVersion != null &&
        journalFormatOf(version) != JournalFormat.newer) {
      _heldBackVersion = null;
      notifyListeners();
    }
    if (journalFormatOf(version) == JournalFormat.newer) {
      if (_heldBackVersion != version) {
        _heldBackVersion = version;
        notifyListeners();
        debugPrint(
          'E.D.N.A. EDDN: game $version is newer than E.D.N.A. was checked '
          'against; nothing is sent to EDDN until it is.',
        );
      }
      return;
    }
    final commander = _builder.commander;
    // EDDN wants to know the game and the uploader.
    if (version == null || commander == null) return;
    for (final m in messages) {
      _queue.add({
        r'$schemaRef': testSchemas ? '${m.schema}/test' : m.schema,
        'header': {
          'uploaderID': uploaderId(commander),
          'softwareName': 'E.D.N.A.',
          'softwareVersion': softwareVersion,
          'gameversion': version,
          'gamebuild': _builder.gameBuild ?? '',
        },
        'message': m.message,
      });
    }
    while (_queue.length > maxQueued) {
      _queue.removeAt(0);
    }
    _persistSoon();
    notifyListeners();
    _timer ??= Timer(_backoff, () => unawaited(flush()));
  }

  /// The uploader id of [commander]: a hash, the same for the same commander,
  /// which does not give the name away.
  static String uploaderId(final String commander) => sha256
      .convert(utf8.encode('edna:${commanderKey(commander)}'))
      .toString()
      .substring(0, 32);

  /// Sends what is queued, one message after the other.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _queue.isEmpty || !_settings.eddnSendData) return;
    if (!ExternalAccess.allowed) {
      // Not yet - the mode of this instance may not be known: looked at
      // again later, not only with the next event.
      _timer = Timer(const Duration(minutes: 1), () => unawaited(flush()));
      return;
    }
    _sending = true;
    if (_persistTimer != null) _persist();
    try {
      while (_queue.isNotEmpty && _settings.eddnSendData) {
        final message = _queue.first;
        if (_stale(message)) {
          _queue.removeAt(0);
          continue;
        }
        switch (await _post(message)) {
          case _Outcome.retry:
            _retryLater();
            return;
          case _Outcome.blocked:
            _retryLater(pause: blockedPause);
            return;
          case _Outcome.sent:
            _remove(message);
            _sent++;
            _backoff = Duration.zero;
            _setResult(EddnUploadResult.ok);
          case _Outcome.refused:
            _remove(message);
            _refused++;
            _setResult(EddnUploadResult.refused);
        }
      }
      _persist();
    } finally {
      _sending = false;
    }
  }

  /// Takes [message] out of the queue - by itself, not by its place: while
  /// it was sent, the queue may have been emptied or lost its oldest.
  void _remove(final Map<String, dynamic> message) =>
      _queue.removeWhere((final m) => identical(m, message));

  /// Whether [message] is older than [maxDelay], by the time of its event.
  static bool _stale(final Map<String, dynamic> message) {
    final body = message['message'];
    final at = DateTime.tryParse(body is Map ? '${body['timestamp']}' : '');
    return at == null || DateTime.now().difference(at) > maxDelay;
  }

  void _retryLater({final Duration? pause}) {
    _persist();
    _backoff =
        pause ??
        (_backoff == Duration.zero
            // EDDN asks for a minute at least before a message is retried.
            ? const Duration(minutes: 1)
            : _backoff * 2 > const Duration(minutes: 15)
            ? const Duration(minutes: 15)
            : _backoff * 2);
    _setResult(EddnUploadResult.failed);
    // An event while the message was sent may have set a timer of its own,
    // with the pause before this one: it would cut this one short.
    _timer?.cancel();
    _timer = Timer(_backoff, () => unawaited(flush()));
  }

  void _setResult(final EddnUploadResult result) {
    _result = result;
    _at = DateTime.now();
    notifyListeners();
  }

  /// What became of [message], see [_Outcome].
  Future<_Outcome> _post(final Map<String, dynamic> message) async {
    final client = _client();
    try {
      final response = await client
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'E.D.N.A./$softwareVersion',
            },
            body: jsonEncode(message),
          )
          .timeout(const Duration(seconds: 30));
      final status = response.statusCode;
      if (status == 200) return _Outcome.sent;
      if (status == 408 || status == 429 || status >= 500) {
        return _Outcome.retry;
      }
      final schema = '${message[r'$schemaRef']}';
      final body = response.body.length > 300
          ? response.body.substring(0, 300)
          : response.body;
      // 400 (invalid), 413 (too large), 426 (outdated schema): this message
      // will not do, however often it is sent. Told once per schema.
      if (status == 400 || status == 413 || status == 426) {
        if (_refusedSchemas.add('$schema $status')) {
          debugPrint('E.D.N.A. EDDN: $schema refused ($status): $body');
        }
        return _Outcome.refused;
      }
      // Anything else - 403, 404, a redirect - says nothing about the
      // message, but that EDDN is not where E.D.N.A. thinks or does not want
      // it now: keep the messages and leave EDDN alone for a while.
      if (_refusedSchemas.add('blocked $status')) {
        debugPrint(
          'E.D.N.A. EDDN: answered $status, pausing for '
          '${blockedPause.inMinutes} min: $body',
        );
      }
      return _Outcome.blocked;
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDDN: upload failed: $error');
      return _Outcome.retry;
    } finally {
      client.close();
    }
  }

  Future<void> _persist() {
    _persistTimer?.cancel();
    _persistTimer = null;
    return _persisted = _settings.saveEddnQueue([
      for (final m in _queue) jsonEncode(m),
    ])..ignore();
  }

  @override
  Future<void> saveQueue() async {
    if (_persistTimer == null) {
      try {
        return await _persisted;
      } on Object {
        // Once more.
      }
    }
    await _persist();
  }

  /// The last [_persist].
  Future<void> _persisted = Future.value();

  Timer? _persistTimer;
  void _persistSoon() => _persistTimer ??= Timer(persistDelay, _persist);

  static const Duration persistDelay = Duration(seconds: 2);

  static Map<String, dynamic>? _decode(final String s) {
    try {
      final d = jsonDecode(s);
      return d is Map<String, dynamic> ? d : null;
    } on FormatException {
      return null;
    }
  }
}

/// What became of a message sent to EDDN.
enum _Outcome {
  /// Taken.
  sent,

  /// Refused for what it is: not worth sending again.
  refused,

  /// Not taken now, for a reason of the moment: tried again soon.
  retry,

  /// Not taken, for a reason of the address or of E.D.N.A. itself: tried
  /// again after [EddnUpload.blockedPause].
  blocked,
}
