import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import '../app_settings.dart' show EdnaAppSettings;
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
import 'inara_api.dart' show InaraApi, InaraEvent;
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

  /// What Inara knows about the commander of this journal, `null` as long as
  /// nothing was asked or nothing is known, see [refreshProfile].
  String? profile;

  /// Why there is no [profile], phrased for players.
  String? profileError;

  /// Whether the key of Inara is configured on this instance.
  bool get isConfigured => EdnaAppSettings().inaraApiKey?.isNotEmpty == true;

  /// Whether the player lets E.D.N.A. hand their journal events to Inara.
  bool get uploadsEnabled => isConfigured && EdnaAppSettings().inaraSendData;

  /// Follows the journal of [source] and hands what Inara wants to know about
  /// it over in batches of at most one request per [inaraUploadInterval].
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _subscription = source.stream().listen(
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
    _commanderName = null;
    _commanderFrontierId = null;
  }

  /// Asks Inara about the commander of this journal, the answer being believed
  /// for `inaraCacheTtl`, see `InaraApi.query`.
  ///
  /// This is what the key of a player is checked with, so it is also what tells
  /// them when the key is missing or wrong.
  Future<void> refreshProfile() async {
    final api = await _apiFromSettings();
    if (api == null) {
      return _profileFailed(
        'E.D.N.A. has no API key of Inara yet. Get one at inara.cz and enter '
        'it in the preferences of this instance.',
      );
    }
    api
      ..commanderName = _commanderName
      ..commanderFrontierId = _commanderFrontierId;
    // Without a commander from the journal Inara answers with the profile the
    // key of the player belongs to.
    final reply = await api.query(
      'getCommanderProfile',
      _commanderName == null
          ? const <String, Object?>{}
          : <String, Object?>{'searchName': _commanderName},
    );
    final Object? data = reply?.data;
    if (data is! Map<String, Object?>) {
      return _profileFailed(
        reply == null
            ? 'Inara did not answer. Check the API key and the connection.'
            : (reply.statusText ?? 'Inara has no profile to show.'),
      );
    }
    profile =
        '${data['userName'] ?? data['commanderName'] ?? '<unknown>'} - '
        '${data['inaraURL'] ?? 'no page at Inara'}';
    profileError = null;
    notifyListeners();
  }

  void _profileFailed(final String reason) {
    profile = null;
    profileError = reason;
    notifyListeners();
  }

  void _onEvent(final PlayerJournalEventRecord record) {
    if (record is PlayerJournalCommanderEventRecord) {
      _commanderName = record.name;
      // Frontier ids come as `F123456`, Inara takes that or the digits alone.
      _commanderFrontierId = record.fid;
    }
    if (!uploadsEnabled) {
      return;
    }
    final event = inaraEventOf(record);
    if (event != null) {
      _pending.add(event);
    }
    // A session which ends is reported at once, everything else waits for the
    // rest of the batch.
    if (record is PlayerJournalShutdownEventRecord ||
        _pending.length >= inaraBatchSize) {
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
    final api = await _apiFromSettings();
    if (api == null) {
      // The key is gone, so nothing of these events will ever be sent.
      _pending.clear();
      return;
    }
    api
      ..commanderName = _commanderName
      ..commanderFrontierId = _commanderFrontierId;
    final batch = List<InaraEvent>.of(_pending);
    _pending.clear();
    _isSending = true;
    try {
      // `InaraApi.send` reports what went wrong itself: events which Inara did
      // not take are not tried again, Inara asks for that.
      await api.send(batch);
    } finally {
      _isSending = false;
    }
    if (_pending.isNotEmpty) {
      _timer ??= Timer(inaraUploadInterval, () => unawaited(_flush()));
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
    }
    _apiKey = apiKey;
    return _api = InaraApi(apiKey: apiKey, cache: _cache);
  }
}
