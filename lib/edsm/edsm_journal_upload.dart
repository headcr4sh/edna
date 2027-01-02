import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/edsm/edsm_account.dart' show EdsmAccount;
import 'package:edna/commander_match.dart' show CommanderMatch, sameCommander;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/response_cache.dart' show isRefusal;
import 'package:edna/player_journal/journal_game.dart' show JournalGame;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;
import 'package:edna/version.dart' show ednaServiceVersion, ednaUserAgent;
import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueNotifier, debugPrint;
import 'package:edna/edsm/edsm_client.dart';
import 'package:http/http.dart' as http;

/// What became of the last attempt to send to EDSM.
enum EdsmUploadResult {
  /// Nothing tried yet.
  none,

  /// EDSM took the events.
  ok,

  /// EDSM could not be reached; the events are tried again.
  failed,

  /// The key is not the one of the commander of the journal: nothing is sent.
  notYours,
}

/// The state of the travel log upload, for the preferences, the info panel and
/// - as the `edsmUpload` state section - for clients. The key is never part
/// of it.
final class EdsmUploadStatus {
  const EdsmUploadStatus({
    this.enabled = false,
    this.queued = 0,
    this.sent = 0,
    this.result = EdsmUploadResult.none,
    this.at,
  });

  final bool enabled;

  /// Events waiting to be sent.
  final int queued;

  /// Events EDSM took since E.D.N.A. started.
  final int sent;

  final EdsmUploadResult result;

  /// When [result] came.
  final DateTime? at;

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'queued': queued,
    'sent': sent,
    'result': result.name,
    'at': ?at?.toUtc().toIso8601String(),
  };

  static EdsmUploadStatus? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    return EdsmUploadStatus(
      enabled: json['enabled'] == true,
      queued: json['queued'] is int ? json['queued'] as int : 0,
      sent: json['sent'] is int ? json['sent'] as int : 0,
      result:
          EdsmUploadResult.values.asNameMap()[json['result']] ??
          EdsmUploadResult.none,
      at: DateTime.tryParse('${json['at']}'),
    );
  }
}

/// The upload status of the server, on clients: from the `edsmUpload` state
/// section; `null` while the server does not tell.
final ValueNotifier<EdsmUploadStatus?> serverEdsmUploadStatus =
    ValueNotifier<EdsmUploadStatus?>(null);

/// Sends the journal to the EDSM travel log of the player
/// (`api-journal-v1`), if they opted in (`EdnaAppSettings.edsmSendData`).
///
/// * Only events from after the opt-in, none of a beta or of the legacy game
///   (before 4.0), none of an Operation or of CQC (game 4.5), and none EDSM got
///   - or refused - before: the journal may be read again from the start of
///   the session, what is not newer than [sentUntil] (or than what waited when it started) is
///   not taken again.
/// * Every event is kept with its commander and sent only with the key EDSM
///   confirmed is theirs, see `EdsmAccount`; events of a commander without
///   such a key are dropped, never sent with another key.
/// * Not the events EDSM does not want: its discard list is fetched before
///   the first batch and again after [discardMaxAge].
/// * EDSM answers for every event: what it refuses is logged and not tried
///   again, what could not be delivered at all is.
/// * Every event carries the state EDSM asks for (`_systemAddress`,
///   `_systemName`, `_systemCoordinates`, `_marketId`, `_stationName`,
///   `_shipId`), as it was when the event happened.
/// * In batches of at most [batchSize], at most every [interval]; a session
///   that ends is sent at once. What could not be sent is tried again, with a
///   growing pause, and is kept over a restart.
///
/// Runs where the journal is read only.
class EdsmJournalUpload with ChangeNotifier implements JournalQueue {
  EdsmJournalUpload({
    final http.Client Function()? client,
    this.host = 'www.edsm.net',
    final EdnaAppSettings? settings,
    final EdsmAccount? account,
    this.interval = const Duration(seconds: 30),
    final DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _client = (() => EdsmClient((client ?? http.Client.new)())),
       _settingsOverride = settings,
       _accountOverride = account;

  static final EdsmJournalUpload instance = EdsmJournalUpload();

  static const int batchSize = 50;

  /// The least time between two batches, when many wait.
  static const Duration batchGap = Duration(seconds: 10);

  DateTime? _lastSent;
  bool get _recentlySent {
    final last = _lastSent;
    return last != null && DateTime.now().difference(last) < batchGap;
  }

  /// At most this many events wait; the oldest go first.
  static const int maxQueued = 2000;

  /// How often EDSM may answer a batch with an error of its own (or with
  /// nothing E.D.N.A. understands) before the batch is dropped: asked again,
  /// it would answer the same, and the batch would hold up all after it.
  /// Batches which do not reach EDSM, or which its server fails (HTTP 5xx),
  /// wait for it however long.
  static const int maxUnclearAnswers = 5;
  int _unclearAnswers = 0;

  /// `null` - tried again later - for an answer which may be different next
  /// time, until it came [maxUnclearAnswers] times: then the batch is
  /// dropped.
  _Answer? _unclear(final int count, final String what) {
    if (++_unclearAnswers < maxUnclearAnswers) {
      debugPrint('E.D.N.A. EDSM: $what, tried again');
      return null;
    }
    _unclearAnswers = 0;
    debugPrint('E.D.N.A. EDSM: $what again: $count events dropped');
    return const _Taken(0, settled: false);
  }

  final http.Client Function() _client;
  final DateTime Function() _clock;
  final String host;
  final Duration interval;
  final EdnaAppSettings? _settingsOverride;
  final EdsmAccount? _accountOverride;

  EdnaAppSettings get _settings => _settingsOverride ?? EdnaAppSettings();
  EdsmAccount get _account => _accountOverride ?? EdsmAccount.instance;

  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  Timer? _timer;
  bool _sending = false;
  Duration _backoff = Duration.zero;

  /// The events waiting, each with its commander and the game that wrote it
  /// (`fromGameVersion`, `fromGameBuild`; `null` if saved before E.D.N.A.
  /// kept it: then the current one).
  final List<_Queued> _queue = [];

  /// The newest event EDSM got or refused: none up to it is sent again, not
  /// even after a restart. Kept with the queue.
  DateTime? get sentUntil => _sentUntil;
  DateTime? _sentUntil;

  /// Events up to this were handled before this run - sent, refused or
  /// waiting in the saved queue - and are not taken again when replayed.
  DateTime? _skipUntil;

  /// The events EDSM does not want, `null` until known.
  Set<String>? _discard;
  DateTime? _discardAt;

  /// How long the discard list is used before it is asked for again.
  static const Duration discardMaxAge = Duration(hours: 24);

  // The state EDSM wants with every event.
  int? _systemAddress;
  String? _systemName;
  List<num>? _systemCoordinates;
  int? _marketId;
  String? _stationName;
  int? _shipId;
  final JournalGame _game = JournalGame();
  String? _gameBuild;
  String? _commander;

  int _sent = 0;
  EdsmUploadResult _result = EdsmUploadResult.none;
  DateTime? _at;

  EdsmUploadStatus get status => EdsmUploadStatus(
    enabled: _settings.edsmSendData,
    queued: _queue.length,
    sent: _sent,
    result: _result,
    at: _at,
  );

  /// Whether this instance follows a journal.
  bool get isRunning => _subscription != null;

  /// The events waiting, for tests.
  List<Map<String, dynamic>> get queue => [for (final e in _queue) e.event];

  @override
  String get checkpointName => 'edsm';

  /// The queue has a place of its own, see [_persist].
  @override
  Object? toCheckpoint() => {
    'address': ?_systemAddress,
    'system': ?_systemName,
    'coordinates': ?_systemCoordinates,
    'market': ?_marketId,
    'station': ?_stationName,
    'ship': ?_shipId,
    'game': _game.toJson(),
    'build': ?_gameBuild,
    'commander': ?_commander,
  };

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    _systemAddress = saved['address'] as int?;
    _systemName = saved['system'] as String?;
    _systemCoordinates = (saved['coordinates'] as List?)?.cast();
    _marketId = saved['market'] as int?;
    _stationName = saved['station'] as String?;
    _shipId = saved['ship'] as int?;
    _game.restore(saved['game']);
    _gameBuild = saved['build'] as String?;
    _commander = saved['commander'] as String?;
  }

  /// Follows the journal of [source].
  @override
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _restore();
    _settings.addListener(_onSettings);
    // Left over from the last run: sent with the first round.
    if (_queue.isNotEmpty) {
      _timer = Timer(interval, () => unawaited(flush()));
    }
    _subscription = source.commanderEvents().listen(
      onEvent,
      onDone: () => unawaited(flush()),
      onError: (final Object error) =>
          debugPrint('E.D.N.A. EDSM: the journal cannot be followed: $error'),
    );
  }

  void stop() {
    // What is waiting to be saved is kept for the next start.
    if (_persistTimer != null) _persist();
    _subscription?.cancel();
    _subscription = null;
    _settings.removeListener(_onSettings);
    _timer?.cancel();
    _timer = null;
    _queue.clear();
    _systemAddress = _systemName = _systemCoordinates = null;
    _marketId = _stationName = _shipId = null;
    _gameBuild = _commander = null;
    _game.clear();
    _sentUntil = _skipUntil = null;
  }

  void _onSettings() {
    if (!_settings.edsmSendData && _queue.isNotEmpty) {
      // Switched off: what was collected is not sent any more.
      _queue.clear();
      _persist();
    }
    notifyListeners();
  }

  /// Takes one event of the journal; public for tests.
  void onEvent(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    _track(json);
    if (!_settings.edsmSendData) return;
    final since = _settings.edsmSendDataSince;
    if (since != null && record.timestamp.isBefore(since)) return;
    final skip = _skipUntil;
    if (skip != null && !record.timestamp.isAfter(skip)) return;
    if (!_game.isLive) return;
    final commander = _commander ?? _account.commander;
    // Whose it is cannot be told: it cannot be sent with anybody's key.
    if (commander == null) return;
    final mismatch = switch (_account.state) {
      CommanderMatch.mismatch || CommanderMatch.unverifiable => true,
      _ => false,
    };
    if (mismatch) return;
    _queue.add((
      commander: commander,
      version: _game.version,
      build: _gameBuild,
      event: {
        ...json,
        '_systemAddress': ?_systemAddress,
        '_systemName': ?_systemName,
        '_systemCoordinates': ?_systemCoordinates,
        '_marketId': ?_marketId,
        '_stationName': ?_stationName,
        '_shipId': ?_shipId,
      },
    ));
    while (_queue.length > maxQueued) {
      _queue.removeAt(0);
    }
    _persistSoon();
    notifyListeners();
    // A full batch goes soon, the rest with the next round - and while
    // EDSM is not answering, nothing goes before the pause is over.
    if (_backoff == Duration.zero &&
        (json['event'] == 'Shutdown' ||
            (_queue.length >= batchSize && !_recentlySent))) {
      unawaited(flush());
    } else {
      _timer ??= Timer(
        _backoff > Duration.zero
            ? _backoff
            : _queue.length >= batchSize
            ? batchGap
            : interval,
        () => unawaited(flush()),
      );
    }
  }

  /// Keeps the state EDSM wants with every event up to date.
  void _track(final Map<String, dynamic> json) {
    int? integer(final String key) =>
        json[key] is num ? (json[key] as num).toInt() : null;
    String? string(final String key) =>
        json[key] is String ? json[key] as String : null;
    if (_game.track(json)) {
      // Where the player was in one mode says nothing of the other.
      _systemAddress = _systemName = _systemCoordinates = null;
      _marketId = _stationName = null;
    }
    switch (json['event']) {
      case 'Fileheader':
        _gameBuild = string('build');
        // A new session: its commander is told next.
        _commander = null;
      case 'LoadGame':
        _gameBuild = string('build') ?? _gameBuild;
        _shipId = integer('ShipID') ?? _shipId;
        _commander = string('Commander') ?? _commander;
      case 'Commander':
        _commander = string('Name') ?? _commander;
      case 'Loadout' || 'ShipyardSwap' || 'ShipyardNew':
        _shipId = integer('ShipID') ?? integer('NewShipID') ?? _shipId;
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _systemAddress = integer('SystemAddress');
        _systemName = string('StarSystem');
        final pos = json['StarPos'];
        _systemCoordinates = pos is List && pos.length == 3
            ? [for (final c in pos) c as num]
            : null;
        if (json['Docked'] == true) {
          _marketId = integer('MarketID');
          _stationName = string('StationName');
        } else {
          _marketId = null;
          _stationName = null;
        }
      case 'Docked':
        _marketId = integer('MarketID');
        _stationName = string('StationName');
        _systemAddress = integer('SystemAddress') ?? _systemAddress;
        _systemName = string('StarSystem') ?? _systemName;
      case 'Undocked':
        _marketId = null;
        _stationName = null;
      case 'SupercruiseEntry':
        _marketId = null;
        _stationName = null;
    }
  }

  /// Sends what is queued, as far as EDSM may get it now: the oldest events
  /// of one commander, with that commander's key.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _queue.isEmpty || !_settings.edsmSendData) return;
    if (!ExternalAccess.allowed) {
      // Not yet - the mode of this instance may not be known: looked at
      // again later, not only with the next event.
      _timer = Timer(interval, () => unawaited(flush()));
      return;
    }
    final commander = _queue.first.commander;
    final key = _account.apiKeyFor(commander);
    if (key == null) {
      final current = _account.commander;
      final never =
          switch (_account.state) {
            CommanderMatch.mismatch ||
            CommanderMatch.unverifiable ||
            CommanderMatch.notConfigured => true,
            _ => false,
          } ||
          (current != null && !sameCommander(current, commander));
      if (never) {
        // No key of theirs: dropped, as with Inara - never sent with the key
        // of another commander.
        _drop(commander);
        _setResult(EdsmUploadResult.notYours);
        _scheduleNext();
        return;
      }
      // Not checked yet, or EDSM is away: later.
      _timer = Timer(interval, () => unawaited(flush()));
      return;
    }
    _sending = true;
    // Before sending is tried: what waits survives a restart however that
    // goes.
    if (_persistTimer != null) _persist();
    try {
      final discard = await _discardList();
      if (discard == null) {
        _retryLater();
        return;
      }
      // Emptied while the discard list was asked for: switched off.
      if (_queue.isEmpty) return;
      // A batch is of one commander and one game: EDSM is told which.
      final first = _queue.first;
      var take = 0;
      while (take < _queue.length &&
          take < batchSize &&
          _queue[take].commander == commander &&
          _queue[take].version == first.version &&
          _queue[take].build == first.build) {
        take++;
      }
      final batch = [for (final e in _queue.sublist(0, take)) e.event];
      // The queue may change while EDSM is asked - emptied, its oldest
      // dropped: what went is taken out of it by itself, not by place.
      final sent = Set<Map<String, dynamic>>.identity()..addAll(batch);
      final wanted = [
        for (final e in batch)
          if (!discard.contains(e['event'])) e,
      ];
      if (wanted.isNotEmpty) {
        final answer = await _post(
          commander,
          key,
          wanted,
          version: first.version ?? _game.version,
          build: first.build ?? _gameBuild,
        );
        _lastSent = DateTime.now();
        switch (answer) {
          case null:
            _retryLater();
            return;
          case _NotYours():
            _setResult(EdsmUploadResult.notYours);
            unawaited(_account.recheck());
            _drop(commander);
            _scheduleNext();
            return;
          case _Taken(:final count, :final settled):
            _sent += count;
            if (settled) {
              _unclearAnswers = 0;
              _backoff = Duration.zero;
              _setResult(EdsmUploadResult.ok);
            } else {
              // Dropped after the same unclear answer again and again: EDSM
              // may not want E.D.N.A. at all now. The pause goes on growing,
              // the next batch waits for it.
              _markSent(batch);
              _queue.removeWhere((final e) => sent.contains(e.event));
              _persist();
              _retryLater();
              return;
            }
        }
      }
      _queue.removeWhere((final e) => sent.contains(e.event));
      _markSent(batch);
      _persist();
    } finally {
      _sending = false;
    }
    _scheduleNext();
  }

  void _scheduleNext() {
    if (_queue.isEmpty) return;
    _timer ??= Timer(
      _queue.length >= batchSize ? batchGap : interval,
      () => unawaited(flush()),
    );
  }

  /// Drops what waits of [commander].
  void _drop(final String commander) {
    final before = _queue.length;
    _queue.removeWhere((final e) => e.commander == commander);
    debugPrint(
      'E.D.N.A. EDSM: ${before - _queue.length} events of CMDR $commander '
      'dropped: there is no key EDSM confirmed is theirs.',
    );
    _persist();
  }

  /// EDSM has [events] - or refused them: none of them is taken again.
  void _markSent(final List<Map<String, dynamic>> events) {
    for (final e in events) {
      final at = DateTime.tryParse('${e['timestamp']}');
      final until = _sentUntil;
      if (at != null && (until == null || at.isAfter(until))) _sentUntil = at;
    }
  }

  void _retryLater() {
    _backoff = _backoff == Duration.zero
        ? const Duration(seconds: 30)
        : _backoff * 2 > const Duration(minutes: 15)
        ? const Duration(minutes: 15)
        : _backoff * 2;
    _setResult(EdsmUploadResult.failed);
    // After a 429 EDSM says when it is fine again.
    final blocked = edsmLimiter.blockedUntil;
    final wait = blocked == null
        ? Duration.zero
        : blocked.difference(DateTime.now());
    _timer?.cancel();
    _timer = Timer(wait > _backoff ? wait : _backoff, () => unawaited(flush()));
  }

  void _setResult(final EdsmUploadResult result) {
    _result = result;
    _at = DateTime.now();
    notifyListeners();
  }

  /// The discard list, asked for again after [discardMaxAge]; while EDSM
  /// cannot tell, the old list is used and asked for again an hour later.
  Future<Set<String>?> _discardList() async {
    final at = _discardAt;
    final now = _clock();
    if (_discard != null && at != null && now.difference(at) < discardMaxAge) {
      return _discard;
    }
    final fresh = await _fetchDiscard();
    if (fresh != null) {
      _discard = fresh;
      _discardAt = now;
    } else if (_discard != null) {
      _discardAt = now.subtract(discardMaxAge - const Duration(hours: 1));
    }
    return _discard;
  }

  Future<Set<String>?> _fetchDiscard() async {
    final client = _client();
    try {
      final response = await client
          .get(
            Uri.https(host, '/api-journal-v1/discard'),
            headers: {'User-Agent': ednaUserAgent},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      return decoded is List ? {...decoded.whereType<String>()} : null;
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: no discard list: ${redactError(error)}');
      return null;
    } finally {
      client.close();
    }
  }

  /// What EDSM made of [events]; `null` if they should be tried again.
  ///
  /// `msgnum` of the answer, and of every event in its `events`: 1xx taken
  /// (101-104: known already), 5xx taken and kept by EDSM for later; 2xx
  /// refused as a whole (203: name and key do not belong together), 3xx and
  /// 4xx the event refused. Refusals - also HTTP 400 and 413 - are logged
  /// and not tried again; other HTTP errors, `429` and answers which cannot
  /// be read are tried again.
  Future<_Answer?> _post(
    final String commander,
    final String key,
    final List<Map<String, dynamic>> events, {
    final String? version,
    final String? build,
  }) async {
    final client = _client();
    try {
      final response = await client
          .post(
            Uri.https(host, '/api-journal-v1'),
            headers: {'User-Agent': ednaUserAgent},
            body: {
              'commanderName': commander,
              'apiKey': key,
              'fromSoftware': 'E.D.N.A.',
              'fromSoftwareVersion': ednaServiceVersion,
              'fromGameVersion': version ?? '',
              'fromGameBuild': build ?? '',
              'message': jsonEncode(events),
            },
          )
          .timeout(const Duration(seconds: 30));
      // 400 (invalid) and 413 (too large) refuse these events, however
      // often they are sent: dropped, like the refusals of EDSM below.
      if (response.statusCode == 400 || response.statusCode == 413) {
        debugPrint(
          'E.D.N.A. EDSM: ${events.length} events refused: HTTP '
          '${response.statusCode}',
        );
        return const _Taken(0);
      }
      // Refused otherwise (but for 408 and 429): sent again, it would be
      // refused again - believed when it keeps coming. 5xx: EDSM failing,
      // waited for.
      if (isRefusal(response.statusCode)) {
        return _unclear(
          events.length,
          'journal upload answered '
          'HTTP ${response.statusCode}',
        );
      }
      if (response.statusCode != 200) return null;
      final Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        return _unclear(events.length, 'journal answer is no JSON');
      }
      final msgnum = decoded is Map ? decoded['msgnum'] : null;
      if (msgnum is! int) {
        return _unclear(events.length, 'journal answer not understood');
      }
      if (msgnum == 203) return const _NotYours();
      switch (msgnum ~/ 100) {
        case 1 || 5:
          final results = (decoded as Map)['events'];
          if (results is! List) return _Taken(events.length);
          var taken = 0;
          for (var i = 0; i < events.length; i++) {
            final r = i < results.length ? results[i] : null;
            final code = r is Map ? r['msgnum'] : null;
            if (code is! int || code ~/ 100 == 1 || code ~/ 100 == 5) {
              taken++;
            } else {
              debugPrint(
                'E.D.N.A. EDSM: ${events[i]['event']} of '
                '${events[i]['timestamp']} refused: $code ${(r as Map)['msg']}',
              );
            }
          }
          return _Taken(taken);
        case 2:
          debugPrint(
            'E.D.N.A. EDSM: ${events.length} events refused: '
            '$msgnum ${(decoded as Map)['msg']}',
          );
          return const _Taken(0);
        default:
          return _unclear(
            events.length,
            'journal answer $msgnum ${(decoded as Map)['msg']}',
          );
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: journal upload failed: ${redactError(error)}');
      return null;
    } finally {
      client.close();
    }
  }

  /// Saves the queue - every event with its commander - and [sentUntil].
  Future<void> _persist() {
    _persistTimer?.cancel();
    _persistTimer = null;
    if (_sentUntil case final until?) _settings.edsmSentUntil = until;
    return _persisted = _settings.saveEdsmJournalQueue([
      for (final e in _queue)
        jsonEncode({
          'commander': e.commander,
          'version': ?e.version,
          'build': ?e.build,
          'event': e.event,
        }),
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

  /// Takes up what [_persist] saved. Events saved without their commander
  /// (before E.D.N.A. kept it) are dropped: whose they are is not known.
  void _restore() {
    _sentUntil = _settings.edsmSentUntil;
    for (final s in _settings.edsmJournalQueue) {
      final d = _decode(s);
      if (d == null) continue;
      final commander = d['commander'];
      final event = d['event'];
      if (commander is String && event is Map<String, dynamic>) {
        final version = d['version'];
        final build = d['build'];
        _queue.add((
          commander: commander,
          version: version is String ? version : null,
          build: build is String ? build : null,
          event: event,
        ));
      }
    }
    _skipUntil = _sentUntil;
    for (final e in _queue) {
      final at = DateTime.tryParse('${e.event['timestamp']}');
      final skip = _skipUntil;
      if (at != null && (skip == null || at.isAfter(skip))) _skipUntil = at;
    }
  }

  /// Saves the queue a moment later, once for a burst of events: saving it
  /// for each of them would write up to [maxQueued] events every time.
  Timer? _persistTimer;
  void _persistSoon() => _persistTimer ??= Timer(persistDelay, _persist);

  /// How long new events wait to be saved, see [_persistSoon].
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

typedef _Queued = ({
  String commander,
  String? version,
  String? build,
  Map<String, dynamic> event,
});

/// What EDSM made of a batch, see `EdsmJournalUpload._post`.
sealed class _Answer {
  const _Answer();
}

/// The key is not the one of the commander.
final class _NotYours extends _Answer {
  const _NotYours();
}

/// EDSM took [count] of the events, refused the others - or, not
/// [settled], gave the same unclear answer too often: the batch is dropped,
/// but the pause before the next one is kept.
final class _Taken extends _Answer {
  const _Taken(this.count, {this.settled = true});
  final int count;
  final bool settled;
}
