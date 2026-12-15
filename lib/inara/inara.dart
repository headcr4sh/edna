import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import '../app_settings.dart' show EdnaAppSettings;
import '../commander_match.dart';
import '../player_journal/player_journal.dart'
    show
        PlayerJournalCommanderEventRecord,
        PlayerJournalDockedEventRecord,
        PlayerJournalEventRecord,
        PlayerJournalEventRecordSource,
        PlayerJournalFSDJumpEventRecord,
        PlayerJournalLocationEventRecord,
        PlayerJournalRankEventRecord,
        PlayerJournalShutdownEventRecord,
        PlayerJournalStatisticsEventRecord;
import 'inara_api.dart' show InaraApi, InaraEvent, inaraLimiter;
import 'inara_cache.dart' show InaraCache;

/// How often E.D.N.A. sends what it collected from the journal to Inara at
/// most, see `Inara._onEvent`.
///
/// Inara asks applications to batch and to leave the journal events lie for a
/// while instead of handing every one of them over on its own.
const Duration inaraUploadInterval = Duration(minutes: 1);

/// How many collected events make a batch on their own, without waiting for
/// [inaraUploadInterval] - what keeps a long session of jumps from building up.
const int inaraBatchSize = 50;

/// What [record] becomes at Inara, `null` for the events E.D.N.A. does not
/// send it.
///
/// Only what E.D.N.A. reads out of the journal anyway is handed over: where the
/// commander is, where they jumped to, where they docked, how far they got and
/// what they achieved.
InaraEvent? inaraEventOf(final PlayerJournalEventRecord record) =>
    switch (record) {
      final PlayerJournalRankEventRecord rank => InaraEvent(
        'setCommanderRankPilot',
        <Map<String, Object?>>[
          for (final entry in <String, int>{
            'combat': rank.combat,
            'trade': rank.trade,
            'explore': rank.explore,
            'empire': rank.empire,
            'federation': rank.federation,
            'cqc': rank.cqc,
          }.entries)
            <String, Object?>{'rankName': entry.key, 'rankValue': entry.value},
        ],
        timestamp: rank.timestamp,
      ),
      final PlayerJournalFSDJumpEventRecord jump when jump.starsystem != null =>
        InaraEvent('addCommanderTravelFSDJump', <String, Object?>{
          'starsystemName': jump.starsystem,
          if (jump.starpos != null) 'starsystemCoords': jump.starpos,
          if (jump.jumpdist != null) 'jumpDistance': jump.jumpdist,
        }, timestamp: jump.timestamp),
      final PlayerJournalDockedEventRecord docked
          when docked.starsystem != null && docked.stationname != null =>
        InaraEvent('addCommanderTravelDock', <String, Object?>{
          'starsystemName': docked.starsystem,
          'stationName': docked.stationname,
          if (docked.marketid != null) 'marketID': docked.marketid,
        }, timestamp: docked.timestamp),
      final PlayerJournalLocationEventRecord location
          when location.starsystem != null =>
        InaraEvent('setCommanderTravelLocation', <String, Object?>{
          'starsystemName': location.starsystem,
          if (location.docked == true && location.stationname != null)
            'stationName': location.stationname,
          if (location.starpos != null) 'starsystemCoords': location.starpos,
          if (location.body != null) 'starsystemBodyName': location.body,
        }, timestamp: location.timestamp),
      // Inara takes the statistics exactly as the journal writes them, which is
      // what `rawJson` holds. They replace whatever Inara has, so the whole
      // block is sent, never parts of it.
      final PlayerJournalStatisticsEventRecord statistics => InaraEvent(
        'setCommanderGameStatistics',
        _statisticsOf(statistics),
        timestamp: statistics.timestamp,
      ),
      _ => null,
    };

/// The statistics of [statistics] as Inara takes them: what the journal wrote,
/// without the fields which say which event it was.
Map<String, Object?> _statisticsOf(
  final PlayerJournalStatisticsEventRecord statistics,
) {
  final data = <String, Object?>{...statistics.rawJson};
  data.remove('timestamp');
  data.remove('event');
  data.remove('eventid');
  return data;
}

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
class Inara with ChangeNotifier {
  static final Inara _instance = Inara._internal();

  factory Inara() => _instance;

  Inara._internal();

  final InaraCache _cache = InaraCache();

  /// What was collected from the journal but not sent yet.
  final List<InaraEvent> _pending = <InaraEvent>[];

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

  /// Follows the journal of [source] and hands what Inara wants to know about
  /// it over in batches of at most one request per [inaraUploadInterval].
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
      if (record.name != _commanderName) {
        // Another commander: what was collected and checked was the other's.
        _pending.clear();
        _checked = null;
        if (uploadsEnabled) {
          _setMatch(CommanderMatch.checking);
        }
      }
      final changed = record.name != _commanderName || _checked == null;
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
    if (!uploadsEnabled) {
      return;
    }
    // The journal is replayed from the start of the session whenever
    // E.D.N.A. starts: what Inara was handed before - or what happened before
    // the player switched sending on - is not sent again.
    final sentUntil = EdnaAppSettings().inaraSentUntil;
    if (sentUntil != null && !record.timestamp.isAfter(sentUntil)) {
      return;
    }
    final event = inaraEventOf(record);
    if (event != null) {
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
    final take = _pending.length < inaraBatchSize
        ? _pending.length
        : inaraBatchSize;
    final batch = _pending.sublist(0, take);
    _pending.removeRange(0, take);
    _lastSent = DateTime.now();
    // `InaraApi.send` reports what went wrong itself: events which Inara did
    // not take are not tried again, Inara asks for that.
    final replies = await api.send(batch);
    if (replies.isNotEmpty) {
      // Inara has them: never again, not even after a restart.
      EdnaAppSettings().inaraSentUntil = batch
          .map((final e) => e.timestamp)
          .reduce((final a, final b) => a.isAfter(b) ? a : b);
    }
  }

  /// The client of the key configured here, built again when that key changed.
  Future<InaraApi?> _apiFromSettings() async {
    final apiKey = EdnaAppSettings().inaraApiKey ?? '';
    if (_api != null && _apiKey == apiKey) {
      return _api;
    }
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
