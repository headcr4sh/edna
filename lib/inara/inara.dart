import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonEncode;

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import '../app_settings.dart' show EdnaAppSettings;
import '../commander_match.dart';
import '../player_journal/journal_consumer.dart' show JournalConsumer;
import '../player_journal/player_journal.dart'
    show
        PlayerJournalCommanderEventRecord,
        PlayerJournalEventRecord,
        PlayerJournalEventRecordSource,
        PlayerJournalShutdownEventRecord;
import 'inara_api.dart' show InaraApi, InaraEvent, InaraReply, inaraLimiter;
import 'inara_cache.dart' show InaraCache;
import 'inara_journal.dart' show InaraJournal;
import 'inara_topics.dart' show InaraTopic;

export 'inara_journal.dart' show InaraJournal;

/// How often E.D.N.A. sends what it collected from the journal to Inara at
/// most, see `Inara._onEvent`.
///
/// Inara asks applications to batch and to leave the journal events lie for a
/// while instead of handing every one of them over on its own.
const Duration inaraUploadInterval = Duration(minutes: 1);

/// How many collected events make a batch on their own, without waiting for
/// [inaraUploadInterval] - what keeps a long session of jumps from building up.
const int inaraBatchSize = 50;

/// How old an event may be when it is sent: Inara asks for nothing older
/// than 30 days.
const Duration inaraMaxEventAge = Duration(days: 30);

/// The clock [inaraMaxEventAge] is measured with; tests set their own.
DateTime Function() inaraNow = DateTime.now;

/// What E.D.N.A. sends to inara.cz and what it learns from there.
///
/// Only the instance which reads the journal does this - the one in server mode,
/// the same one which logs the player into Frontier, see `FrontierAuth`. Clients
/// see none of it: neither the key of the player nor their events.
///
/// Whether anything leaves the machine at all is up to the player, see
/// `EdnaAppSettings.inaraSendData`; the key of Inara has to be configured
/// either way, see `EdnaAppSettings.inaraApiKey`.
///
/// ```dart
/// final inara = Inara();
/// inara.listenTo(eventSource); // sends what that source brings
/// ...
/// ListenableBuilder(
///   listenable: inara,
///   builder: (context, _) => Text(inara.profile ?? inara.profileError ?? ''),
/// )
/// ```
class Inara with ChangeNotifier implements JournalConsumer {
  static final Inara _instance = Inara._internal();

  factory Inara() => _instance;

  Inara._internal();

  final InaraCache _cache = InaraCache();

  /// What was collected from the journal but not sent yet.
  final List<InaraEvent> _pending = <InaraEvent>[];

  /// Being sent for the commander named with it: as good as not sent until
  /// Inara answered.
  ({String? name, String? fid, List<InaraEvent> events})? _underWay;

  /// What the journal becomes at Inara; follows every event, sent or not.
  InaraJournal _journal = InaraJournal();

  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  Timer? _timer;
  InaraApi? _api;

  /// The key `_api` was built with, so that a new key is noticed.
  String? _apiKey;

  String? _commanderName;
  String? _commanderFrontierId;
  bool _isSending = false;

  /// When the last batch went: the next one waits [inaraUploadInterval],
  /// however many events are waiting - when E.D.N.A. starts with a long
  /// session to catch up on, too.
  DateTime? _lastSent;
  bool get _recentlySent {
    final last = _lastSent;
    return last != null &&
        DateTime.now().difference(last) < inaraUploadInterval;
  }

  /// What Inara knows about the commander of this journal, `null` as long as
  /// nothing was asked or nothing is known, see [refreshProfile].
  String? profile;

  /// Why there is no [profile], phrased for players.
  String? profileError;

  /// Whether the key belongs to the commander of the journal. Nothing is sent
  /// to Inara unless it does, see [_flush].
  CommanderMatch commanderMatch = CommanderMatch.notConfigured;

  /// The commander of the journal, as far as known.
  String? get commanderName => _commanderName;

  /// The commander the account of the key names at Inara, if it names one.
  String? accountCommander;

  /// The key and commander [commanderMatch] was found for.
  ({String key, String name})? _checked;

  /// The check running for [_checked], which whoever needs its result waits
  /// for instead of asking again - or taking "checking" for an answer.
  Future<CommanderMatch>? _checking;

  /// Whether the key of Inara is configured on this instance.
  bool get isConfigured => EdnaAppSettings().inaraApiKey?.isNotEmpty == true;

  /// Whether the player lets E.D.N.A. hand their journal events to Inara.
  bool get uploadsEnabled => isConfigured && EdnaAppSettings().inaraSendData;

  @override
  String get checkpointName => 'inara';

  @override
  Object? toCheckpoint() => {
    'journal': _journal.toJson(),
    'name': ?_commanderName,
    'fid': ?_commanderFrontierId,
    'pending': [
      if (_underWay case final batch?
          when batch.name == _commanderName &&
              batch.fid == _commanderFrontierId)
        for (final e in batch.events) e.toJson(),
      for (final e in _pending) e.toJson(),
    ],
  };

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    _journal.restore(saved['journal']);
    _commanderName = saved['name'] as String?;
    _commanderFrontierId = saved['fid'] as String?;
    if (!uploadsEnabled) return;
    final until = EdnaAppSettings().inaraSentUntil;
    for (final e in (saved['pending'] as List).cast<Map<Object?, Object?>>()) {
      final event = InaraEvent(
        e['eventName']! as String,
        e['eventData'],
        timestamp: DateTime.parse(e['eventTimestamp']! as String),
      );
      if (_mayBeSent(event) &&
          (until == null || event.timestamp.isAfter(until))) {
        _pending.add(event);
      }
    }
    if (_pending.isNotEmpty) {
      _timer ??= Timer(inaraUploadInterval, () => unawaited(_flush()));
    }
  }

  /// Follows the journal of [source] and hands what Inara wants to know about
  /// it over in batches of at most one request per [inaraUploadInterval].
  @override
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    // Switched on before E.D.N.A. remembered what it sent: what the journal
    // replays now was sent before, only what happens from now on is new.
    final settings = EdnaAppSettings();
    if (uploadsEnabled && settings.inaraSentUntil == null) {
      settings.inaraSentUntil = DateTime.now();
    }
    _subscription = source.commanderEvents().listen(
      _onEvent,
      onDone: () => unawaited(_flush()),
      onError: (final Object error) => debugPrint(
        'E.D.N.A. Inara: the journal cannot be followed any longer: $error',
      ),
    );
  }

  /// Stops following the journal and drops whatever was not sent: it belongs to
  /// a journal this instance does not read any longer.
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    _pending.clear();
    _journal = InaraJournal();
    _lastSent = null;
    _commanderName = null;
    _commanderFrontierId = null;
    _checked = null;
  }

  /// Asks Inara whom the key belongs to, the answer being believed for
  /// `inaraCacheTtl`, see `InaraApi.query`, and whether that is the commander
  /// of the journal, see [commanderMatch].
  ///
  /// This is what the key of a player is checked with, so it is also what tells
  /// them when the key is missing, wrong or another commander's.
  Future<void> refreshProfile() async {
    _checked = null;
    final api = await _apiFromSettings();
    if (api == null) {
      _setMatch(CommanderMatch.notConfigured);
      return _profileFailed(
        'E.D.N.A. has no API key of Inara yet. Get one at inara.cz and enter '
        'it in the preferences of this instance.',
      );
    }
    await _verifyCommander(api);
  }

  /// Finds out whether the key of [api] belongs to the commander of the
  /// journal - once per key and commander, see [_checked].
  Future<CommanderMatch> _verifyCommander(final InaraApi api) {
    final name = _commanderName;
    final checked = _checked;
    if (checked != null &&
        checked.key == api.apiKey &&
        checked.name == (name ?? '')) {
      return _checking ?? Future.value(commanderMatch);
    }
    _checked = (key: api.apiKey, name: name ?? '');
    final checking = _askWhoseKey(api, name);
    _checking = checking;
    return checking.whenComplete(() {
      if (identical(_checking, checking)) _checking = null;
    });
  }

  Future<CommanderMatch> _askWhoseKey(
    final InaraApi api,
    final String? name,
  ) async {
    _setMatch(
      name == null ? CommanderMatch.noCommander : CommanderMatch.checking,
    );
    // Without a commander in the header and without a name to search for,
    // Inara answers with the profile of the account the key belongs to.
    final reply = await api.query(
      'getCommanderProfile',
      const <String, Object?>{},
      anonymous: true,
    );
    if (_checked?.key != api.apiKey || _checked?.name != (name ?? '')) {
      return commanderMatch;
    }
    if (reply == null) {
      // No answer at all: asked again later, when `inaraLimiter` lets it.
      _checked = null;
      _profileFailed(
        'Inara did not answer. Check the API key and the connection.',
      );
      return _setMatch(
        name == null ? CommanderMatch.noCommander : CommanderMatch.unavailable,
      );
    }
    final Object? data = reply.isOk ? reply.data : null;
    if (data is! Map<String, Object?>) {
      // Inara answered, and would answer the same again (the answer is kept,
      // see `InaraApi.query`): nothing is shared, nothing asked again.
      _profileFailed(reply.statusText ?? 'Inara has no profile to show.');
      return _setMatch(
        name == null ? CommanderMatch.noCommander : CommanderMatch.unverifiable,
      );
    }
    final account = data['commanderName'];
    accountCommander = account is String && account.isNotEmpty ? account : null;
    profile =
        '${data['userName'] ?? accountCommander ?? '<unknown>'}'
        '${accountCommander == null ? '' : ' (CMDR $accountCommander)'} - '
        '${data['inaraURL'] ?? 'no page at Inara'}';
    profileError = null;
    notifyListeners();
    return _setMatch(
      name == null
          ? CommanderMatch.noCommander
          : accountCommander == null
          ? CommanderMatch.unverifiable
          : sameCommander(accountCommander, name)
          ? CommanderMatch.match
          : CommanderMatch.mismatch,
    );
  }

  CommanderMatch _setMatch(final CommanderMatch match) {
    if (match != commanderMatch) {
      commanderMatch = match;
      notifyListeners();
    }
    return match;
  }

  void _profileFailed(final String reason) {
    profile = null;
    profileError = reason;
    notifyListeners();
  }

  void _onEvent(final PlayerJournalEventRecord record) {
    if (record is PlayerJournalCommanderEventRecord) {
      final other =
          record.name != _commanderName || record.fid != _commanderFrontierId;
      if (other) {
        // Another commander: what was collected and checked was the other's.
        _pending.clear();
        _checked = null;
        if (uploadsEnabled) {
          _setMatch(CommanderMatch.checking);
        }
      }
      final changed = other || _checked == null;
      _commanderName = record.name;
      // Frontier ids come as `F123456`, Inara takes that or the digits alone.
      _commanderFrontierId = record.fid;
      // Whose the key is matters only for what is sent: without uploads,
      // Inara is not asked - the player can still ask in the preferences.
      // With them, the player hears about a key of another commander as soon
      // as the journal names its commander, not only when something is sent.
      if (changed && uploadsEnabled) {
        unawaited(
          _apiFromSettings().then(
            (final api) => api == null ? null : _verifyCommander(api),
          ),
        );
      }
    }
    final events = _journal.eventsOf(record);
    if (!uploadsEnabled) {
      return;
    }
    // The journal may be read again from the start of the session, see
    // `SessionCheckpoints`: what Inara was handed before - or what happened before
    // the player switched sending on - is not sent again.
    final sentUntil = EdnaAppSettings().inaraSentUntil;
    if (sentUntil != null && !record.timestamp.isAfter(sentUntil)) {
      return;
    }
    for (final event in events) {
      if (!_mayBeSent(event)) continue;
      // Of what replaces all Inara knows of a kind, the newest is enough.
      if (_replaces(event) case final kind?) {
        _pending.removeWhere((final e) => _replaces(e) == kind);
      }
      _pending.add(event);
    }
    // A session which ends is reported at once, everything else waits for the
    // rest of the batch - and a full batch for the minute since the last.
    if (record is PlayerJournalShutdownEventRecord ||
        (_pending.length >= inaraBatchSize && !_recentlySent)) {
      unawaited(_flush());
      return;
    }
    _timer ??= Timer(inaraUploadInterval, () => unawaited(_flush()));
  }

  /// Whether the player lets [event] go, see `InaraTopic`. Asked again before
  /// it is sent: they may have changed their mind while it waited.
  bool _mayBeSent(final InaraEvent event) {
    final topic = InaraTopic.of(event.name);
    return uploadsEnabled &&
        topic != null &&
        !EdnaAppSettings().inaraTopicsOff.contains(topic);
  }

  /// The kind of state [event] sets as a whole, so that a newer one makes it
  /// superfluous; `null` for an event which adds to what Inara has, or sets
  /// only part of it.
  static String? _replaces(final InaraEvent event) => switch (event.name) {
    'setCommanderCredits' ||
    'setCommanderGameStatistics' ||
    'setCommanderInventoryCargo' ||
    'setCommanderInventoryMaterials' ||
    'setCommanderStorageModules' ||
    'resetCommanderInventory' ||
    'setCommanderInventory' => event.name,
    'setCommanderShipLoadout' || 'setCommanderRankPower' =>
      '${event.name} ${jsonEncode(switch (event.data) {
        final Map<Object?, Object?> data => data['shipGameID'] ?? data['powerName'],
        _ => null,
      })}',
    _ => null,
  };

  /// Sends what was collected. What Inara does not take is dropped rather than
  /// tried again - Inara asks applications not to push at it.
  Future<void> _flush() async {
    _timer?.cancel();
    _timer = null;
    if (_isSending || _pending.isEmpty) {
      return;
    }
    // Taken before the first pause: events arriving meanwhile start no second
    // flush, which would send the same events again.
    _isSending = true;
    try {
      await _sendBatch();
    } finally {
      _isSending = false;
    }
    if (_pending.isNotEmpty) {
      _timer ??= Timer(inaraUploadInterval, () => unawaited(_flush()));
    }
  }

  /// Sends the oldest [inaraBatchSize] events of [_pending], see [_flush].
  Future<void> _sendBatch() async {
    final api = await _apiFromSettings();
    if (api == null) {
      // The key is gone, so nothing of these events will ever be sent.
      _pending.clear();
      _setMatch(CommanderMatch.notConfigured);
      return;
    }
    // Inara is given a rest after a failure: the events wait for its end,
    // instead of being taken - and lost - batch by batch meanwhile.
    if (inaraLimiter.blockedUntil case final until?) {
      _timer ??= Timer(
        until.difference(DateTime.now()) + const Duration(seconds: 1),
        () => unawaited(_flush()),
      );
      return;
    }
    // Events go to the account of the key: only if that is the commander of
    // the journal, or Inara would mix two commanders up.
    if (_commanderName == null) {
      // The journal names its commander first thing; wait for it.
      _timer ??= Timer(inaraUploadInterval, () => unawaited(_flush()));
      return;
    }
    final match = await _verifyCommander(api);
    if (match == CommanderMatch.unavailable) {
      _timer ??= Timer(inaraUploadInterval, () => unawaited(_flush()));
      return;
    }
    if (!match.allowsSharing) {
      debugPrint(
        'E.D.N.A. Inara: the key is not the one of CMDR $_commanderName '
        '(${match.name}), ${_pending.length} events are not sent.',
      );
      _pending.clear();
      return;
    }
    api
      ..commanderName = _commanderName
      ..commanderFrontierId = _commanderFrontierId;
    final oldest = inaraNow().subtract(inaraMaxEventAge);
    _pending.removeWhere(
      (final e) => e.timestamp.isBefore(oldest) || !_mayBeSent(e),
    );
    if (_pending.isEmpty) return;
    final take = _pending.length < inaraBatchSize
        ? _pending.length
        : inaraBatchSize;
    final batch = _pending.sublist(0, take);
    _underWay = (
      name: _commanderName,
      fid: _commanderFrontierId,
      events: batch,
    );
    _pending.removeRange(0, take);
    _lastSent = DateTime.now();
    // `InaraApi.send` reports what went wrong itself: events which Inara did
    // not take are not tried again, Inara asks for that.
    final List<InaraReply> replies;
    try {
      replies = await api.send(batch);
    } finally {
      _underWay = null;
    }
    if (replies.isNotEmpty) {
      // Inara has them: never again, not even after a restart.
      EdnaAppSettings().inaraSentUntil = batch
          .map((final e) => e.timestamp)
          .reduce((final a, final b) => a.isAfter(b) ? a : b);
    }
  }

  /// The client of the key configured here, built again when that key changed.
  /// Asked again while it is built, the same build answers: a second one
  /// would read the cache before the first cleared it, and the first would
  /// lift a pause which began in between.
  Future<InaraApi?> _apiFromSettings() {
    final apiKey = EdnaAppSettings().inaraApiKey ?? '';
    if (_api != null && _apiKey == apiKey) return Future.value(_api);
    final building = _building;
    if (building != null && building.key == apiKey) return building.api;
    final api = _buildApi(apiKey);
    _building = (key: apiKey, api: api);
    return api.whenComplete(() {
      if (identical(_building?.api, api)) _building = null;
    });
  }

  ({String key, Future<InaraApi?> api})? _building;

  Future<InaraApi?> _buildApi(final String apiKey) async {
    final previousKey = _apiKey;
    _api?.close();
    _api = null;
    _apiKey = null;
    if (apiKey.isEmpty) {
      return null;
    }
    // Answers of another key are answers about another commander: they are
    // thrown away rather than shown to whoever configures a new one. What a run
    // fetched before is kept over a restart of E.D.N.A.
    if (previousKey != null) {
      await _cache.clear();
      // A pause after failures of the old key - an invalid one, say - is no
      // reason to keep the new one waiting.
      inaraLimiter.reset();
    }
    _apiKey = apiKey;
    _keepPauses();
    return _api = InaraApi(apiKey: apiKey, cache: _cache);
  }

  bool _keepingPauses = false;

  /// A pause Inara asked for - or which followed a failure - lasts over a
  /// restart of E.D.N.A., see `EdnaAppSettings.inaraPausedUntil`.
  void _keepPauses() {
    if (_keepingPauses) return;
    _keepingPauses = true;
    final settings = EdnaAppSettings();
    final until = settings.inaraPausedUntil;
    if (until != null) inaraLimiter.blockUntil(until);
    inaraLimiter.onBlocked = (final until) => settings.inaraPausedUntil = until;
  }
}
