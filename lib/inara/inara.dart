import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import '../app_settings.dart' show EdnaAppSettings;
import '../commander_match.dart';
import '../player_journal/journal_game.dart' show JournalGame;
import '../player_journal/player_journal.dart'
    show
        PlayerJournalCarrierJumpEventRecord,
        PlayerJournalCommanderEventRecord,
        PlayerJournalDockedEventRecord,
        PlayerJournalEventRecord,
        PlayerJournalEventRecordSource,
        PlayerJournalFSDJumpEventRecord,
        JournalFields,
        PlayerJournalFileheaderEventRecord,
        PlayerJournalLocationEventRecord,
        PlayerJournalProgressEventRecord,
        PlayerJournalPromotionEventRecord,
        PlayerJournalRankEventRecord,
        PlayerJournalShutdownEventRecord,
        PlayerJournalStatisticsEventRecord,
        PlayerJournalSupercruiseEntryEventRecord;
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

/// Turns the journal into Inara's events, one journal event after the
/// other: some need what came before (the ranks for their progress, the
/// station the player is known to be at).
///
/// Only what E.D.N.A. reads out of the journal anyway is handed over: where the
/// commander is, where they jumped to, where they docked, how far they got,
/// what they achieved and whom they befriended or unfriended - and only of the live galaxy: nothing of a beta, of the
/// legacy game (Inara takes live data only since Update 14), of an Operation
/// or of CQC. The events and their fields follow EDMarketConnector's Inara
/// plugin (`plugins/inara.py`).
final class InaraJournal {
  final JournalGame _game = JournalGame();

  /// The pilot ranks, as `Rank` and `Promotion` told them, by Inara's name.
  final Map<String, int> _ranks = {};

  /// The station Inara was last told the player is docked at: docking there
  /// again - the `Docked` after a docked `Location` or a `CarrierJump`, or
  /// after undocking without leaving - is no new visit.
  int? _dockedAt;

  /// The player's own ship: its type as the journal names it, in lower case
  /// (`anaconda`), and its id; `null` until `Loadout` told them.
  String? _shipType;
  int? _shipId;

  /// Whether the player travels in a taxi (Apex shuttle), and whether that is
  /// a dropship (Vertical frontline); `null` when not known.
  bool? _taxi;
  bool? _dropship;

  /// What [record] becomes at Inara, `null` for what is not sent.
  InaraEvent? eventOf(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    if (_game.track(json)) _dockedAt = null;
    _trackCraft(record.fields, json['event']);
    final event = json['event'] == 'Friends'
        ? _friend(record)
        : _translate(record);
    return _game.isLive ? event : null;
  }

  /// A friendship made or ended in the game, for the player's friends at
  /// Inara: only `Added` and `Lost`. `addCommanderFriend` sends the other
  /// commander a friend request at Inara, so not for every `Online` (as
  /// EDMarketConnector does), nor for a request of the game still open. The
  /// journal is of the PC game: consoles write none.
  static InaraEvent? _friend(final PlayerJournalEventRecord record) {
    final name = record.fields.string('Name')?.trim();
    if (name == null || name.isEmpty) return null;
    final event = switch (record.fields.string('Status')) {
      'Added' => 'addCommanderFriend',
      'Lost' => 'delCommanderFriend',
      _ => null,
    };
    if (event == null) return null;
    return InaraEvent(event, <String, Object?>{
      'commanderName': name,
      'gamePlatform': 'pc',
    }, timestamp: record.timestamp);
  }

  /// Keeps the ship and the taxi of the player up to date.
  void _trackCraft(final JournalFields f, final Object? event) {
    switch (event) {
      case 'Fileheader':
        _shipType = _shipId = _taxi = _dropship = null;
      case 'Loadout':
        final ship = f.string('Ship')?.toLowerCase();
        // Not the fighter or the SRV the player sits in.
        if (ship == null ||
            ship.contains('fighter') ||
            ship.contains('buggy')) {
          break;
        }
        _shipType = ship;
        _shipId = f.integer('ShipID');
      case 'ShipyardSwap':
        _shipType = f.string('ShipType')?.toLowerCase();
        _shipId = f.integer('ShipID');
      case 'ShipyardNew':
        _shipType = f.string('ShipType')?.toLowerCase();
        _shipId = f.integer('NewShipID');
      case 'Embark' || 'Location' || 'FSDJump' || 'CarrierJump':
        _taxi = f.boolean('Taxi');
        if (_taxi != true && event != 'Embark') _dropship = null;
      case 'BookDropship':
        _dropship = true;
      case 'CancelDropship':
        _taxi = _dropship = false;
      case 'CancelTaxi':
        _taxi = false;
      case 'Disembark' || 'DropshipDeploy':
        _taxi = _dropship = false;
    }
  }

  /// What a journey went in - [taxi] is what its event says: the taxi, or
  /// else the player's own ship as far as known.
  Map<String, Object?> _craft(final bool? taxi) => (taxi ?? _taxi) == true
      ? _dropship == true
            ? const {'isTaxiDropship': true}
            : const {'isTaxiShuttle': true}
      : {'shipType': ?_shipType, 'shipGameID': ?_shipId};

  InaraEvent? _translate(final PlayerJournalEventRecord record) {
    switch (record) {
      case PlayerJournalFileheaderEventRecord():
        _ranks.clear();
        _dockedAt = null;
      case final PlayerJournalRankEventRecord rank:
        _ranks
          ..clear()
          ..addAll({
            'combat': rank.combat,
            'trade': rank.trade,
            'explore': rank.explore,
            'soldier': ?rank.soldier,
            'exobiologist': ?rank.exobiologist,
            'empire': rank.empire,
            'federation': rank.federation,
            'cqc': rank.cqc,
          });
      // The game writes `Progress` right after `Rank`: both go as one.
      case final PlayerJournalProgressEventRecord progress
          when _ranks.isNotEmpty:
        final percent = <String, int?>{
          'combat': progress.combat,
          'trade': progress.trade,
          'explore': progress.explore,
          'soldier': progress.soldier,
          'exobiologist': progress.exobiologist,
          'empire': progress.empire,
          'federation': progress.federation,
          'cqc': progress.cqc,
        };
        return InaraEvent('setCommanderRankPilot', <Map<String, Object?>>[
          for (final MapEntry(:key, :value) in _ranks.entries)
            <String, Object?>{
              'rankName': key,
              'rankValue': value,
              if (percent[key] case final p?) 'rankProgress': p / 100,
            },
        ], timestamp: progress.timestamp);
      case final PlayerJournalPromotionEventRecord promotion:
        final (rank, value) = promotion.promoted ?? (null, 0);
        if (rank == null) break;
        _ranks[rank.toLowerCase()] = value;
        return InaraEvent('setCommanderRankPilot', <Map<String, Object?>>[
          <String, Object?>{
            'rankName': rank.toLowerCase(),
            'rankValue': value,
            'rankProgress': 0,
          },
        ], timestamp: promotion.timestamp);
      case final PlayerJournalFSDJumpEventRecord jump:
        _dockedAt = null;
        if (_isFake(jump.starsystem)) break;
        return InaraEvent('addCommanderTravelFSDJump', <String, Object?>{
          'starsystemName': jump.starsystem,
          'starsystemCoords': ?jump.starpos,
          'jumpDistance': ?jump.jumpdist,
          ..._craft(jump.fields.boolean('Taxi')),
        }, timestamp: jump.timestamp);
      case PlayerJournalSupercruiseEntryEventRecord():
        _dockedAt = null;
      case final PlayerJournalDockedEventRecord docked:
        final market = docked.marketid;
        if (market != null && market == _dockedAt) break;
        _dockedAt = market;
        if (_isFake(docked.starsystem) || docked.stationname == null) break;
        return InaraEvent('addCommanderTravelDock', <String, Object?>{
          'starsystemName': docked.starsystem,
          'stationName': docked.stationname,
          'marketID': ?market,
          ..._craft(docked.fields.boolean('Taxi')),
        }, timestamp: docked.timestamp);
      case final PlayerJournalCarrierJumpEventRecord jump:
        _dockedAt = jump.docked == true ? jump.marketid : null;
        if (_isFake(jump.starsystem) || jump.stationname == null) break;
        return InaraEvent('addCommanderTravelCarrierJump', <String, Object?>{
          'starsystemName': jump.starsystem,
          'stationName': jump.stationname,
          'marketID': ?jump.marketid,
          'starsystemCoords': ?jump.starpos,
          // Inara knows no taxi on a carrier jump, only the ship.
          if (jump.taxi != true) ..._craft(null),
        }, timestamp: jump.timestamp);
      case final PlayerJournalLocationEventRecord location:
        final docked = location.docked == true;
        _dockedAt = docked ? location.marketid : null;
        if (_isFake(location.starsystem)) break;
        final json = location.rawJson;
        final latitude = json['Latitude'];
        final longitude = json['Longitude'];
        final landed = latitude is num && longitude is num;
        // The body only on its surface: in space `Body` may be a station.
        final onBody = landed || (docked && location.bodytype == 'Planet');
        return InaraEvent('setCommanderTravelLocation', <String, Object?>{
          'starsystemName': location.starsystem,
          'starsystemCoords': ?location.starpos,
          if (docked) 'stationName': ?location.stationname,
          if (docked) 'marketID': ?location.marketid,
          if (onBody) 'starsystemBodyName': ?location.body,
          if (landed) 'starsystemBodyCoords': <num>[latitude, longitude],
        }, timestamp: location.timestamp);
      // Inara takes the statistics exactly as the journal writes them, which is
      // what `rawJson` holds. They replace whatever Inara has, so the whole
      // block is sent, never parts of it.
      case final PlayerJournalStatisticsEventRecord statistics:
        return InaraEvent(
          'setCommanderGameStatistics',
          _statisticsOf(statistics),
          timestamp: statistics.timestamp,
        );
    }
    return null;
  }

  /// No system, or one that is none: the systems EDMarketConnector keeps
  /// from Inara (`FAKE`).
  static bool _isFake(final String? system) =>
      system == null ||
      const {'CQC', 'Training', 'Destination'}.contains(system);
}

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
    final event = _journal.eventOf(record);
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
