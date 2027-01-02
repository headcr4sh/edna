import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/carrier/fleet_carrier_service.dart';
import 'package:edna/commander_match.dart' show sameCommander;
import 'package:edna/frontier/capi.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/network/protocol.dart' show FrontierAuthStatus;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;
import 'package:edna/status/session_storage.dart' show SessionStorage;

/// Keeps what the Frontier Companion API knows about ships, community goals
/// and the squadron in `SessionStorage.capi`, and hands the market of the
/// station the player docked at to the cargo page, its outfitting and
/// shipyard to the station page.
///
/// It asks when the player logs in at Frontier, when the game starts, and
/// when the journal says that something CAPI knows changed: a docking (the
/// market, the shipyard where the station has one, and where the ships
/// are), a change of ships, community goal and squadron events. Every half
/// hour it asks again for the profile and the community goals. Frontier wants CAPI
/// asked rarely: no endpoint is asked anew within [CompanionApi.minGap].
///
/// Runs where the journal is read only; clients see the `capi` section.
class CapiService implements JournalConsumer {
  CapiService({final CompanionApi? api, final SessionStorage? session})
    : _api = api ?? CompanionApi(),
      _sessionOverride = session;

  static final CapiService instance = CapiService();

  /// How long after a docking the market is asked for: CAPI needs a moment.
  static Duration dockDelay = const Duration(seconds: 5);

  final CompanionApi _api;

  /// How it asks CAPI, shared with `FrontierVisitedStars`.
  CompanionApi get api => _api;
  final SessionStorage? _sessionOverride;
  SessionStorage get _session => _sessionOverride ?? SessionStorage();

  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  Timer? _periodic;
  final Map<CapiEndpoint, Timer> _pending = {};
  FrontierAuthStatus? _auth;
  Future<FleetCarrierRefresh>? _carrierRequest;

  /// The market the player docked at, as the journal says.
  int? _dockedMarket;
  bool _replaying = true;

  CapiState get _state => _session.capi ?? const CapiState();

  @override
  String get checkpointName => 'capi';

  @override
  Object? toCheckpoint() => {'market': ?_dockedMarket, 'host': _api.host};

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    final host = saved['host'];
    if (!capiHosts.contains(host)) throw FormatException('No CAPI host: $host');
    _dockedMarket = saved['market'] as int?;
    _api.host = host as String;
  }

  @override
  void listenTo(final PlayerJournalEventRecordSource source) {
    stop();
    _replaying = true;
    _subscription = source.commanderEvents().listen(onEvent);
    FrontierAuth().addListener(_onAuth);
    _onAuth();
    _periodic = Timer.periodic(
      const Duration(minutes: 30),
      (_) => unawaited(refreshAll()),
    );
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    FrontierAuth().removeListener(_onAuth);
    _periodic?.cancel();
    _periodic = null;
    for (final t in _pending.values) {
      t.cancel();
    }
    _pending.clear();
    _auth = null;
  }

  void _onAuth() {
    final status = FrontierAuth().state.status;
    if (status == _auth) return;
    _auth = status;
    if (status == FrontierAuthStatus.loggedIn) {
      unawaited(refreshAll());
    } else if (status == FrontierAuthStatus.loggedOut) {
      _session.setCapi(const CapiState());
    }
  }

  /// Refreshes the endpoints that are polled periodically.
  Future<void> refreshAll() async {
    await refresh(CapiEndpoint.profile);
    await refresh(CapiEndpoint.communityGoals);
  }

  bool _isCarrierAccount(String fid) {
    final commander = _session.cmdr;
    final journalName = commander?.name;
    final frontierName = _state.commander;
    return _auth == FrontierAuthStatus.loggedIn &&
        !_session.isLoading &&
        commander?.fid == fid &&
        journalName != null &&
        frontierName != null &&
        sameCommander(journalName, frontierName);
  }

  /// Local availability and the time left before Frontier can be contacted.
  Map<String, Object?> carrierRefreshStatus() {
    final fid = _session.cmdr?.fid;
    final now = DateTime.now();
    final last = _api.askedAt(CapiEndpoint.fleetCarrier)?.add(_api.minGap);
    final blocked = _api.backoff.blockedUntil;
    final deadline = blocked != null && (last == null || blocked.isAfter(last))
        ? blocked
        : last;
    return {
      'available':
          fid != null && _session.carrier.isKnown && _isCarrierAccount(fid),
      'busy': _carrierRequest != null,
      'remainingMs': deadline != null && deadline.isAfter(now)
          ? deadline.difference(now).inMilliseconds
          : 0,
    };
  }

  /// Refreshes the carrier at the request of a player in the Carrier view.
  Future<FleetCarrierRefresh> refreshFleetCarrier() {
    final fid = _session.cmdr?.fid;
    if (fid == null || !_session.carrier.isKnown || !_isCarrierAccount(fid)) {
      return Future.value(FleetCarrierRefresh.unavailable);
    }
    final host = _api.host;
    final account = FrontierAuth().state.user;
    return _carrierRequest ??= FleetCarrierService.instance
        .refresh(
          _session,
          fid,
          _api,
          stillActive: () =>
              _api.host == host &&
              FrontierAuth().state.user == account &&
              _isCarrierAccount(fid),
        )
        .onError((Object error, StackTrace stack) {
          return FleetCarrierRefresh.unavailable;
        })
        .whenComplete(() {
          _carrierRequest = null;
        });
  }

  /// Takes one event of the journal; public for tests.
  void onEvent(final PlayerJournalEventRecord record) {
    final json = record.rawJson;
    final event = json['event'];
    // The journal is replayed at the start: old events are no news, but
    // where the player is docked is. What E.D.N.A. saw before it was
    // restarted was asked for then.
    final live =
        !record.replayed &&
        DateTime.now().difference(record.timestamp) <
            const Duration(minutes: 2);
    // Live, Legacy and beta players each have a CAPI host of their own.
    if ((event == 'Fileheader' || event == 'LoadGame') &&
        json['gameversion'] is String) {
      _api.host = capiHostFor(json['gameversion'] as String);
    }
    switch (event) {
      case 'Docked':
        _dockedMarket = json['MarketID'] is num
            ? (json['MarketID'] as num).toInt()
            : null;
        if (live) {
          _soon(CapiEndpoint.market, delay: dockDelay);
          _soon(CapiEndpoint.profile, delay: dockDelay);
          // Only where there is something to sell: the journal names the
          // services of the station.
          final services = json['StationServices'];
          if (services is List &&
              (services.contains('outfitting') ||
                  services.contains('shipyard'))) {
            _soon(CapiEndpoint.shipyard, delay: dockDelay);
          }
        }
      case 'Location' when json['Docked'] == true:
        _dockedMarket = json['MarketID'] is num
            ? (json['MarketID'] as num).toInt()
            : null;
      case 'Location' || 'Undocked' || 'FSDJump':
        _dockedMarket = null;
      case 'LoadGame' when live:
        _soon(CapiEndpoint.profile);
        _soon(CapiEndpoint.communityGoals);
        _soon(CapiEndpoint.squadron);
      case 'SquadronStartup' ||
              'SquadronCreated' ||
              'JoinedSquadron' ||
              'LeftSquadron' ||
              'KickedFromSquadron' ||
              'DisbandedSquadron'
          when live:
        _soon(CapiEndpoint.squadron);
      case 'ShipyardSwap' ||
              'ShipyardBuy' ||
              'ShipyardSell' ||
              'ShipyardTransfer' ||
              'ShipyardNew' ||
              'ShipRedeemed' ||
              'SellShipOnRebuy' ||
              'SetUserShipName'
          when live:
        _soon(CapiEndpoint.profile);
      case 'CommunityGoal' ||
              'CommunityGoalJoin' ||
              'CommunityGoalReward' ||
              'CommunityGoalDiscard'
          when live:
        _soon(CapiEndpoint.communityGoals);
    }
    if (live) _replaying = false;
  }

  /// Asks [endpoint] anew after [delay], once however often it is asked for
  /// meanwhile.
  void _soon(
    final CapiEndpoint endpoint, {
    final Duration delay = const Duration(seconds: 2),
  }) {
    _pending[endpoint] ??= Timer(delay, () {
      _pending.remove(endpoint);
      unawaited(refresh(endpoint, fresh: true));
    });
  }

  /// Asks [endpoint]; with [fresh] past the cache, unless it was asked less
  /// than [CompanionApi.minGap] ago.
  Future<void> refresh(
    final CapiEndpoint endpoint, {
    final bool fresh = false,
  }) async {
    if (FrontierAuth().state.status != FrontierAuthStatus.loggedIn &&
        _sessionOverride == null) {
      return;
    }
    final last = _api.askedAt(endpoint);
    final mayAsk =
        last == null || DateTime.now().difference(last) >= _api.minGap;
    // What is not cached cannot be answered from the cache: not asked at all.
    if (!mayAsk && !endpoint.cached) return;
    if (_state.status == CapiStatus.notLoggedIn) {
      _session.setCapi(_state.copyWith(status: CapiStatus.loading));
    }
    final answer = await _api.get(
      endpoint,
      maxAge: fresh && mayAsk ? Duration.zero : null,
    );
    switch (answer.outcome) {
      case CapiOutcome.notLoggedIn:
        _session.setCapi(const CapiState());
        return;
      case CapiOutcome.noGameAccount:
        // Asking again would not help: the login ends, and says why.
        _session.setCapi(const CapiState());
        FrontierAuth().endWithoutGameAccount();
        return;
      case CapiOutcome.unavailable:
        _session.setCapi(_state.copyWith(status: CapiStatus.unavailable));
        return;
      case CapiOutcome.none:
        if (endpoint == CapiEndpoint.fleetCarrier) {
          _session.setCapi(_state.copyWith(noCarrier: true));
        }
        if (endpoint == CapiEndpoint.squadron) {
          _session.setCapi(_state.copyWith(noSquadron: true));
        }
        return;
      case CapiOutcome.ok:
        _take(endpoint, answer.json, answer.at);
    }
  }

  void _take(
    final CapiEndpoint endpoint,
    final Object? json,
    final DateTime? at,
  ) {
    var state = _state.copyWith(status: CapiStatus.ok);
    switch (endpoint) {
      case CapiEndpoint.profile:
        if (json is! Map<String, Object?>) return;
        final commander = json['commander'];
        state = state.copyWith(
          commander: commander is Map && commander['name'] is String
              ? commander['name'] as String
              : null,
          credits: commander is Map && commander['credits'] is num
              ? (commander['credits'] as num).toInt()
              : null,
          ships: fleetFromProfile(json),
          updated: at,
        );
      case CapiEndpoint.fleetCarrier:
        final carrier = CapiCarrier.fromCapi(json, at: at);
        state = carrier == null
            ? state.copyWith(noCarrier: true)
            : state.copyWith(carrier: carrier);
      case CapiEndpoint.communityGoals:
        state = state.copyWith(goals: CapiGoal.listFromCapi(json));
      case CapiEndpoint.market:
        if (json is Map<String, Object?>) _useMarket(json);
      case CapiEndpoint.shipyard:
        _useShipyard(json);
      // Nothing (`{}`) when the commander is in no squadron.
      case CapiEndpoint.squadron:
        final name = json is Map ? json['name'] : null;
        state = name is String && name.isNotEmpty
            ? state.copyWith(squadron: name)
            : state.copyWith(noSquadron: true);
      // A file, asked by `FrontierVisitedStars` only.
      case CapiEndpoint.visitedStars:
        return;
    }
    _session.setCapi(state);
  }

  /// Whether CAPI answers for the commander of the journal: a Frontier
  /// account of another commander knows other stations.
  bool get _sameCommander {
    final journal = _session.commander?.name;
    final account = _state.commander;
    return journal == null ||
        account == null ||
        sameCommander(journal, account);
  }

  /// The outfitting and the shipyard of the station the player is docked
  /// at, for the station page: only if it is that station.
  void _useShipyard(final Object? json) {
    final shipyard = shipyardFromCapi(json);
    final station = shipyard.station;
    if (shipyard.id == null ||
        shipyard.id != _dockedMarket ||
        station == null ||
        !_sameCommander) {
      return;
    }
    _session.stationPart.useFrontierShipyard(
      station: station,
      system: _session.currentGalaxySystem?.name,
      modules: shipyard.modules,
      ships: shipyard.ships,
    );
  }

  /// The market of the station the player is docked at, for the cargo page:
  /// only if it is that station, and the account the one of the journal.
  void _useMarket(final Map<String, Object?> json) {
    final id = json['id'] is num ? (json['id'] as num).toInt() : null;
    final station = json['name'];
    if (id == null ||
        id != _dockedMarket ||
        station is! String ||
        !_sameCommander) {
      return;
    }
    _session.useMarket((
      marketId: id,
      station: station,
      system: _session.currentGalaxySystem?.name,
      items: marketItemsFromCapi(json),
    ));
  }

  /// Whether the replay of the journal is still going on, for tests.
  bool get replaying => _replaying;
}
