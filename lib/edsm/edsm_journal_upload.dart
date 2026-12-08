import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/edsm/edsm_account.dart' show EdsmAccount;
import 'package:edna/commander_match.dart' show CommanderMatch;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueNotifier, debugPrint;
import 'package:edna/edsm/edsm_throttle.dart';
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
/// * Only events from after the opt-in, and none of a beta of the game.
/// * Only while EDSM confirmed that the key belongs to the commander of the
///   journal, see `EdsmAccount`; a key of another commander drops what was
///   collected.
/// * Not the events EDSM does not want: its discard list is fetched before
///   the first batch.
/// * Every event carries the state EDSM asks for (`_systemAddress`,
///   `_systemName`, `_systemCoordinates`, `_marketId`, `_stationName`,
///   `_shipId`), as it was when the event happened.
/// * In batches of at most [batchSize], at most every [interval]; a session
///   that ends is sent at once. What could not be sent is tried again, with a
///   growing pause, and is kept over a restart.
///
/// Runs where the journal is read only.
class EdsmJournalUpload with ChangeNotifier {
  EdsmJournalUpload({
    final http.Client Function()? client,
    this.host = 'www.edsm.net',
    final EdnaAppSettings? settings,
    final EdsmAccount? account,
    this.interval = const Duration(seconds: 30),
  }) : _client = (() => EdsmClient((client ?? http.Client.new)())),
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

  final http.Client Function() _client;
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

  final List<Map<String, dynamic>> _queue = [];

  /// The events EDSM does not want, `null` until known.
  Set<String>? _discard;

  // The state EDSM wants with every event.
  int? _systemAddress;
  String? _systemName;
  List<num>? _systemCoordinates;
  int? _marketId;
  String? _stationName;
  int? _shipId;
  String? _gameVersion;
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
  List<Map<String, dynamic>> get queue => List.unmodifiable(_queue);

  /// Follows the journal of [source].
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _queue.addAll([for (final s in _settings.edsmJournalQueue) ?_decode(s)]);
    _settings.addListener(_onSettings);
    // Left over from the last run: sent with the first round.
    if (_queue.isNotEmpty) {
      _timer = Timer(interval, () => unawaited(flush()));
    }
    _subscription = source.stream().listen(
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
    _gameVersion = _gameBuild = _commander = null;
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
    if (_isBeta) return;
    final mismatch = switch (_account.state) {
      CommanderMatch.mismatch || CommanderMatch.unverifiable => true,
      _ => false,
    };
    if (mismatch) return;
    _queue.add({
      ...json,
      '_systemAddress': ?_systemAddress,
      '_systemName': ?_systemName,
      '_systemCoordinates': ?_systemCoordinates,
      '_marketId': ?_marketId,
      '_stationName': ?_stationName,
      '_shipId': ?_shipId,
    });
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

  bool get _isBeta => _gameVersion?.toLowerCase().contains('beta') ?? false;

  /// Keeps the state EDSM wants with every event up to date.
  void _track(final Map<String, dynamic> json) {
    int? integer(final String key) =>
        json[key] is num ? (json[key] as num).toInt() : null;
    String? string(final String key) =>
        json[key] is String ? json[key] as String : null;
    switch (json['event']) {
      case 'Fileheader':
        _gameVersion = string('gameversion');
        _gameBuild = string('build');
      case 'LoadGame':
        _gameVersion = string('gameversion') ?? _gameVersion;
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

  /// Sends what is queued, as far as EDSM may get it now.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _queue.isEmpty || !_settings.edsmSendData) return;
    if (!ExternalAccess.allowed) return;
    final commander = _commander ?? _account.commander;
    final key = commander == null ? null : _account.apiKeyFor(commander);
    if (key == null) {
      if (_account.state == CommanderMatch.mismatch ||
          _account.state == CommanderMatch.unverifiable ||
          _account.state == CommanderMatch.notConfigured) {
        // Never theirs to send: drop it, as with Inara.
        _queue.clear();
        _persist();
        _setResult(EdsmUploadResult.notYours);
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
      _discard ??= await _fetchDiscard();
      final discard = _discard;
      if (discard == null) {
        _retryLater();
        return;
      }
      final take = _queue.length < batchSize ? _queue.length : batchSize;
      final batch = _queue.sublist(0, take);
      final wanted = [
        for (final e in batch)
          if (!discard.contains(e['event'])) e,
      ];
      if (wanted.isEmpty) {
        _queue.removeRange(0, take);
        _persist();
      } else {
        final ok = await _post(commander!, key, wanted);
        _lastSent = DateTime.now();
        if (ok == null) {
          _retryLater();
          return;
        }
        _queue.removeRange(0, take);
        _persist();
        if (ok) {
          _sent += wanted.length;
          _backoff = Duration.zero;
          _setResult(EdsmUploadResult.ok);
        } else {
          _setResult(EdsmUploadResult.notYours);
          unawaited(_account.recheck());
          _queue.clear();
          _persist();
          return;
        }
      }
    } finally {
      _sending = false;
    }
    if (_queue.isNotEmpty) {
      _timer ??= Timer(
        _queue.length >= batchSize ? batchGap : interval,
        () => unawaited(flush()),
      );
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
    final blocked = EdsmThrottle.instance.blockedUntil;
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

  Future<Set<String>?> _fetchDiscard() async {
    final client = _client();
    try {
      final response = await client
          .get(
            Uri.https(host, '/api-journal-v1/discard'),
            headers: {'User-Agent': 'E.D.N.A./$ednaVersion'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      return decoded is List ? {...decoded.whereType<String>()} : null;
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: no discard list: $error');
      return null;
    } finally {
      client.close();
    }
  }

  /// `true` if EDSM took the batch, `false` if the key is not the
  /// commander's, `null` if it should be tried again.
  Future<bool?> _post(
    final String commander,
    final String key,
    final List<Map<String, dynamic>> events,
  ) async {
    final client = _client();
    try {
      final response = await client
          .post(
            Uri.https(host, '/api-journal-v1'),
            headers: {'User-Agent': 'E.D.N.A./$ednaVersion'},
            body: {
              'commanderName': commander,
              'apiKey': key,
              'fromSoftware': 'E.D.N.A.',
              'fromSoftwareVersion': ednaVersion,
              'fromGameVersion': _gameVersion ?? '',
              'fromGameBuild': _gameBuild ?? '',
              'message': jsonEncode(events),
            },
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final msgnum = decoded is Map ? decoded['msgnum'] : null;
      // 100 OK; 203 is "Commander name/API Key not found".
      if (msgnum == 100) return true;
      if (msgnum == 203) return false;
      // Anything else (software or event not accepted): not worth retrying,
      // but logged.
      debugPrint('E.D.N.A. EDSM: journal not taken: ${response.body}');
      return true;
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: journal upload failed: $error');
      return null;
    } finally {
      client.close();
    }
  }

  void _persist() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _settings.edsmJournalQueue = [for (final e in _queue) jsonEncode(e)];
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
