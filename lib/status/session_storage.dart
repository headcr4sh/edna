import 'package:edna/colonisation/market_cache.dart';
import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'dart:async';
import 'dart:io' show File, FileSystemException;

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/data/reported_blocks.dart'
    show JournalState, ReportedBlocks, SavedBlock;
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/network/protocol.dart'
    show
        BookmarkRequestMessage,
        ColonisationRequestMessage,
        DataKind,
        HostileRequestMessage,
        PlannerRequestMessage;
import 'package:edna/hostile/commander_db.dart' show CommanderDb;
import 'package:edna/galaxy_map/galaxy_stars_stub.dart'
    if (dart.library.io) 'package:edna/galaxy_map/galaxy_stars_io.dart'
    show readResSightings, resSightingChanges;
import 'package:edna/mining/res_sightings.dart'
    show ResSighting, ResSightingTracker;
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/hostile/hostile_tracker.dart' show HostileTracker;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, rootBundle;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:flutter/foundation.dart';
import 'package:edna/ed_server_status/ed_server_status.dart' show ServerStatus;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/state_sections.dart';
import 'package:edna/missions/mission_model.dart' show Mission;
import 'package:edna/feed/feed_model.dart' show FeedEntry;
import 'package:edna/feed/feed_tracker.dart' show FeedTracker;
import 'package:edna/edsm/edsm_journal_upload.dart';
import 'package:edna/eddn/eddn_upload.dart'
    show EddnUpload, EddnUploadStatus, serverEddnUploadStatus;
import 'package:edna/crime/crime_tracker.dart' show CrimeSheet, CrimeTracker;
import 'package:edna/community/community_goals.dart'
    show CommunityGoal, CommunityGoalTracker;
import 'package:edna/galaxy_map/nav_route.dart'
    show NavRoute, NavRouteTracker, RouteStop;
import 'package:edna/galaxy_map/nav_route_service.dart' show NavRouteService;
import 'package:edna/mining/mining_tracker.dart'
    show MiningSession, MiningTracker;
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/powerplay/powerplay_tracker.dart';
import 'package:edna/powerplay/faction_watch.dart';
import 'package:edna/exploration/exploration_tracker.dart';
import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/honk_tracker.dart';
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/hyperspace_tracker.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/commander_match.dart' show sameCommander;
import 'package:edna/fleet/fleet.dart';
import 'package:edna/fleet/fleet_manifest.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/codex/codex_log.dart' show CodexLog, CodexTracker;
import 'package:edna/galaxy_map/planned_route.dart';
import 'package:edna/galaxy_map/system_address.dart' show parseSystemAddress;
import 'package:edna/camera/gallery.dart'
    show GalleryEntry, GalleryWatcher, picturesDirectory, scanGallery;
import 'package:edna/camera/screenshot_converter.dart';
import 'package:edna/camera/screenshot_metadata.dart' show describeScreenshot;
import 'package:edna/news/local_news.dart'
    show LocalNewsState, LocalNewsTracker;
import 'package:edna/materials/locker_tracker.dart' show LockerState;
import 'package:edna/materials/material_tracker.dart'
    show MaterialStack, MaterialTracker;
import 'package:edna/player_state/player_state.dart';
import 'package:edna/player_state/player_states.dart';
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/ship/ship_tracker.dart' show ShipTracker;
import 'package:edna/player_journal/game_process.dart'
    show isGameProcessRunning;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/cargo/cargo_model.dart'
    show CargoHold, CargoItem, CargoTracker, OpenedMarket;
import 'package:edna/frontier/capi_model.dart' show CapiState;
import 'package:edna/commander/commander.dart' show Commander, CommanderTracker;
import 'package:edna/galaxy_map/galaxy_model.dart'
    show GalaxyMap, GalaxySystem, JumpLog;
import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/station/landing_pad.dart' show DockingTracker;
import 'package:edna/wing/wing_model.dart';
import 'package:edna/system_map/system_body.dart' show SystemMap;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/system_map/system_tracker.dart';

typedef CarrierViewState = ({
  CarrierState carrier,
  FleetCarrierSnapshot? snapshot,
  bool loading,
});

/// The state of the current game session, as the user interface shows it.
///
/// Where the instance runs the game - or reads its journal - the state is
/// folded from the journal events, see [listenTo]. Client instances do not read
/// events: they take over the state of their server, see [applyServerState].
class SessionStorage with ChangeNotifier {
  static final SessionStorage _instance = SessionStorage._internal();

  factory SessionStorage() => _instance;

  PlayerJournalCommanderEventRecord? commander;
  PlayerJournalStatisticsEventRecord? statistics;
  PlayerJournalProgressEventRecord? progress;
  PlayerJournalRankEventRecord? rank;
  PlayerJournalBackpackMaterialsEventRecord? materials;
  PlayerJournalLocationEventRecord? location;
  PlayerJournalDockedEventRecord? docked;
  PlayerJournalFSDJumpEventRecord? fsdJump;
  StreamSubscription<PlayerJournalEventRecord>? _subscription;
  PlayerJournalEventRecordSource? _journalSource;

  /// Where the journal comes from, `null` on clients.
  PlayerJournalEventRecordSource? get journalSource => _journalSource;

  final _hyperspace = HyperspaceTracker();

  /// The current hyperspace countdown or jump, also relayed to clients.
  HyperspaceLeg? get hyperspaceJump => _hyperspace.jump;

  JumpExploration? get jumpExploration => _hyperspace.exploration;

  /// A delayed EDSM or database result must not replace the next jump.
  void setJumpExploration(HyperspaceLeg leg, JumpExploration preview) {
    if (leg != hyperspaceJump) return;
    _hyperspace.exploration = preview;
    notifyListeners();
  }

  /// What the journal says about the bodies of the current system, see
  /// [SystemTracker]. Only filled where the journal is read.
  final SystemTracker tracker = SystemTracker();

  /// Notifies when [tracker] or the active jump changed.
  final ValueNotifier<int> trackerChanges = ValueNotifier<int>(0);

  /// Where the player jumped to, see [JumpLog]. Only filled where the journal
  /// is read.
  final JumpLog jumpLog = JumpLog();

  GalaxySystem? _serverGalaxyPosition;

  /// The current journal position, available before the map catalogue updates.
  GalaxySystem? get currentGalaxySystem =>
      _serverGalaxyPosition ?? jumpLog.current ?? galaxyMap?.current;

  /// Notifies when [jumpLog] changed - the input of `GalaxyService`.
  final ValueNotifier<int> jumpLogChanges = ValueNotifier<int>(0);

  /// Notifies when the journal went on, see [journalState]: the input of
  /// `GameStateRecorder`.
  final ValueNotifier<int> journalChanges = ValueNotifier<int>(0);

  /// Notifies when Frontier told something else about the [fleet] than
  /// before: `GalaxyService` looks for its ships on the map.
  final ValueNotifier<int> fleetChanges = ValueNotifier<int>(0);

  /// Whether `galaxy.db` makes the [player] out of the journal, and gives it
  /// to [showPlayer] once it is saved, see `GameStateRecorder`. Else - the
  /// journal does not come from files - the session does it itself.
  bool keptInDatabase = false;
  bool get _playerIsKept =>
      keptInDatabase && _journalSource is LocalPlayerJournalEventRecordSource;

  /// What the session makes of the journal itself, see [keptInDatabase].
  PlayerStates _players = PlayerStates();

  /// What the journals say about the commander, of this session and all
  /// before. Only filled where the journal is read.
  PlayerState get player => _player;
  PlayerState _player = PlayerState();

  /// Shows what [parts] of [state] say now.
  void showPlayer(final PlayerState state, final Set<PlayerPart> parts) {
    _player = state;
    if (parts.isEmpty) return;
    for (final part in parts) {
      switch (part) {
        case PlayerPart.materials:
          _publish(
            _setShipMaterials,
            () => _setShipMaterials(_player.materials.stacks),
          );
        case PlayerPart.locker:
          _publish(_setLocker, () => _setLocker(_player.locker.state));
        case PlayerPart.missions:
          _publish(_setMissions, () {
            _setMissions(_player.missions.missions);
            _watchMissions();
          });
      }
    }
    notifyListeners();
  }

  void _clearPlayer() {
    _players = PlayerStates();
    _player = PlayerState();
    _setShipMaterials(const []);
    _setLocker(const LockerState());
    _setMissions(const []);
  }

  /// What the journal says about the hold of the ship, see [CargoTracker].
  /// Only filled where the journal is read.
  final CargoTracker cargoTracker = CargoTracker();

  /// Notifies when [cargoTracker] changed - the input of `CargoService`.
  final ValueNotifier<int> cargoChanges = ValueNotifier<int>(0);

  /// The hold of the ship and what its cargo fetches nearby: made by
  /// `CargoService` where the journal is read, taken over from the server on
  /// clients.
  CargoHold? get cargo => _cargoBlock.value;
  final _cargoBlock = StateBlock<CargoHold?>(null, (v) => v?.toJson());

  void setCargo(final CargoHold? value) {
    // The hold of the last session: the journal does not tell of any yet.
    if (isRestored) return;
    if (_cargoBlock.update(value)) notifyListeners();
  }

  /// Takes [market] as the market of the station the player is at, see
  /// `CapiService`.
  void useMarket(final OpenedMarket market) {
    cargoTracker.useMarket(market);
    cargoChanges.value++;
  }

  /// Takes what Frontier lists for the outfitting and the shipyard of the
  /// station the player docked at, see `CapiService` and
  /// [StationServicesTracker.useFrontierShipyard].
  void useFrontierShipyard({
    required final String station,
    final String? system,
    required final List<OutfittingItem> modules,
    required final List<ShipyardItem> ships,
  }) {
    if (stationTracker.useFrontierShipyard(
      station: station,
      system: system,
      modules: modules,
      ships: ships,
    )) {
      _publish(_setStation, () => _setStation(stationTracker.state));
      if (!_isLoading) notifyListeners();
    }
  }

  /// What the Frontier Companion API tells - fleet, carrier, community goals:
  /// from `CapiService` where the journal is read, from the server on
  /// clients (the `capi` block of the game state).
  CapiState? get capi => _capiBlock.value;
  final _capiBlock = StateBlock<CapiState?>(null, (v) => v?.toJson());

  void setCapi(final CapiState? value) {
    if (!_capiBlock.update(value)) return;
    if (_combineFleet() && !_isLoading) fleetChanges.value++;
    notifyListeners();
  }

  /// What the journal says about the commander, see [CommanderTracker].
  /// Only filled where the journal is read.
  final CommanderTracker commanderTracker = CommanderTracker();

  /// The commander - ranks, credits, ship, reputation, Powerplay, squadron,
  /// engineers: taken from [commanderTracker], and from the server on clients.
  Commander? get cmdr => _cmdrBlock.value;
  @visibleForTesting
  set cmdr(final Commander? value) => _cmdrBlock.value = value;
  final _cmdrBlock = StateBlock<Commander?>(null, (v) => v?.toJson());

  void _setCmdr(final Commander? value) {
    final fid = cmdr?.fid;
    if (!_cmdrBlock.update(value)) return;
    if (fid != value?.fid) {
      _replaceFleetLocations(const []);
      _setColonisation(const ColonisationState());
      _applyFleetCarrier(null);
    }
    // Never on clients: they have no manifest, but the fleet of their server.
    if (fid != value?.fid && _fleetManifest != null) {
      _fleetManifest = null;
      _combineFleet();
    }
  }

  /// The missions of the player: from the [player], and from the server
  /// on clients - as the `missions` block of the game state, see
  /// [StateSections].
  List<Mission> get missions => _missionsBlock.value;
  final _missionsBlock = StateBlock<List<Mission>>(
    const [],
    (v) => [for (final m in v) m.toJson()],
  );

  void _setMissions(final List<Mission> value) => _missionsBlock.update(value);

  /// The ship the commander flies, see [ShipTracker]. Only filled where the
  /// journal is read.
  final ShipTracker shipTracker = ShipTracker();

  /// The ship of [shipTracker], from the server on clients - the `ship` block
  /// of the game state.
  ShipLoadout? get ship => _shipBlock.value;
  @visibleForTesting
  set ship(final ShipLoadout? value) => _shipBlock.value = value;
  final _shipBlock = StateBlock<ShipLoadout?>(null, (v) => v?.toJson());

  void _setShip(final ShipLoadout? value) => _shipBlock.update(value);

  /// The credits earned and spent this session, see [EarningsTracker]. Only
  /// filled where the journal is read.
  final EarningsTracker earningsTracker = EarningsTracker();

  /// The state of [earningsTracker], from the server on clients.
  EarningsState get earnings => _earningsBlock.value;
  final _earningsBlock = StateBlock<EarningsState>(
    const EarningsState(),
    (v) => v.toJson(),
  );

  void _setEarnings(final EarningsState value) => _earningsBlock.update(value);

  /// Local journal substitutes can run without the galaxy service.
  final colonisationTracker = ColonisationTracker();
  Future<ColonisationState?> Function(
    String, {
    bool Function(ColonisationTracker)? edit,
    ColonyClaimChange? claim,
  })?
  colonyStore;
  ColonisationState get colonisation => _colonisationBlock.value;
  @visibleForTesting
  set colonisation(final ColonisationState value) =>
      _colonisationBlock.value = value;
  final _colonisationBlock = StateBlock<ColonisationState>(
    const ColonisationState(),
    (v) => v.toJson(),
  );

  void publishColonisation(ColonisationState value) {
    if (_colonisationBlock.update(value)) notifyListeners();
  }

  /// The construction inventory and the current station's offers.
  ConstructionSupplies get constructionSupplies {
    final owner = carrier;
    final inventory = fleetCarrier?.cargo;
    final ownMarket = owner.id != null && station.marketId != null
        ? owner.id == station.marketId
        : owner.callsign != null && owner.callsign == station.station;
    return ConstructionSupplies(
      hold: {
        for (final item in cargo?.items ?? const <CargoItem>[])
          if (item.forSale) item.symbol: item.count,
      },
      carrier: inventory == null
          ? null
          : {
              for (final entry in inventory.entries)
                if (entry.value > 0) entry.key: entry.value,
            },
      market: ownMarket ? const [] : station.market,
    );
  }

  /// The purchases the commander can make here for their construction sites.
  List<ConstructionShoppingLine> constructionShoppingList() =>
      constructionSupplies.shoppingList(colonisation);

  void _setColonisation(final ColonisationState value) =>
      _colonisationBlock.update(value);

  /// Does what a request about the colonisation state asks, see
  /// `ColonisationCommands`.
  Future<void> handleColonisation(
    final ColonisationRequestMessage request,
  ) async {
    final fid = cmdr?.fid;
    final store = colonyStore;
    if (request.op == ColonisationOp.setClaim) {
      final address = parseSystemAddress(request.params['address']);
      final claimed = request.params['claimed'];
      if (address == null ||
          address <= 0 ||
          claimed is! bool ||
          fid == null ||
          fid.isEmpty ||
          store == null) {
        return;
      }
      final result = await store(
        fid,
        claim: (address: address, claimed: claimed),
      );
      if (result == null) throw StateError('Colony store unavailable');
      if (cmdr?.fid == fid) publishColonisation(result);
      return;
    }
    final marketId = request.params['marketId'];
    if (marketId is! num) return;
    final id = marketId.toInt();
    bool edit(ColonisationTracker tracker) => switch (request.op) {
      ColonisationOp.setClaim => false,
      ColonisationOp.edit => tracker.edit(
        id,
        FacilityData.fromJson(request.params),
      ),
      ColonisationOp.remove => tracker.remove(id),
      ColonisationOp.move => switch (request.params['beforeMarketId']) {
        final int? before => tracker.move(id, before),
        _ => false,
      },
      ColonisationOp.setEnabled => switch (request.params['enabled']) {
        final bool enabled => tracker.setEnabled(id, enabled),
        _ => false,
      },
    };
    if (store != null && fid != null) {
      final result = await store(fid, edit: edit);
      if (result != null && cmdr?.fid == fid) publishColonisation(result);
    } else if (edit(colonisationTracker)) {
      publishColonisation(colonisationTracker.state);
    }
  }

  /// The Powerplay state and factions of the current system and the merits of
  /// the session, see [PowerplayTracker]. Only filled where the journal is
  /// read.
  final PowerplayTracker powerplayTracker = PowerplayTracker();

  /// The faction states of every system at the last visit, kept between
  /// runs: the feed tells what changed when the player comes back. Only
  /// used where the journal is read.
  final FactionWatch factionWatch = FactionWatch();

  /// Reads the visits [factionWatch] kept; changes of the events the journal
  /// brings meanwhile go to the feed after it.
  Future<void> _loadFactionWatch() async {
    if (_factionChanges(await factionWatch.load())) notifyListeners();
  }

  /// Puts [changes] into the feed; returns whether there were any.
  bool _factionChanges(final List<FactionChange> changes) {
    for (final c in changes) {
      feedTracker.factionStateChanged(c);
    }
    if (changes.isEmpty) return false;
    _setFeed(feedTracker.entries);
    return true;
  }

  /// The state of [powerplayTracker], from the server on clients.
  PowerplayState get powerplay => _powerplayBlock.value;
  final _powerplayBlock = StateBlock<PowerplayState>(
    const PowerplayState(),
    (v) => v.toJson(),
  );

  void _setPowerplay(final PowerplayState value) =>
      _powerplayBlock.update(value);

  /// The survey of the current system (honk, FSS, mapping, organics), see
  /// [SurveyTracker]. Only filled where the journal is read.
  final SurveyTracker surveyTracker = SurveyTracker();

  /// The state of [surveyTracker], from the server on clients.
  SystemSurvey get survey => _surveyBlock.value;
  final _surveyBlock = StateBlock<SystemSurvey>(
    const SystemSurvey(),
    (v) => v.toJson(),
  );

  void _setSurvey(final SystemSurvey value) => _surveyBlock.update(value);

  Future<void> resolveCarrierNames(
    Future<Map<String, String>> Function(List<String>) lookup,
  ) async {
    try {
      if (await surveyTracker.resolveCarrierNames(lookup)) {
        _setSurvey(surveyTracker.survey);
        notifyListeners();
      }
    } catch (error) {
      app.log(
        'Could not read fleet carrier names',
        name: 'Survey',
        level: 900,
        error: error,
      );
    }
  }

  final _honkTracker = HonkTracker();
  Future<void>? _honkModelLoad;
  HonkModel? _honkModel;

  /// The current visit's estimates, also available to paired clients.
  HonkPrediction? bodyPrediction;

  void _setBodyPrediction(HonkPrediction? value) => bodyPrediction = value;

  void _clearBodyPrediction() {
    _honkTracker.clear();
    _setBodyPrediction(null);
  }

  void _publishBodyPrediction() {
    _publish(
      _setBodyPrediction,
      () => _setBodyPrediction(_honkTracker.predict(_honkModel)),
    );
  }

  Future<void> _loadHonkModel() async {
    try {
      final asset = await rootBundle.loadString('assets/honk-model.json');
      _honkModel = await compute(HonkModel.fromJson, asset);
    } on Object catch (error, stack) {
      app.log(
        'Could not load the body prediction model',
        name: 'Explore',
        level: 900,
        error: error,
        stackTrace: stack,
      );
      return;
    }
    // The visit or commander may already have changed while loading.
    if (!_honkTracker.ready) return;
    _publishBodyPrediction();
    if (!_isLoading) notifyListeners();
  }

  /// What the commander logged in the codex of the game, kept between runs,
  /// see [CodexTracker]. Only filled where the journal is read.
  final CodexTracker codexTracker = CodexTracker();

  /// The log of [codexTracker], from the server on clients.
  CodexLog get codexLog => _codexLogBlock.value;
  final _codexLogBlock = StateBlock<CodexLog>(
    const CodexLog(),
    (v) => v.toJson(),
  );

  void _setCodexLog(final CodexLog value) => _codexLogBlock.update(value);

  /// Reads what [codexTracker] kept, then the journal files of earlier
  /// sessions it has not read yet.
  Future<void> _loadCodexLog(
    final LocalPlayerJournalEventRecordSource source,
  ) async {
    final kept = await codexTracker.load();
    final read = await codexTracker.readJournals(source.directory);
    if (!kept && !read) return;
    _setCodexLog(codexTracker.log);
    notifyListeners();
  }

  /// Unsold exploration data and organic samples, see [ExplorationTracker].
  /// Only filled where the journal is read.
  final ExplorationTracker explorationTracker = ExplorationTracker();

  /// The state of [explorationTracker], from the server on clients.
  ExplorationState get exploration => _explorationBlock.value;
  final _explorationBlock = StateBlock<ExplorationState>(
    const ExplorationState(),
    (v) => v.toJson(),
  );

  void _setExploration(final ExplorationState value) =>
      _explorationBlock.update(value);

  /// What the docked station sells, see [StationServicesTracker]. Only
  /// filled where the journal is read.
  final StationServicesTracker stationTracker = StationServicesTracker();

  /// The services of [stationTracker], from the server on clients.
  StationServices get station => _stationBlock.value;
  @visibleForTesting
  set station(final StationServices value) => _stationBlock.value = value;
  final _stationBlock = StateBlock<StationServices>(
    const StationServices(),
    (v) => v.toJson(),
  );

  void _setStation(final StationServices value) => _stationBlock.update(value);

  /// The ships and stored modules of the commander: combined of what the
  /// journals and Frontier say, see [Fleet], and from the server on clients.
  Fleet get fleet => _fleetBlock.value;
  final _fleetBlock = StateBlock<Fleet>(const Fleet(), (v) => v.toJson());

  bool _setFleet(final Fleet value) => _fleetBlock.update(value);

  /// What the journals say about the ships of [cmdr], from `galaxy.db`. Only
  /// filled where the journal is read.
  FleetManifest? _fleetManifest;

  void setFleetManifest(final FleetManifest? value) {
    _fleetManifest = value;
    if (_combineFleet()) notifyListeners();
  }

  /// Returns whether [fleet] changed.
  bool _combineFleet() {
    final account = capi?.commander;
    // The Frontier account may be the one of another commander.
    final same =
        account == null || cmdr == null || sameCommander(cmdr!.name, account);
    return _setFleet(
      Fleet.combine(
        journal: _fleetManifest,
        frontier: same ? capi?.ships ?? const [] : const [],
        frontierAt: capi?.updated,
      ),
    );
  }

  /// The raw, manufactured and encoded materials of the ship: from the
  /// [player], and from the server on clients - the
  /// `shipMaterials` block of the game state.
  List<MaterialStack> get shipMaterials => _shipMaterialsBlock.value;
  final _shipMaterialsBlock = StateBlock<List<MaterialStack>>(
    const [],
    (v) => [for (final s in v) s.toJson()],
  );

  void _setShipMaterials(final List<MaterialStack> value) =>
      _shipMaterialsBlock.update(value);

  /// The ship locker and the backpack: from the [player], and from the server
  /// on clients - the `locker` block of the game state.
  LockerState get locker => _lockerBlock.value;
  final _lockerBlock = StateBlock<LockerState>(
    const LockerState(),
    (v) => v.toJson(),
  );

  void _setLocker(final LockerState value) => _lockerBlock.update(value);

  /// What the journal tells about the place the player is at, see
  /// [LocalNewsTracker]. Only filled where the journal is read.
  final LocalNewsTracker localNewsTracker = LocalNewsTracker();

  /// The state of [localNewsTracker], from the server on clients - the
  /// `localNews` block of the game state.
  LocalNewsState get localNews => _localNewsBlock.value;
  @visibleForTesting
  set localNews(final LocalNewsState value) => _localNewsBlock.value = value;
  final _localNewsBlock = StateBlock<LocalNewsState>(
    const LocalNewsState(),
    (v) => v.toJson(),
  );

  /// Whether the server asks EDCAS about the system the player is in, see
  /// `EdnaAppSettings.edcasFetchData`: on clients, as the server told - the
  /// `edcas` block of the game state.
  bool get edcasEnabled => ExternalAccess.allowed
      ? EdnaAppSettings().edcasFetchData
      : _edcasOnServer;
  bool _edcasOnServer = false;

  /// Whether the server asks Spansh for colonised systems, see
  /// `EdnaAppSettings.spanshColonies`: on clients, as the server told - the
  /// `spanshColonies` block of the game state.
  bool get coloniesEnabled => ExternalAccess.allowed
      ? EdnaAppSettings().spanshColonies
      : _coloniesOnServer;
  bool _coloniesOnServer = false;

  /// Whether the server asks EDAstro about the system the player is in, see
  /// `EdnaAppSettings.edastroFetchData`: on clients, as the server told - the
  /// `edastro` block of the game state.
  bool get edastroEnabled => ExternalAccess.allowed
      ? EdnaAppSettings().edastroFetchData
      : _edastroOnServer;
  bool _edastroOnServer = false;

  void _setLocalNews(final LocalNewsState value) =>
      _localNewsBlock.update(value);

  late final screenshots = ScreenshotConverter(refresh: refreshGallery);
  GalleryWatcher? _galleryWatcher;
  int _galleryScan = 0;

  void _stopGallery() {
    _galleryScan++;
    _galleryWatcher?.dispose();
    _galleryWatcher = null;
  }

  /// The photos of the game, the newest first: found in the pictures directory
  /// of this machine, and from the server on clients - the `gallery` block of
  /// the game state.
  List<GalleryEntry> get gallery => _galleryBlock.value;
  @visibleForTesting
  set gallery(final List<GalleryEntry> value) => _galleryBlock.value = value;
  final _galleryBlock = StateBlock<List<GalleryEntry>>(
    const [],
    (v) => [for (final e in v) e.toJson()],
  );

  void _setGallery(final List<GalleryEntry> value) =>
      _galleryBlock.update(value);

  /// Looks into the pictures directory again. Clients have none of their own:
  /// the server tells.
  Future<void> refreshGallery() async {
    if (EdnaAppSettings().mode == EdnaAppMode.client) return;
    final scan = ++_galleryScan;
    try {
      final found = await scanGallery(picturesDirectory(), previous: gallery);
      if (scan != _galleryScan ||
          EdnaAppSettings().mode == EdnaAppMode.client) {
        return;
      }
      // Local file identities can change even if the public metadata is
      // identical. scanGallery reuses the entries of unchanged files.
      if (listEquals(gallery, found)) return;
      _galleryBlock.value = found;
    } on FileSystemException catch (error) {
      app.log(
        'Could not refresh the gallery',
        name: 'Camera',
        level: 900,
        error: error,
      );
      return;
    }
    notifyListeners();
  }

  /// Resolve the selected gallery entry again on the game PC. A delayed
  /// confirmation must never change a different photo using the same name.
  (GalleryEntry, File)? _selectedPhoto(final Map<String, Object?> selection) {
    if (EdnaAppSettings().mode != EdnaAppMode.server) return null;
    final selected = gallery
        .where(
          (entry) =>
              entry.file == selection['file'] &&
              entry.modified?.microsecondsSinceEpoch == selection['version'] &&
              entry.bytes == selection['bytes'],
        )
        .firstOrNull;
    final file = selected?.currentFile(picturesDirectory());
    return file == null ? null : (selected!, file);
  }

  Future<bool> deletePhoto(Map<String, Object?> selection) async {
    final file = _selectedPhoto(selection)?.$2;
    if (file == null) return false;
    file.deleteSync();
    await refreshGallery();
    return true;
  }

  /// Writes `change['description']` into the photo selected.
  Future<bool> describePhoto(final Map<String, Object?> change) async {
    final text = change['description'];
    if (text is! String) return false;
    if (_selectedPhoto(change) case (final photo, final file)?
        when photo.describable) {
      await compute(describeScreenshot, (
        file: file.path,
        before: file.statSync(),
        text: text.trim(),
        width: photo.width ?? 0,
        height: photo.height ?? 0,
      ));
      await refreshGallery();
      return true;
    }
    return false;
  }

  /// The fleet carrier of the player, see [CarrierTracker]. Only filled where
  /// the journal is read.
  final CarrierTracker carrierTracker = CarrierTracker();

  /// The carrier of [carrierTracker], from the server on clients - the
  /// `carrier` block of the game state.
  CarrierState get carrier => _carrierBlock.value;
  @visibleForTesting
  set carrier(final CarrierState value) => _carrierBlock.value = value;
  final _carrierBlock = StateBlock<CarrierState>(
    const CarrierState(),
    (v) => v.toJson(),
  );
  FleetCarrierSnapshot? fleetCarrier;

  final _carrierView = ValueNotifier<CarrierViewState>((
    carrier: const CarrierState(),
    snapshot: null,
    loading: true,
  ));

  /// Publishes carrier details and inventory together after a session change.
  ValueListenable<CarrierViewState> get carrierView => _carrierView;

  void setFleetCarrier(final FleetCarrierSnapshot? value) {
    if (_applyFleetCarrier(value?.toJson())) notifyListeners();
  }

  bool _applyFleetCarrier(final Object? json) {
    if (!_fleetCarrierBlock.update(json) &&
        (json != null || !carrier.isKnown)) {
      return false;
    }
    fleetCarrier = FleetCarrierSnapshot.tryFromJson(json);
    _setCarrier(
      fleetCarrier?.carrier ??
          CarrierState.tryFromJson(json) ??
          const CarrierState(),
    );
    return true;
  }

  final _fleetCarrierBlock = StateBlock<Object?>(null, (v) => v);

  void _setCarrier(final CarrierState value) => _carrierBlock.update(value);

  /// The bookmarks of the player. Kept in a file where the journal is read
  /// (see [BookmarkStore]); from the server on clients - the `bookmarks`
  /// block of the game state.
  List<Bookmark> get bookmarks => _bookmarksBlock.value.bookmarks;
  @visibleForTesting
  set bookmarks(final List<Bookmark> value) => _bookmarksBlock.value = (
    bookmarks: value,
    categories: bookmarkCategories,
  );

  /// The names of the bookmark categories, see `bookmarkCategoriesFromJson`.
  List<String?> get bookmarkCategories => _bookmarksBlock.value.categories;
  final _bookmarksBlock =
      StateBlock<({List<Bookmark> bookmarks, List<String?> categories})>(
        (bookmarks: const [], categories: bookmarkCategoriesFromJson(null)),
        (v) => {
          'bookmarks': [for (final b in v.bookmarks) b.toJson()],
          'categories': v.categories,
        },
      );

  /// Used instead of [BookmarkStore.instance] by tests.
  @visibleForTesting
  BookmarkStore? bookmarkStore;

  bool _setBookmarks(
    final List<Bookmark> value,
    final List<String?> categories,
  ) => _bookmarksBlock.update((bookmarks: value, categories: categories));

  /// Reads the bookmark file; clients have none, the server tells.
  Future<void> loadBookmarks() {
    if (EdnaAppSettings().mode == EdnaAppMode.client) return Future.value();
    return _changeBookmarks((store) => store.load());
  }

  Future<void> _changeBookmarks(
    final Future<void> Function(BookmarkStore store) change,
  ) async {
    final store = bookmarkStore ?? BookmarkStore.instance;
    await change(store);
    if (_setBookmarks(store.bookmarks, store.categories)) notifyListeners();
  }

  /// Does what a request about the bookmarks asks, see `BookmarkCommands`.
  Future<void> handleBookmark(final BookmarkRequestMessage request) =>
      _changeBookmarks((store) async {
        final p = request.params;
        final name = p['customName'];
        if (name != null && (name is! String || name.trim().isEmpty)) return;
        switch (request.op) {
          case BookmarkOp.remove:
            await store.remove('${p['id']}');
          case BookmarkOp.categories:
            if (p['names'] case final List<Object?> names) {
              await store.renameCategories(names);
            }
          case BookmarkOp.update:
            final comment = '${p['comment'] ?? ''}'.trim();
            await store.update(
              '${p['id']}',
              (old) => old.copyWith(
                customName: name as String?,
                comment: comment,
                clearComment: comment.isEmpty,
                category: _bookmarkCategory(p['category']),
              ),
            );
          case BookmarkOp.add:
            final kind = BookmarkKind.values.asNameMap()['${p['kind']}'];
            if (p['kind'] != null && kind == null) return;
            final made = bookmarkDestination(kind, p);
            if (made == null) return;
            final title =
                (name as String?) ??
                made.detail ??
                made.station ??
                made.body ??
                made.system;
            if (title == null || title.trim().isEmpty) return;
            final comment = '${p['comment'] ?? ''}'.trim();
            await store.add(
              made.copyWith(
                customName: title,
                comment: comment,
                clearComment: comment.isEmpty,
                category: _bookmarkCategory(p['category']),
              ),
            );
        }
      });

  /// Resolve the same destination for the button and the add command.
  Bookmark? bookmarkDestination(
    BookmarkKind? kind,
    Map<String, Object?> params,
  ) => params['here'] == true
      ? _bookmarkHere(kind, params)
      : _bookmarkOf(kind ?? BookmarkKind.system, params);

  /// A bookmark of where the player is, as [kind] asks: the system, the
  /// body they are near, the spot on its surface, a species there, or what
  /// they are docked at - station, settlement or construction
  /// site, as the journal tells. Without [kind], the spot if on a
  /// surface, else what they are docked at, else the system.
  Bookmark? _bookmarkHere(BookmarkKind? kind, final Map<String, Object?> p) {
    final address = currentGalaxySystem?.addressKey;
    if (address == null || !bookmarkAddressPattern.hasMatch(address)) {
      return null;
    }
    final status = PlayerJournal().status;
    final approached = systemMap?.approachedBody;
    final body = status.bodyName ?? approached?.name;
    final bodyId = approached?.name == body ? approached?.id : null;
    final onSurface =
        status.hasLatLong &&
        status.latitude != null &&
        status.longitude != null;
    final (String?, String?, int?)? dockedAt = !status.docked
        ? null
        : docked != null
        ? (
            docked!.localised('StationName'),
            docked!.stationtype,
            docked!.marketid,
          )
        : location?.docked == true
        ? (
            location!.localised('StationName'),
            location!.stationtype,
            location!.marketid,
          )
        : null;
    kind ??= onSurface
        ? BookmarkKind.surface
        : dockedAt != null
        ? BookmarkKind.station
        : BookmarkKind.system;
    if (kind.isStation) {
      if (dockedAt == null) return null;
      kind = stationBookmarkKind(dockedAt.$2, dockedAt.$1);
      if (kind == null) return null;
    }
    final detail = '${p['detail'] ?? ''}'.trim();
    final spot = kind == BookmarkKind.surface || kind == BookmarkKind.organic;
    if ((kind == BookmarkKind.body && body == null) ||
        (spot && !onSurface) ||
        (kind == BookmarkKind.organic && detail.isEmpty) ||
        kind == BookmarkKind.ring ||
        kind == BookmarkKind.codex) {
      return null;
    }
    final placeOnly = kind == BookmarkKind.system || kind.isStation;
    return Bookmark(
      id: spot
          ? DateTime.now().microsecondsSinceEpoch.toString()
          : _bookmarkId(kind, address, dockedAt?.$3, bodyId, body, null),
      type: kind,
      systemAddress: address,
      system: currentGalaxySystem?.name,
      station: kind.isStation ? dockedAt?.$1 : null,
      marketId: kind.isStation ? dockedAt?.$3 : null,
      body: placeOnly ? null : body,
      bodyId: placeOnly ? null : bodyId,
      latitude: spot ? status.latitude : null,
      longitude: spot ? status.longitude : null,
      planetRadius: spot ? status.planetRadius : null,
      detail: kind == BookmarkKind.organic ? detail : null,
    );
  }

  /// A bookmark of what a page shows: params `systemAddress`, `systemName`,
  /// and as the kind needs `station`, `marketId`, `body`, `bodyId`,
  /// `detail`, `lat`, `lon`, `radius`.
  static Bookmark? _bookmarkOf(
    final BookmarkKind kind,
    final Map<String, Object?> p,
  ) {
    final address = p['systemAddress'];
    if (address is! String || !bookmarkAddressPattern.hasMatch(address)) {
      return null;
    }
    String? text(final String key) {
      final value = p[key] is String ? (p[key] as String).trim() : '';
      return value.isEmpty ? null : value;
    }

    int? integer(final String key) =>
        p[key] is num ? (p[key] as num).toInt() : null;
    double? decimal(final String key) =>
        p[key] is num ? (p[key] as num).toDouble() : null;
    final marketId = integer('marketId');
    final body = text('body');
    final bodyId = integer('bodyId');
    final detail = text('detail');
    final latitude = decimal('lat');
    final longitude = decimal('lon');
    if ((kind.isStation && marketId == null) ||
        ((kind == BookmarkKind.body || kind == BookmarkKind.ring) &&
            body == null) ||
        (kind == BookmarkKind.organic && (body == null || detail == null)) ||
        (kind == BookmarkKind.codex && detail == null) ||
        (kind == BookmarkKind.surface &&
            (body == null || latitude == null || longitude == null))) {
      return null;
    }
    return Bookmark(
      id: kind == BookmarkKind.surface
          ? DateTime.now().microsecondsSinceEpoch.toString()
          : _bookmarkId(kind, address, marketId, bodyId, body, detail),
      type: kind,
      systemAddress: address,
      system: text('systemName'),
      station: kind.isStation ? text('station') : null,
      marketId: kind.isStation ? marketId : null,
      body: kind.isStation ? null : body,
      bodyId: kind.isStation ? null : bodyId,
      detail: detail,
      latitude: latitude,
      longitude: longitude,
      planetRadius: decimal('radius'),
    );
  }

  /// One bookmark per thing: bookmarking it again replaces it.
  static String _bookmarkId(
    final BookmarkKind kind,
    final String address,
    final int? marketId,
    final int? bodyId,
    final String? body,
    final String? detail,
  ) => switch (kind) {
    BookmarkKind.system => 'system:$address',
    _ when kind.isStation => 'market:$marketId',
    _ => [kind.name, address, bodyId ?? body, ?detail].join(':'),
  };

  static int _bookmarkCategory(final Object? value) =>
      value is int && value >= 0 && value < bookmarkCategoryCount ? value : 0;

  /// Other commanders the player met, and which of them are hostile, see
  /// [HostileTracker]. Only filled where the journal is read, which keeps
  /// them in `commanders.db`.
  final HostileTracker hostileTracker = HostileTracker();
  Future<void>? _commanderDb;

  /// The report of [hostileTracker], from the server on clients - the
  /// `hostiles` block of the game state.
  HostileReport get hostiles => _hostilesBlock.value;
  final _hostilesBlock = StateBlock<HostileReport>(
    const HostileReport(),
    (v) => v.toJson(),
  );

  void _setHostiles(final HostileReport value) => _hostilesBlock.update(value);

  /// Takes the `Friends` events of journals the import read anew, see
  /// `VisitedSystems.importAtStartup` and [HostileTracker.takeOldFriends]:
  /// once the commander database is open, so that it does not bring back
  /// a friend these events say was lost.
  Future<void> takeOldFriends(final List<Map<String, dynamic>> events) async {
    await _openCommanderDb();
    if (hostileTracker.takeOldFriends(events)) {
      _setHostiles(hostileTracker.report);
      notifyListeners();
    }
  }

  /// Opens the commander database once, for the instance reading the journal.
  Future<void> _openCommanderDb() => _commanderDb ??= () async {
    final db = await CommanderDb.open(ednaDataFile('commanders.db'));
    if (db != null && await hostileTracker.attach(db)) {
      _setHostiles(hostileTracker.report);
      notifyListeners();
    }
  }();

  /// The Resource Extraction Sites the journal told of, see
  /// [ResSightingTracker]: what the journal import keeps in `galaxy.db` (its
  /// `res` table, see `ResStore`) where the journal is read, and what this
  /// session saw since; from the server on clients - the `resSightings`
  /// block of the game state.
  final ResSightingTracker resSightingTracker = ResSightingTracker();
  List<ResSighting> get resSightings => _resSightingsBlock.value;
  final _resSightingsBlock = StateBlock<List<ResSighting>>(
    const [],
    (v) => [for (final s in v) s.toJson()],
  );
  Future<void>? _resStoreOpening;

  void _setResSightings(final List<ResSighting> value) =>
      _resSightingsBlock.update(value);

  /// Reads the RES `galaxy.db` keeps, for the instance reading the
  /// journal: now, and whenever the journal import kept more.
  Future<void> _openResStore() => _resStoreOpening ??= () async {
    Future<void> reload() async {
      resSightingTracker.load(await readResSightings());
      _setResSightings(resSightingTracker.sightings);
      notifyListeners();
    }

    resSightingChanges.addListener(() => unawaited(reload()));
    await reload();
  }();

  /// Clears hostile commanders, as the player (or a client) asks.
  void handleHostile(final HostileRequestMessage request) {
    final now = DateTime.now().toUtc();
    final changed = switch (request.op) {
      HostileOp.clear => hostileTracker.clear('${request.params['name']}', now),
      HostileOp.clearAll => hostileTracker.clearAll(now),
    };
    if (!changed) return;
    _setHostiles(hostileTracker.report);
    notifyListeners();
  }

  /// The route plotted at Spansh, advanced by the jumps of the player, see
  /// [PlannedRouteTracker]. Kept where the journal is read; from the server on
  /// clients - the `plannedRoute` block of the game state.
  final PlannedRouteTracker plannedTracker = PlannedRouteTracker();
  PlannedRoute get plannedRoute => _plannedBlock.value.route;

  /// Whether a route is being plotted, and why the last plot failed.
  bool get plannerBusy => _plannedBlock.value.busy;
  String? get plannerError => _plannedBlock.value.error;
  final _plannedBlock =
      StateBlock<({PlannedRoute route, bool busy, String? error})>((
        route: const PlannedRoute(),
        busy: false,
        error: null,
      ), (v) => [v.route.toJson(), v.busy, v.error]);

  void _setPlanned(
    final PlannedRoute route, {
    final bool busy = false,
    final String? error,
  }) => _plannedBlock.update((route: route, busy: busy, error: error));

  /// Does what a request about the planned route asks, see `PlannerCommands`.
  Future<void> handlePlanner(final PlannerRequestMessage request) async {
    final p = request.params;
    switch (request.op) {
      case PlannerOp.clear:
        plannedTracker.clear();
        _setPlanned(const PlannedRoute());
      case PlannerOp.copyNext:
        final next = plannedTracker.route.next?.system;
        if (next != null) await Clipboard.setData(ClipboardData(text: next));
        return;
      case PlannerOp.plot:
        final to = '${p['to'] ?? ''}'.trim();
        final from =
            '${p['from'] ?? fsdJump?.starsystem ?? location?.starsystem ?? ''}'
                .trim();
        final range = (p['range'] as num?)?.toDouble() ?? ship?.maxJumpRange;
        final efficiency = ((p['efficiency'] as num?)?.toInt() ?? 60).clamp(
          1,
          100,
        );
        final old = plannedTracker.route;
        if (to.isEmpty || from.isEmpty || range == null || range <= 0) {
          _setPlanned(
            old,
            error: to.isEmpty
                ? 'No destination.'
                : from.isEmpty
                ? 'The current system is not known.'
                : 'The jump range is not known.',
          );
          notifyListeners();
          return;
        }
        _setPlanned(old, busy: true);
        notifyListeners();
        try {
          final result = await RemoteData.instance.get(DataKind.spanshRoute, {
            'route': 'neutron',
            'form': {
              'from': from,
              'to': to,
              'range': range,
              'efficiency': efficiency,
            },
          });
          final route = PlannedRoute.fromSpansh(
            result,
            range: range,
            efficiency: efficiency,
          );
          if (route == null || route.isEmpty) {
            _setPlanned(old, error: 'Spansh found no route.');
          } else {
            plannedTracker.set(route);
            _setPlanned(route);
          }
        } on Object catch (error) {
          _setPlanned(old, error: '$error');
        }
    }
    notifyListeners();
  }

  /// Vouchers to redeem and fines and bounties to pay, see [CrimeTracker].
  /// Only filled where the journal is read.
  final CrimeTracker crimeTracker = CrimeTracker();

  /// The sheet of [crimeTracker], from the server on clients - the `crime`
  /// block of the game state.
  CrimeSheet get crime => _crimeBlock.value;
  final _crimeBlock = StateBlock<CrimeSheet>(
    const CrimeSheet(),
    (v) => v.toJson(),
  );

  void _setCrime(final CrimeSheet value) => _crimeBlock.update(value);

  /// The route the player plotted, see [NavRouteTracker]; from the server on
  /// clients - the `route` block of the game state.
  final NavRouteTracker navRouteTracker = NavRouteTracker();
  NavRoute get navRoute => NavRouteService.instance.route.value;
  List<RouteStop>? _pendingNavRouteFile;

  /// Publishes a fresh NavRoute.json snapshot, including file removal.
  void setNavRouteFile(final List<RouteStop> stops) {
    if (_isLoading) {
      _pendingNavRouteFile = stops;
      return;
    }
    if (_applyNavRouteFile(stops)) notifyListeners();
  }

  bool _applyNavRouteFile(final List<RouteStop> stops) {
    final current = jumpLog.current;
    navRouteTracker.setStops(
      stops,
      address: current?.address,
      name: current?.name,
    );
    return _setNavRoute(navRouteTracker.route);
  }

  void _applyPendingNavRouteFile() {
    if (_pendingNavRouteFile case final stops?) {
      _pendingNavRouteFile = null;
      _applyNavRouteFile(stops);
    }
  }

  bool _setNavRoute(final NavRoute value) =>
      NavRouteService.instance.publish(value);

  /// What the player mined, see [MiningTracker]; from the server on clients -
  /// the `mining` block of the game state.
  final MiningTracker miningTracker = MiningTracker();
  MiningSession get mining => _miningBlock.value;
  final _miningBlock = StateBlock<MiningSession>(
    const MiningSession(),
    (v) => v.toJson(),
  );

  void _setMining(final MiningSession value) => _miningBlock.update(value);

  /// The community goals the player joined, see [CommunityGoalTracker]; from
  /// the server on clients - the `communityGoals` block of the game state.
  final CommunityGoalTracker communityGoalTracker = CommunityGoalTracker();
  List<CommunityGoal> get communityGoals => _communityGoalsBlock.value;
  final _communityGoalsBlock = StateBlock<List<CommunityGoal>>(
    const [],
    (v) => [for (final g in v) g.toJson()],
  );

  void _setCommunityGoals(final List<CommunityGoal> value) =>
      _communityGoalsBlock.update(value);

  /// The notable events of the session, see [FeedTracker]. Only filled where
  /// the journal is read.
  final FeedTracker feedTracker = FeedTracker();

  /// The feed, oldest first: from [feedTracker], and from the server on
  /// clients - the `feed` block of the game state.
  List<FeedEntry> feed = const [];
  int _feedLastId = 0;

  /// How many entries of the feed reach clients: the newest.
  static const int feedSent = 100;

  void _setFeed(final List<FeedEntry> value) {
    final last = value.isEmpty ? 0 : value.last.id;
    if (last == _feedLastId &&
        value.length == feed.length &&
        value.indexed.every(
          (item) =>
              item.$2.isConvertingScreenshot ==
              feed[item.$1].isConvertingScreenshot,
        )) {
      return;
    }
    _feedLastId = last;
    feed = value;
  }

  /// Looks once a minute for missions running out, see
  /// [FeedTracker.checkMissions].
  Timer? _missionCheck;

  /// Runs [_checkMissions] once a minute while there are missions - and only
  /// then, so that no timer runs for nothing.
  void _watchMissions() {
    if (missions.isEmpty) {
      _missionCheck?.cancel();
      _missionCheck = null;
    } else {
      _missionCheck ??= Timer.periodic(
        const Duration(minutes: 1),
        (_) => _checkMissions(),
      );
    }
  }

  void _checkMissions() {
    if (_isLoading) return;
    if (feedTracker.checkMissions(missions, DateTime.now())) {
      _setFeed(feedTracker.entries);
      notifyListeners();
    }
  }

  /// What the journal says about the wing of the player, see [WingTracker].
  /// Only filled where the journal is read.
  final WingTracker wingTracker = WingTracker();

  /// The landing pad the station assigned, until the player docked, see
  /// [DockingTracker].
  final DockingTracker dockingTracker = DockingTracker();

  /// The latest journal import may have identified the assigned port.
  Future<void> resolveDockingStation(
    Future<String?> Function(int) lookup,
  ) async {
    try {
      if (await dockingTracker.resolveStationType(lookup)) {
        notifyListeners();
      }
    } catch (error) {
      app.log(
        'Could not read the station type',
        name: 'Docking',
        level: 900,
        error: error,
      );
    }
  }

  /// What the journal says was written in the chat, see [ChatLog].
  final ChatLog chatLog = ChatLog();

  /// The chat of the session, oldest first: from [chatLog], and from the
  /// server on clients.
  List<ChatMessage> get chat => _chatBlock.value;
  @visibleForTesting
  set chat(final List<ChatMessage> value) => _chatBlock.value = value;
  final _chatBlock = StateBlock<List<ChatMessage>>(
    const [],
    (v) => [for (final m in v) m.toJson()],
  );

  void _setChat(final List<ChatMessage> value) => _chatBlock.update(value);

  /// The wing the player is in, `null` while in none: taken from
  /// [wingTracker], and from the server on clients.
  Wing? get wing => _wingBlock.value;
  final _wingBlock = StateBlock<Wing?>(null, (v) => v?.toJson());

  void _setWing(final Wing? value) => _wingBlock.update(value);

  /// Last confirmed positions of the current commander's stored ships and
  /// Fleet Carrier, including those reported in earlier journal sessions.
  List<FleetLocation> get fleetLocations => _fleetLocationsBlock.value;
  final _fleetLocationsBlock = StateBlock<List<FleetLocation>>(
    const [],
    (v) => [for (final item in v) item.toJson()],
  );

  void setFleetLocations(final List<FleetLocation> locations) {
    if (_replaceFleetLocations(locations)) notifyListeners();
  }

  bool _replaceFleetLocations(final List<FleetLocation> locations) =>
      _fleetLocationsBlock.update(locations);

  /// Where the player is and has been: made by `GalaxyService` where the
  /// journal is read, taken over from the server on clients.
  GalaxyMap? get galaxyMap => _galaxyMapBlock.value;
  @visibleForTesting
  set galaxyMap(final GalaxyMap? value) => _galaxyMapBlock.value = value;
  final _galaxyMapBlock = StateBlock<GalaxyMap?>(null, (v) => v?.toJson());

  void setGalaxyMap(final GalaxyMap? map) {
    if (_galaxyMapBlock.update(map)) notifyListeners();
  }

  /// The system the player is in and its bodies: made by `SystemMapService`
  /// where the journal is read, taken over from the server on clients.
  SystemMap? get systemMap => _systemMapBlock.value;
  final _systemMapBlock = StateBlock<SystemMap?>(null, (v) => v?.toJson());

  /// Publish a restored survey with its map in a single game state change.
  void setSystemMap(final SystemMap? map, {SystemSurvey? restored}) {
    final surveyed = restored != null && _surveyBlock.update(restored);
    if (_systemMapBlock.update(map) || surveyed) notifyListeners();
  }

  /// Whether the state is not known yet: from the start of the app until the
  /// journal was read up to its end (or the server told its state). Pages
  /// showing the state of the game wait for it - shown earlier they would
  /// show a game which ended long ago.
  bool _isLoading = true;
  bool get isLoading => _isLoading;

  /// Ends [_isLoading] once the journal stopped coming in a burst: the replay
  /// of the log file is over, see [_applyEvent].
  Timer? _settleTimer;

  /// Whether the source sent any event since [listenTo].
  bool _anyEvent = false;

  /// Whether the source marks the last event of its replay, see
  /// [PlayerJournalEventRecord.endsReplay]; for other sources the end of the
  /// replay is when the burst of events is over, see [_settleDelay].
  bool _replayMarked = false;

  /// The version of the running game as the journal's file header names it,
  /// `null` while the game is not known to run. Announced via mDNS.
  final ValueNotifier<String?> gameVersion = ValueNotifier<String?>(null);

  /// The file header and the `LoadGame` of the running game, `null` while
  /// none is known: what `Telemetry` tells of the game.
  PlayerJournalFileheaderEventRecord? fileheader;
  PlayerJournalLoadGameEventRecord? loadGame;

  /// The last music track reported for the current game session.
  String? get musicTrack => _isGameRunning && !_isLoading ? _musicTrack : null;
  String? _musicTrack;

  // The last commander record remains available between play sessions.
  bool _commanderActive = false;
  bool get hasActiveCommander =>
      _isGameRunning && !_isLoading && _commanderActive;

  bool _isGameRunning = true;
  bool get isGameRunning => _isGameRunning;

  /// How long the journal has to be quiet for its replay to count as over.
  static const Duration _settleDelay = Duration(milliseconds: 500);

  /// A game which crashed or was killed writes no `Shutdown`: its log just
  /// ends. While the journal says the game runs, this looks every
  /// [processCheckInterval] whether it really does - see [_checkGameAlive].
  Timer? _processCheck;
  bool _checkingProcess = false;

  /// Whether the game process runs, see `isGameProcessRunning`; replaced by
  /// tests.
  @visibleForTesting
  static Future<bool?> Function() gameProcessCheck = isGameProcessRunning;

  /// Whether the status file of the game is old for the crash check: a minute
  /// is enough here - shorter than `Status.staleAfter` - because the process
  /// being gone is checked too, and a frozen game still has its process.
  /// Replaced by tests.
  @visibleForTesting
  static bool Function() statusStale = () =>
      !PlayerJournal().hasLocalStatus ||
      PlayerJournal().status.age > const Duration(minutes: 1);

  @visibleForTesting
  static Duration processCheckInterval = const Duration(seconds: 15);

  SessionStorage._internal() {
    _watchBlocks();
    StateSections.instance.register(
      StateSection(
        name: 'gameSession',
        produce: () => {
          'active': hasActiveCommander,
          'music': ?musicTrack,
          'asOf': ?asOf?.toUtc().toIso8601String(),
        },
        apply: (json) {
          _serverAsOf = json is Map
              ? DateTime.tryParse('${json['asOf']}')
              : null;
          _commanderActive = json is Map
              ? json['active'] == true
              : commander != null;
          _musicTrack = json is Map ? json['music'] as String? : null;
        },
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'hyperspace',
        produce: () => hyperspaceJump == null
            ? null
            : {
                ...hyperspaceJump!.toJson(),
                'exploration': ?jumpExploration?.toJson(),
              },
        apply: (json) {
          _hyperspace.jump = HyperspaceLeg.tryFromJson(json);
          if (json is Map && hyperspaceJump != null) {
            _hyperspace.exploration = JumpExploration.tryFromJson(
              json['exploration'],
            );
          }
        },
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'missions',
        produce: () => _missionsBlock.json,
        apply: (json) => _setMissions(Mission.listFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'ship',
        produce: () => _shipBlock.json,
        apply: (json) => _setShip(ShipLoadout.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'fleet',
        produce: () => fleet.isEmpty ? null : _fleetBlock.json,
        apply: (json) => _setFleet(Fleet.tryFromJson(json) ?? const Fleet()),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'fleetLocations',
        produce: () =>
            fleetLocations.isEmpty ? null : _fleetLocationsBlock.json,
        apply: (json) =>
            _replaceFleetLocations(FleetLocation.listFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'survey',
        produce: () => survey.isEmpty ? null : _surveyBlock.json,
        apply: (json) => _setSurvey(SystemSurvey.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'bodyPrediction',
        produce: () => bodyPrediction?.toJson(),
        apply: (json) => _setBodyPrediction(HonkPrediction.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'earnings',
        produce: () => earnings.isEmpty ? null : _earningsBlock.json,
        apply: (json) => _setEarnings(EarningsState.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'colonisation',
        produce: () => colonisation.isEmpty ? null : _colonisationBlock.json,
        apply: (json) => _setColonisation(ColonisationState.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'powerplay',
        produce: () => powerplay.isEmpty ? null : _powerplayBlock.json,
        apply: (json) => _setPowerplay(PowerplayState.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'exploration',
        produce: () => exploration.isEmpty ? null : _explorationBlock.json,
        apply: (json) => _setExploration(ExplorationState.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'codexLog',
        produce: () => codexLog.isEmpty ? null : _codexLogBlock.json,
        apply: (json) => _setCodexLog(CodexLog.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'station',
        produce: () => station.isEmpty ? null : _stationBlock.json,
        apply: (json) => _setStation(
          StationServices.tryFromJson(json) ?? const StationServices(),
        ),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'shipMaterials',
        produce: () => shipMaterials.isEmpty ? null : _shipMaterialsBlock.json,
        apply: (json) => _setShipMaterials(MaterialTracker.listFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'locker',
        produce: () => locker.isEmpty ? null : _lockerBlock.json,
        apply: (json) =>
            _setLocker(LockerState.tryFromJson(json) ?? const LockerState()),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'localNews',
        produce: () => localNews.isEmpty ? null : _localNewsBlock.json,
        apply: (json) => _setLocalNews(
          LocalNewsState.tryFromJson(json) ?? const LocalNewsState(),
        ),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'edcas',
        produce: () => EdnaAppSettings().edcasFetchData ? true : null,
        apply: (json) => _edcasOnServer = json == true,
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'spanshColonies',
        produce: () => EdnaAppSettings().spanshColonies ? true : null,
        apply: (json) => _coloniesOnServer = json == true,
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'edastro',
        produce: () => EdnaAppSettings().edastroFetchData ? true : null,
        apply: (json) => _edastroOnServer = json == true,
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'gallery',
        produce: () => gallery.isEmpty
            ? null
            : [for (final e in gallery.take(100)) e.toJson()],
        apply: (json) => _setGallery(GalleryEntry.listFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'carrier',
        produce: () =>
            fleetCarrier?.toJson() ??
            (carrier.isKnown ? _carrierBlock.json : null),
        apply: _applyFleetCarrier,
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'bookmarks',
        produce: () =>
            bookmarks.isEmpty && bookmarkCategories.every((n) => n == null)
            ? null
            : _bookmarksBlock.json,
        apply: (json) => _setBookmarks(
          Bookmark.listFromJson(json is Map ? json['bookmarks'] : json),
          bookmarkCategoriesFromJson(json is Map ? json['categories'] : null),
        ),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'plannedRoute',
        produce: () =>
            plannedRoute.isEmpty && !plannerBusy && plannerError == null
            ? null
            : {
                'route': plannedRoute.toJson(),
                if (plannerBusy) 'busy': true,
                'error': ?plannerError,
              },
        apply: (json) {
          final m = json is Map ? json : const {};
          _setPlanned(
            PlannedRoute.tryFromJson(m['route']) ?? const PlannedRoute(),
            busy: m['busy'] == true,
            error: m['error'] is String ? m['error'] as String : null,
          );
        },
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'edsmUpload',
        produce: () => EdsmJournalUpload.instance.isRunning
            ? EdsmJournalUpload.instance.status.toJson()
            : null,
        apply: (json) =>
            serverEdsmUploadStatus.value = EdsmUploadStatus.tryFromJson(json),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'serviceHealth',
        produce: ServiceHealth.instance.toJson,
        apply: ServiceHealth.instance.applyJson,
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'capi',
        produce: () => _capiBlock.json,
        apply: (json) => _capiBlock.update(CapiState.tryFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'eddnUpload',
        produce: () => EddnUpload.instance.isRunning
            ? EddnUpload.instance.status.toJson()
            : null,
        apply: (json) =>
            serverEddnUploadStatus.value = EddnUploadStatus.tryFromJson(json),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'galaxyPosition',
        produce: () => (_serverGalaxyPosition ?? jumpLog.current)?.toJson(),
        apply: (json) => _serverGalaxyPosition = GalaxySystem.tryFromJson(json),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'route',
        produce: () => navRoute.isEmpty ? null : navRoute.toJson(),
        apply: NavRouteService.instance.applySnapshot,
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'resSightings',
        produce: () => resSightings.isEmpty ? null : _resSightingsBlock.json,
        apply: (json) => _setResSightings([
          if (json is List)
            for (final s in json) ?ResSighting.tryFromJson(s),
        ]),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'mining',
        produce: () =>
            mining.isEmpty && mining.site == null ? null : _miningBlock.json,
        apply: (json) => _setMining(
          MiningSession.tryFromJson(json) ?? const MiningSession(),
        ),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'communityGoals',
        produce: () =>
            communityGoals.isEmpty ? null : _communityGoalsBlock.json,
        apply: (json) => _setCommunityGoals(CommunityGoal.listFromJson(json)),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'hostiles',
        produce: () => hostiles.isEmpty ? null : _hostilesBlock.json,
        apply: (json) => _setHostiles(
          HostileReport.tryFromJson(json) ?? const HostileReport(),
        ),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'crime',
        produce: () => crime.isEmpty ? null : _crimeBlock.json,
        apply: (json) =>
            _setCrime(CrimeSheet.tryFromJson(json) ?? const CrimeSheet()),
      ),
    );
    StateSections.instance.register(
      StateSection(
        name: 'feed',
        produce: () => [
          for (final e
              in feed.length > feedSent
                  ? feed.sublist(feed.length - feedSent)
                  : feed)
            e.toJson(),
        ],
        apply: (json) => _setFeed(FeedEntry.listFromJson(json)),
      ),
    );
  }

  /// The records which make up the state of the session, i.e. what
  /// [GameStateMessage]s carry to clients.
  Iterable<PlayerJournalEventRecord> get stateRecords =>
      <PlayerJournalEventRecord?>[
        commander,
        statistics,
        progress,
        rank,
        materials,
        location,
        docked,
        fsdJump,
      ].whereType<PlayerJournalEventRecord>();

  /// Folds the events of [source] into the state of the session.
  void listenTo(PlayerJournalEventRecordSource source) {
    _subscription?.cancel();
    _journalSource = source;
    _hyperspace.clear();
    _commanderActive = false;
    _musicTrack = null;
    tracker.clear();
    jumpLog.clear();
    _serverGalaxyPosition = null;
    cargoTracker.clear();
    commanderTracker.clear();
    _setCmdr(null);
    _clearPlayer();
    shipTracker.clear();
    _fleetManifest = null;
    _combineFleet();
    _replaceFleetLocations(const []);
    stationTracker.clear();
    _setStation(const StationServices());
    explorationTracker.clear();
    _setExploration(const ExplorationState());
    earningsTracker.clear();
    _setEarnings(const EarningsState());
    colonisationTracker.clear();
    _setColonisation(const ColonisationState());
    powerplayTracker.clear();
    _setPowerplay(const PowerplayState());
    factionWatch.clear();
    surveyTracker.clear();
    _setSurvey(const SystemSurvey());
    _clearBodyPrediction();
    _setShip(null);
    localNewsTracker.clear();
    _setLocalNews(const LocalNewsState());
    screenshots.clearContext();
    _stopGallery();
    _setGallery(const []);
    plannedTracker.clear();
    _setPlanned(const PlannedRoute());
    carrierTracker.clear();
    _applyFleetCarrier(null);
    _setCarrier(const CarrierState());
    // The bookmarks are not in the journal: they are read from their file.
    unawaited(loadBookmarks());
    // Nor what was logged in the codex in earlier sessions.
    codexTracker.clear();
    _setCodexLog(const CodexLog());
    if (!kIsWeb && source is LocalPlayerJournalEventRecordSource) {
      unawaited(_loadCodexLog(source));
      // The factions at the last visits.
      unawaited(_loadFactionWatch());
    }
    feedTracker.clear();
    _setFeed(const []);
    crimeTracker.clear();
    _setCrime(const CrimeSheet());
    hostileTracker.resetSession();
    _setHostiles(hostileTracker.report);
    // Only the instance which reads the journal remembers commanders.
    if (!kIsWeb && source is LocalPlayerJournalEventRecordSource) {
      unawaited(_openCommanderDb());
      unawaited(_openResStore());
    }
    navRouteTracker.clear();
    _pendingNavRouteFile = null;
    _setNavRoute(const NavRoute());
    miningTracker.clear();
    _setMining(const MiningSession());
    communityGoalTracker.clear();
    _setCommunityGoals(const []);
    _missionCheck?.cancel();
    _missionCheck = null;
    wingTracker.clear();
    dockingTracker.clear();
    chatLog.clear();
    _setChat(const []);
    _setWing(null);
    _isLoading = true;
    _isGameRunning = true;
    _anyEvent = false;
    reported.reset();
    _reportedAt = null;
    _position = null;
    _unsaved.clear();
    _replayRead = false;
    _restoredAt = null;
    _replayMarked = source is LocalPlayerJournalEventRecordSource;
    _deferred.clear();
    // Paired clients need the gallery even if the current log has no photos.
    if (_replayMarked) {
      final directory = picturesDirectory();
      if (directory != null) {
        _galleryWatcher = GalleryWatcher(directory, refreshGallery);
      }
      _publish(_setGallery, () => unawaited(refreshGallery()));
    }
    _settleTimer?.cancel();
    _processCheck?.cancel();
    _processCheck = null;
    notifyListeners();
    trackerChanges.value++;

    PlayerJournal().removeListener(_onStatus);
    PlayerJournal().addListener(_onStatus);
    final events = source.commanderEvents(
      onSkipped: (record) {
        _keep(record);
        // The final line of a replay can itself be a remote Location.
        if (record.endsReplay) _finishLoading();
      },
    );
    _subscription = events.listen(
      _onEvent,
      onError: (error) {
        debugPrint('Error in SessionStorage stream: $error');
        if (_isLoading) _finishLoading();
      },
      onDone: () {
        if (_isLoading) _finishLoading();
        _processCheck?.cancel();
        _processCheck = null;
        _isLoading = false;
        _isGameRunning = false;
        _hyperspace.clear();
        _clearBodyPrediction();
        gameVersion.value = null;
        fileheader = null;
        loadGame = null;
        notifyListeners();
      },
    );

    // No journal to read at all: then no game is running either.
    Timer(const Duration(seconds: 2), () {
      if (_isLoading && !_anyEvent && !_replayRead) {
        if (_playerIsKept) {
          _isGameRunning = false;
          _finishLoading();
          return;
        }
        _applyPendingNavRouteFile();
        if (_replayMarked) unawaited(refreshGallery());
        _isLoading = false;
        _isGameRunning = false;
        notifyListeners();
      }
    });
  }

  /// The session of the game is over: by `Shutdown`, or because the game is
  /// gone, see [_checkGameAlive].
  void _endSession() {
    _processCheck?.cancel();
    _processCheck = null;
    _isGameRunning = false;
    _hyperspace.clear();
    _commanderActive = false;
    _musicTrack = null;
    _clearBodyPrediction();
    gameVersion.value = null;
    fileheader = null;
    loadGame = null;
    wingTracker.clear();
    dockingTracker.clear();
    _setWing(null);
    notifyListeners();
  }

  /// Looks after the game process while the journal says the game runs, see
  /// [_checkGameAlive]. Only where the journal is read.
  void _watchGameProcess() {
    if (_processCheck != null || _subscription == null || !_isGameRunning) {
      return;
    }
    _processCheck = Timer.periodic(
      processCheckInterval,
      (_) => unawaited(_checkGameAlive()),
    );
  }

  /// Ends the session if the game is gone without `Shutdown` - crashed or
  /// killed: its process does not run, and its status file is old. Both, so
  /// that neither a journal read from another machine (no process here) nor
  /// a game idling in a station (no new status) is taken for gone.
  Future<void> _checkGameAlive() async {
    if (_checkingProcess || !_isGameRunning || _isLoading) return;
    if (_subscription == null) return;
    _checkingProcess = true;
    try {
      final running = await gameProcessCheck();
      if (running == false &&
          statusStale() &&
          _isGameRunning &&
          !_isLoading &&
          _subscription != null) {
        debugPrint('E.D.N.A.: the game is gone without Shutdown.');
        _endSession();
      }
    } finally {
      _checkingProcess = false;
    }
  }

  /// Lets the live Status.json correct the wing, see
  /// [WingTracker.applyStatus]. Only where the journal is read, and only once
  /// it was read up to its end.
  void _onStatus() {
    final journal = PlayerJournal();
    if (_subscription == null || _isLoading) return;
    final status = journal.status;
    var changed = _hyperspace.applyStatus(status);
    if (changed) trackerChanges.value++;
    if (!journal.hasLocalStatus || !status.online) {
      if (changed) notifyListeners();
      return;
    }
    if (wingTracker.applyStatus(inWing: status.inWing)) {
      _setWing(wingTracker.wing);
      changed = true;
    }
    if (feedTracker.applyStatus(
      inDanger: status.inDanger,
      beingInterdicted: status.beingInterdicted,
      lowFuel: status.lowFuel,
    )) {
      _setFeed(feedTracker.entries);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Takes over the state of the session from the server [state] describes,
  /// replacing whatever was known before; `null` while the server cannot be
  /// reached, which leaves no session known at all.
  void applyServerState(GameStateMessage? state) {
    _honkTracker.clear();
    PlayerJournal().removeListener(_onStatus);
    _deferred.clear();
    _anyEvent = false;
    _missionCheck?.cancel();
    _settleTimer?.cancel();
    _processCheck?.cancel();
    _processCheck = null;
    _subscription?.cancel();
    _subscription = null;
    _restoredAt = null;
    if (state == null) {
      clear();
      return;
    }
    _clearRecords();
    jumpLog.clear();
    for (final document in state.journal.values) {
      _store(PlayerJournalEventRecord.fromJson(document));
    }
    _isLoading = state.loading;
    _isGameRunning = state.running;
    _systemMapBlock.value = SystemMap.tryFromJson(state.system);
    _galaxyMapBlock.value = GalaxyMap.tryFromJson(state.galaxy);
    _cargoBlock.value = CargoHold.tryFromJson(state.cargo);
    _setWing(Wing.tryFromJson(state.wing));
    _setCmdr(Commander.tryFromJson(state.cmdr));
    _setChat(ChatLog.messagesFromJson(state.chat));
    StateSections.instance.applyAll(state.sections);
    ServerStatus.instance.applyFromServer(state.edServer);
    gameVersion.value = state.gameVersion;
    // The colours of the HUD are those of the machine the game runs on, and
    // are remembered for the next start, until the server tells again.
    HudColors().applyJson(state.hud);
    EdnaAppSettings().rememberedHud = state.hud;
    notifyListeners();
  }

  /// Takes [event] into the session. A journal event with fields of an
  /// unexpected shape must not stop the session: whatever it breaks is
  /// reported once per event name, and the next event is taken as usual.
  void _onEvent(final PlayerJournalEventRecord event) {
    _keep(event);
    try {
      _applyEvent(event);
    } on Object catch (error, stack) {
      PlayerJournalEventRecord.warnOnce(
        'session:${event.event}',
        'Journal event "${event.event}" could not be taken into the session: '
            '$error\n$stack',
      );
      notifyListeners();
    }
  }

  void _applyEvent(final PlayerJournalEventRecord event) {
    _anyEvent = true;
    if (isRestored &&
        (event is PlayerJournalCommanderEventRecord ||
            event is PlayerJournalLoadGameEventRecord ||
            event.event == 'NewCommander')) {
      _dropRestored();
    }
    reported.onEvent(event.event);
    _reportedAt = event.timestamp;
    final conversion = screenshots.onJournalEvent(event, loading: _isLoading);
    // Sources which do not mark the end of the replay: the state is known
    // once the burst of the replay is over - not with its first events, the
    // game might have ended since.
    if (_isLoading && !_replayMarked) {
      _settleTimer?.cancel();
      _settleTimer = Timer(_settleDelay, () {
        if (_isLoading) _finishLoading();
      });
    }
    // Shutdown event indicates session end; disable controls & reset session
    if (event is PlayerJournalShutdownEventRecord) {
      if (_isLoading) _finishLoading();
      _endSession();
      return;
    }

    // A new session - or the first event of one after E.D.N.A. took the game
    // for gone - is news, whatever the event.
    var updated = !_isGameRunning && !_isLoading;
    _isGameRunning = true;
    if (!_isLoading) _watchGameProcess();
    if (event is PlayerJournalFileheaderEventRecord) {
      gameVersion.value = event.gameVersion;
      fileheader = event;
      loadGame = null;
      if (event.part == 1) {
        _commanderActive = false;
        _musicTrack = null;
        updated = true;
      }
    } else if (event is PlayerJournalCommanderEventRecord ||
        event is PlayerJournalLoadGameEventRecord ||
        event is PlayerJournalResurrectEventRecord) {
      if (event is PlayerJournalLoadGameEventRecord) loadGame = event;
      _commanderActive = true;
      _musicTrack = null;
      updated = true;
    } else if (event is PlayerJournalMusicEventRecord &&
        event.musicTrack != _musicTrack) {
      _musicTrack = event.musicTrack;
      updated = true;
    }

    // While catching up, those listening hear of it once at the end, see
    // [_finishLoading].
    var mapChanged = tracker.apply(event);
    if (jumpLog.apply(event) && !_isLoading) {
      jumpLogChanges.value++;
      updated = true;
    }
    if (event.event == 'Market' &&
        event.companion != null &&
        ExternalAccess.allowed) {
      final snapshot = visitedMarket(
        event.rawJson,
        event.companion,
        docked?.rawJson ?? location?.rawJson,
        currentGalaxySystem,
      );
      if (snapshot != null) {
        unawaited(rememberMarkets(RemoteData.instance.cache, [snapshot]));
      }
    }
    if (cargoTracker.apply(event.rawJson, companion: event.companion) &&
        !_isLoading) {
      cargoChanges.value++;
    }
    if (_hyperspace.apply(event, _resolveHyperspaceLeg)) {
      updated = true;
      mapChanged = true;
    }
    if (_store(event)) updated = true;
    final identifying =
        event.event == 'Commander' ||
        event.event == 'NewCommander' ||
        event.event == 'LoadGame';
    final oldFid = identifying ? commanderTracker.commander?.fid : null;
    if (commanderTracker.apply(event.rawJson)) {
      if (identifying && oldFid != commanderTracker.commander?.fid) {
        if (oldFid != null) {
          _hyperspace.clear();
          tracker.clear();
          carrierTracker.clear();
          surveyTracker.clear();
          _publish(_setSurvey, () => _setSurvey(surveyTracker.survey));
          _clearBodyPrediction();
          // What was reported until now is of the other commander.
          _runDeferred();
          reported.reset();
          _store(event);
        }
        mapChanged = true;
      }
      _publish(_setCmdr, () => _setCmdr(commanderTracker.commander));
      updated = true;
    }
    if (carrierTracker.apply(event.rawJson) &&
        _journalSource is! LocalPlayerJournalEventRecordSource) {
      _publish(_setCarrier, () => _setCarrier(carrierTracker.state));
      updated = true;
    }
    if (carrierTracker.rideStarted case final plan?
        when !_isLoading && !event.replayed) {
      _hyperspace.startCarrierJump(
        HyperspaceLeg.aboard(
          event.timestamp,
          plan,
          CarrierTransit.atDeparture(
            carrierTracker,
            cargoTracker,
            null,
            inventory: fleetCarrier,
          ),
          route: navRouteTracker.route,
          current: currentGalaxySystem,
          origin: tracker.systemName,
        ),
        () {
          trackerChanges.value++;
          notifyListeners();
        },
      );
      mapChanged = updated = true;
    }
    if (plannedTracker.apply(event.rawJson)) {
      _publish(
        _setPlanned,
        () => _setPlanned(plannedTracker.route, error: plannerError),
      );
      updated = true;
    }
    if (localNewsTracker.apply(event.rawJson)) {
      _publish(_setLocalNews, () => _setLocalNews(localNewsTracker.state));
      updated = true;
    }
    if (!_playerIsKept) {
      final changed = _players.apply(
        commanderTracker.commander?.fid ?? '',
        event.rawJson,
        event.companion,
      );
      final state = _players.state!;
      showPlayer(
        state,
        identical(state, _player) ? changed : state.parts.keys.toSet(),
      );
    }
    final surveyChanged = surveyTracker.apply(event.rawJson);
    if (surveyChanged) {
      _publish(_setSurvey, () => _setSurvey(surveyTracker.survey));
      updated = true;
    }
    final currentSurvey = surveyTracker.survey;
    if ((surveyChanged ||
            event.event == 'Scan' ||
            event.event == 'ScanBaryCentre' ||
            event.event == 'FSSDiscoveryScan') &&
        _honkTracker.apply(
          event.rawJson,
          address: currentSurvey.address,
          complete: currentSurvey.fssDone,
        )) {
      if (_honkTracker.ready) _honkModelLoad ??= _loadHonkModel();
      _publishBodyPrediction();
      updated = true;
    }
    if (mapChanged && !_isLoading) trackerChanges.value++;
    if (earningsTracker.apply(
      event.rawJson,
      ownCarrierMarketId:
          carrierTracker.state.id ??
          (cmdr?.fid == commanderTracker.commander?.fid
              ? fleetCarrier?.carrier.id
              : null),
    )) {
      _publish(_setEarnings, () => _setEarnings(earningsTracker.state));
      updated = true;
    }
    if (_journalSource is! LocalPlayerJournalEventRecordSource &&
        colonisationTracker.apply(event.rawJson)) {
      _publish(
        _setColonisation,
        () => _setColonisation(colonisationTracker.state),
      );
      updated = true;
    }
    if (powerplayTracker.apply(event.rawJson)) {
      _publish(_setPowerplay, () => _setPowerplay(powerplayTracker.state));
      updated = true;
    }
    if (_factionChanges(factionWatch.apply(event.rawJson))) updated = true;
    if (explorationTracker.apply(event.rawJson)) {
      _publish(
        _setExploration,
        () => _setExploration(explorationTracker.state),
      );
      updated = true;
    }
    if (codexTracker.apply(event.rawJson)) {
      _publish(_setCodexLog, () => _setCodexLog(codexTracker.log));
      updated = true;
    }
    if (stationTracker.apply(event.rawJson, companion: event.companion)) {
      _publish(_setStation, () => _setStation(stationTracker.state));
      updated = true;
    }
    if (shipTracker.apply(event.rawJson, companion: event.companion)) {
      _publish(_setShip, () => _setShip(shipTracker.ship));
      updated = true;
    }
    if (crimeTracker.apply(event.rawJson)) {
      _publish(_setCrime, () => _setCrime(crimeTracker.sheet));
      updated = true;
    }
    if (hostileTracker.apply(event.rawJson)) {
      _publish(_setHostiles, () => _setHostiles(hostileTracker.report));
      updated = true;
    }
    if (navRouteTracker.apply(event.rawJson, companion: event.companion)) {
      _publish(_setNavRoute, () => _setNavRoute(navRouteTracker.route));
      updated = true;
    }
    if (miningTracker.apply(event.rawJson)) {
      _publish(_setMining, () => _setMining(miningTracker.session));
      updated = true;
    }
    if (resSightingTracker.apply(event.rawJson) case final seen
        when seen.isNotEmpty) {
      _publish(
        _setResSightings,
        () => _setResSightings(resSightingTracker.sightings),
      );
      updated = true;
    }
    if (communityGoalTracker.apply(event.rawJson)) {
      _publish(
        _setCommunityGoals,
        () => _setCommunityGoals(communityGoalTracker.goals),
      );
      updated = true;
    }
    if (feedTracker.apply(
      event.rawJson,
      replayed: _isLoading || event.replayed || event.endsReplay,
      convertingScreenshot: conversion != null,
    )) {
      _publish(_setFeed, () => _setFeed(feedTracker.entries));
      if (conversion != null) {
        final id = feedTracker.entries.last.id;
        unawaited(
          conversion.whenComplete(() {
            if (!feedTracker.finishScreenshot(id)) return;
            _setFeed(feedTracker.entries);
            notifyListeners();
          }),
        );
      }
      updated = true;
    }
    final said = chatLog.apply(event);
    if (said != null) {
      _publish(_setChat, () => _setChat(chatLog.messages));
      updated = true;
      // A commander who writes right now is worth knowing: ask EDSM (servers
      // only, and the answer is kept for an hour) so that the chat shows
      // their ranks at once. Old lines of the journal are not worth asking
      // about.
      final name = said.commander;
      if (name != null &&
          ExternalAccess.allowed &&
          !event.replayed &&
          !_isLoading &&
          DateTime.now().difference(said.at) < const Duration(minutes: 5)) {
        unawaited(CommanderDirectory().lookup(name));
      }
    }
    if (wingTracker.apply(event)) {
      _publish(_setWing, () => _setWing(wingTracker.wing));
      updated = true;
    }
    if (dockingTracker.apply(event.rawJson)) updated = true;

    if (updated) {
      notifyListeners();
    }
    if (event.endsReplay && _isLoading) _finishLoading();
  }

  /// The journal written before E.D.N.A. started has been read: what was put
  /// off while catching up on it ([_publish], the change notifications) is
  /// done now, once.
  void _finishLoading() {
    _settleTimer?.cancel();
    if (_playerIsKept) {
      // What is saved belongs to it: shown together, see [stateLoaded].
      if (_replayRead) return;
      _replayRead = true;
      _settleTimer = Timer(_databaseTimeout, stateLoaded);
      journalChanges.value++;
      return;
    }
    _endLoading();
  }

  /// All there is to load from `galaxy.db` was given to [showPlayer], or
  /// cannot be read.
  void stateLoaded() {
    if (_isLoading && _replayRead) _endLoading();
  }

  /// A database which does not answer must not keep the session from being
  /// shown.
  static const Duration _databaseTimeout = Duration(seconds: 20);

  /// Whether the journal is read up to its end, and only what is saved in
  /// `galaxy.db` is waited for.
  bool _replayRead = false;

  void _endLoading() {
    _settleTimer?.cancel();
    _runDeferred();
    _applyPendingNavRouteFile();
    _isLoading = false;
    _watchMissions();
    _onStatus();
    _checkMissions();
    // What waited for the replay to end - the EDSM look-ups of the system,
    // galaxy and cargo services - goes now.
    trackerChanges.value++;
    jumpLogChanges.value++;
    cargoChanges.value++;
    notifyListeners();
    // The replayed log may be the one of a game which crashed.
    _watchGameProcess();
    unawaited(_checkGameAlive());
  }

  /// What the session shows of a tracker is set by [set] - right away, or
  /// once at the end while the journal is caught up on: the state shown is
  /// the one at its end, and working out each one in between only cost time.
  /// [setter] names what is set; only its last [set] counts.
  void _publish(final Function setter, final VoidCallback set) {
    if (_isLoading) {
      _deferred[setter] = set;
    } else {
      set();
    }
  }

  final Map<Function, VoidCallback> _deferred = {};

  void _runDeferred() {
    final deferred = _deferred.values.toList();
    _deferred.clear();
    for (final set in deferred) {
      set();
    }
  }

  HyperspaceLeg? _resolveHyperspaceLeg(
    final PlayerJournalStartJumpEventRecord jump,
  ) => HyperspaceLeg.fromJournal(
    jump,
    origin: tracker.systemName,
    route: navRouteTracker.route,
    current: jumpLog.current,
    galaxy: galaxyMap,
  );

  /// While the journal is caught up on, the listeners hear nothing: they are
  /// told once, at its end. Before the first event they are, so that they
  /// show that the state is being loaded.
  @override
  void notifyListeners() {
    if (_isLoading && _anyEvent) return;
    _carrierView.value = (
      carrier: carrier,
      snapshot: fleetCarrier,
      loading: _isLoading && !carrier.isKnown,
    );
    super.notifyListeners();
  }

  /// Keeps [event] if it is part of the session state, returns whether it was.
  bool _store(final PlayerJournalEventRecord event) {
    if (event is PlayerJournalCommanderEventRecord) {
      commander = event;
    } else if (event is PlayerJournalStatisticsEventRecord) {
      statistics = event;
    } else if (event is PlayerJournalProgressEventRecord) {
      progress = event;
    } else if (event is PlayerJournalRankEventRecord) {
      rank = event;
    } else if (event is PlayerJournalBackpackMaterialsEventRecord) {
      materials = event;
    } else if (event is PlayerJournalLocationEventRecord) {
      location = event;
    } else if (event is PlayerJournalDockedEventRecord) {
      docked = event;
    } else if (event is PlayerJournalFSDJumpEventRecord) {
      fsdJump = event;
    } else {
      return false;
    }
    _records.putIfAbsent(event.event, () {
      final block = StateBlock<Object?>(null, (v) => v);
      reported.watch('journal/${event.event}', block);
      return block;
    }).value = event.rawJson;
    return true;
  }

  /// The records of [_store] as blocks, by event.
  final Map<String, StateBlock<Object?>> _records = {};

  /// Until when the game told of the state shown, if that is over: the game
  /// does not run, or no commander is in it yet. `null` while it is live.
  DateTime? get asOf => _subscription == null
      ? _serverAsOf
      : _isLoading
      ? null
      : _restoredAt ?? (_isGameRunning ? null : _reportedAt);
  DateTime? _serverAsOf;

  /// Whether the state shown is the one saved when the game last ran, see
  /// [restore].
  bool get isRestored => _restoredAt != null;
  DateTime? _restoredAt;

  /// Shows the state [saved] by `GameStateRecorder`, if the journal does not
  /// tell of any commander: there is none, or the game was started and left
  /// in its main menu. Until a commander is in the game.
  ///
  /// It goes past the trackers, which know of the journal only: nothing is
  /// reported to other services or in the feed because of it.
  void restore(final Map<String, SavedBlock> saved) {
    if (_isLoading || cmdr != null || !saved.containsKey('cmdr')) return;
    _restoredAt = saved.values
        .map((final b) => b.at)
        .reduce((final a, final b) => a.isAfter(b) ? a : b);
    _setCmdr(Commander.tryFromJson(saved['cmdr']!.json));
    _cargoBlock.value = CargoHold.tryFromJson(saved['cargo']?.json);
    PlayerJournalEventRecord? place;
    for (final MapEntry(:key, :value) in saved.entries) {
      if (key.startsWith('journal/')) {
        final record = PlayerJournalEventRecord.fromJson(
          (value.json! as Map).cast<String, dynamic>(),
        );
        _store(record);
        if ((record is PlayerJournalLocationEventRecord ||
                record is PlayerJournalFSDJumpEventRecord) &&
            (place == null || record.timestamp.isAfter(place.timestamp))) {
          place = record;
        }
      }
    }
    if (place != null) {
      _serverGalaxyPosition = JumpLog.systemOf(place.rawJson);
      // The map of the system is made from what is stored of it.
      tracker.apply(place);
      surveyTracker.apply(place.rawJson);
    }
    for (final name in _restoredSections) {
      if (saved[name] case final block?) {
        StateSections.instance.apply(name, block.json);
      }
    }
    reported.ignoreCurrent();
    trackerChanges.value++;
    jumpLogChanges.value++;
    notifyListeners();
  }

  /// The saved blocks which are sections of the same name. The route is not
  /// among them: the game keeps it in a file.
  static const _restoredSections = [
    'ship',
    'station',
    'survey',
    'localNews',
    'powerplay',
    'exploration',
    'earnings',
    'crime',
    'mining',
    'communityGoals',
  ];

  /// A commander is in the game: from here on the journal tells everything.
  void _dropRestored() {
    _restoredAt = null;
    _clearRecords();
    _serverGalaxyPosition = null;
    tracker.clear();
    surveyTracker.clear();
    _setCmdr(null);
    _cargoBlock.value = null;
    for (final name in _restoredSections) {
      StateSections.instance.apply(name, null);
    }
    reported.ignoreCurrent();
  }

  /// The blocks of the state which `GameStateRecorder` saves. Not among them
  /// is what is kept elsewhere - the fleet, the carrier, the construction
  /// sites, the bookmarks - or over with the session, like the wing.
  final ReportedBlocks reported = ReportedBlocks();

  /// When the last event was written.
  DateTime? _reportedAt;

  /// Where the last event taken - or left out, see `commanderEvents` - ends.
  JournalPosition? _position;

  /// The records of the file read last which `galaxy.db` does not have yet:
  /// all of them after [_unsavedFrom].
  final List<PlayerJournalEventRecord> _unsaved = [];
  int _unsavedFrom = 0;

  void _keep(final PlayerJournalEventRecord record) {
    final position = record.position;
    if (position != null) {
      if (position.path != _position?.path) {
        _unsaved.clear();
        _unsavedFrom = 0;
      }
      _unsaved.add(record);
    }
    _position = position;
    if (!_isLoading) journalChanges.value++;
  }

  void _onSaved(final JournalPosition position) {
    if (position.path != _position?.path || position.end <= _unsavedFrom) {
      return;
    }
    _unsaved.removeWhere((r) => r.position!.end <= position.end);
    _unsavedFrom = position.end;
  }

  /// What is to be saved with the position in the journal; `null` while that
  /// is still caught up on.
  JournalState? get journalState => _isLoading && !_replayRead
      ? null
      : JournalState(
          position: _position,
          records: List.of(_unsaved),
          recordsFrom: _unsavedFrom,
          onRead: _onSaved,
          fid: switch (cmdr?.fid) {
            final fid? when fid.isNotEmpty => fid,
            _ => null,
          },
          at: _reportedAt,
          changes: reported.changes,
          onSaved: reported.saved,
        );

  void _watchBlocks() => reported
    ..watch('cmdr', _cmdrBlock, events: const {'LoadGame'})
    ..watch('ship', _shipBlock, events: const {'Loadout'})
    ..watch('cargo', _cargoBlock, events: const {'Cargo'})
    // The file tells of the route, too: known without any event.
    ..watch(
      'route',
      NavRouteService.instance.block,
      events: const {'NavRoute', 'NavRouteClear'},
      gated: false,
    )
    ..watch('station', _stationBlock)
    ..watch('survey', _surveyBlock)
    ..watch('localNews', _localNewsBlock)
    ..watch('powerplay', _powerplayBlock)
    ..watch('exploration', _explorationBlock)
    ..watch('earnings', _earningsBlock)
    ..watch('crime', _crimeBlock)
    ..watch('mining', _miningBlock)
    ..watch('communityGoals', _communityGoalsBlock);

  void _clearRecords() {
    commander = null;
    statistics = null;
    progress = null;
    rank = null;
    materials = null;
    location = null;
    docked = null;
    fsdJump = null;
    _commanderActive = false;
    _musicTrack = null;
    _hyperspace.clear();
  }

  void clear() {
    _journalSource = null;
    _restoredAt = null;
    PlayerJournal().removeListener(_onStatus);
    _deferred.clear();
    _missionCheck?.cancel();
    feedTracker.clear();
    crimeTracker.clear();
    navRouteTracker.clear();
    _pendingNavRouteFile = null;
    miningTracker.clear();
    communityGoalTracker.clear();
    _settleTimer?.cancel();
    _processCheck?.cancel();
    _processCheck = null;
    _clearRecords();
    tracker.clear();
    jumpLog.clear();
    cargoTracker.clear();
    _cargoBlock.value = null;
    commanderTracker.clear();
    _setCmdr(null);
    _clearPlayer();
    shipTracker.clear();
    _fleetManifest = null;
    _setFleet(const Fleet());
    _replaceFleetLocations(const []);
    stationTracker.clear();
    _setStation(const StationServices());
    explorationTracker.clear();
    _setExploration(const ExplorationState());
    earningsTracker.clear();
    _setEarnings(const EarningsState());
    colonisationTracker.clear();
    _setColonisation(const ColonisationState());
    powerplayTracker.clear();
    _setPowerplay(const PowerplayState());
    factionWatch.clear();
    codexTracker.clear();
    surveyTracker.clear();
    _setSurvey(const SystemSurvey());
    _clearBodyPrediction();
    localNewsTracker.clear();
    screenshots.clearContext();
    _stopGallery();
    plannedTracker.clear();
    carrierTracker.clear();
    StateSections.instance.applyAll(null);
    wingTracker.clear();
    dockingTracker.clear();
    _setWing(null);
    chatLog.clear();
    _setChat(const []);
    ServerStatus.instance.applyFromServer(null);
    gameVersion.value = null;
    fileheader = null;
    loadGame = null;
    _galaxyMapBlock.value = null;
    _systemMapBlock.value = null;
    _isLoading = false;
    _isGameRunning = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopGallery();
    _carrierView.dispose();
    _missionCheck?.cancel();
    _settleTimer?.cancel();
    _processCheck?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
