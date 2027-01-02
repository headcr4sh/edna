import 'package:edna/player_journal/journal_consumer.dart';
import 'package:edna/colonisation/market_cache.dart';
import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'dart:async';

import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/player_journal/journal_state.dart' show JournalState;
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/mining/res_sightings.dart' show ResSighting;
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:flutter/foundation.dart';
import 'package:edna/ed_server_status/ed_server_status.dart' show ServerStatus;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/network/state_sections.dart';
import 'package:edna/status/session/bookmarks_part.dart';
import 'package:edna/status/session/carrier_part.dart';
import 'package:edna/status/session/colonisation_part.dart';
import 'package:edna/status/session/feed_part.dart';
import 'package:edna/status/session/gallery_part.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session/hostile_part.dart';
import 'package:edna/status/session/res_part.dart';
import 'package:edna/status/session/route_part.dart';
import 'package:edna/status/session/station_part.dart';
import 'package:edna/status/session/survey_part.dart';
import 'package:edna/status/session/journal_backlog.dart';
import 'package:edna/status/session/planner_part.dart';
import 'package:edna/status/session/player_blocks.dart' show PlayerBlocks;
import 'package:edna/status/session/session_part.dart';
import 'package:edna/missions/mission_model.dart' show Mission;
import 'package:edna/feed/feed_model.dart' show FeedEntry;
import 'package:edna/edsm/edsm_journal_upload.dart';
import 'package:edna/eddn/eddn_upload.dart'
    show EddnUpload, EddnUploadStatus, serverEddnUploadStatus;
import 'package:edna/crime/crime_tracker.dart' show CrimeSheet, CrimeTracker;
import 'package:edna/community/community_goals.dart'
    show CommunityGoal, CommunityGoalTracker;
import 'package:edna/galaxy_map/nav_route.dart' show NavRoute;
import 'package:edna/mining/mining_tracker.dart'
    show MiningSession, MiningTracker;
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/powerplay/powerplay_tracker.dart';
import 'package:edna/powerplay/faction_watch.dart';
import 'package:edna/exploration/exploration_tracker.dart';
import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/hyperspace_tracker.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/commander_match.dart' show sameCommander;
import 'package:edna/fleet/fleet.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/codex/codex_log.dart' show CodexLog, CodexTracker;
import 'package:edna/galaxy_map/planned_route.dart';
import 'package:edna/camera/gallery.dart' show GalleryEntry;
import 'package:edna/camera/screenshot_converter.dart';
import 'package:edna/news/local_news.dart'
    show LocalNewsState, LocalNewsTracker;
import 'package:edna/materials/locker_tracker.dart' show LockerState;
import 'package:edna/materials/material_tracker.dart' show MaterialStack;
import 'package:edna/player_state/place.dart' show Place;
import 'package:edna/player_state/player_state.dart';
import 'package:edna/player_state/player_states.dart';
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/cargo/cargo_model.dart'
    show CargoHold, CargoItem, OpenedMarket;
import 'package:edna/frontier/capi_model.dart' show CapiState;
import 'package:edna/commander/equipment.dart';
import 'package:edna/commander/statistics_tracker.dart';
import 'package:edna/commander/commander.dart' show Commander;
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

/// The state of the current game session, as the user interface shows it.
///
/// Where the instance runs the game - or reads its journal - the state is
/// folded from the journal events, see [listenTo]. Client instances do not read
/// events: they take over the state of their server, see [applyServerState].
class SessionStorage
    with ChangeNotifier
    implements SessionHost, JournalConsumer {
  static final SessionStorage _instance = SessionStorage._internal();

  factory SessionStorage() => _instance;

  // The last record of some events, for clients and MCP: what the pages show
  // is in the blocks of the state below, made from more than one event.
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
      _serverGalaxyPosition ?? _journalPosition ?? galaxyMap?.current;

  /// As long as the journal read now tells of no commander, the last place of
  /// the one who played last.
  GalaxySystem? get _journalPosition =>
      jumpLog.current ?? (hasCommander ? null : place?.position);

  /// Where the commander is, see [PlaceTracker]; from the server on clients.
  /// A moment behind [currentGalaxySystem], which the journal tells directly.
  Place? get place => _place.value;
  final _place = SharedBlock<Place?>(
    'place',
    null,
    (v) => v?.toJson(),
    Place.tryFromJson,
  );

  /// Whether [tracker] is where the commander was last, before any is in the
  /// game: the map and the survey of the system are shown from `galaxy.db`.
  bool _atLastPlace = false;

  void _showPlace() {
    _place.update(_player.place.place);
    if (!_playerIsKept || hasCommander) return;
    if (place case Place(:final system, :final address?)) {
      _atLastPlace = true;
      if (tracker.enter(system, address) && !_isLoading) {
        trackerChanges.value++;
      }
    }
  }

  /// Another commander is in the game, or a new career of the same player:
  /// where the one before was and what they did there is not theirs. Unknown
  /// until their first `Location`.
  void _leavePlayer() {
    _hyperspace.clear();
    tracker.clear();
    carrierPart.tracker.clear();
    surveyPart.clear();
    location = null;
    docked = null;
    fsdJump = null;
    jumpLog.clear();
    _galaxyMapBlock.value = null;
    if (!_isLoading) jumpLogChanges.value++;
  }

  /// A commander is in the game: from here on the journal tells where.
  void _leaveLastPlace() {
    if (!_atLastPlace) return;
    _atLastPlace = false;
    tracker.clear();
    surveyPart.clear();
    trackerChanges.value++;
  }

  /// The suits, weapons and hired pilots; from the server on clients.
  Equipment get equipment => _shown.equipment.value;

  /// The career statistics of the commander; from the server on clients.
  CareerStatistics? get careerStatistics => _shown.statistics.value;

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

  /// What is shown of the [player] as it is.
  final _shown = PlayerBlocks();

  /// Shows what [parts] of [state] say now.
  void showPlayer(final PlayerState state, final Set<PlayerPart> parts) {
    _player = state;
    if (parts.isEmpty) return;
    for (final part in parts) {
      switch (part) {
        case PlayerPart.commander:
          publish(_setCmdr, () {
            final fid = cmdr?.fid;
            _setCmdr(_player.commander.commander);
            if (_fid == null && cmdr?.fid != fid) {
              PlayerJournal().selectCommander(cmdr?.fid);
            }
            // The map of the system shows what this one scanned.
            if (cmdr?.fid != fid && !_isLoading) trackerChanges.value++;
          });
        case PlayerPart.place:
          publish(_showPlace, _showPlace);
        case PlayerPart.ship:
          publish(part, () => _shown.show(part, _player));
          publish(_combineFleet, _combineFleet);
        case PlayerPart.cargo:
          if (!_isLoading) cargoChanges.value++;
        case PlayerPart.fleet:
          publish(_combineFleet, _combineFleet);
        case PlayerPart.missions:
          publish(part, () {
            _shown.show(part, _player);
            feedPart.watchMissions();
          });
        case PlayerPart.factions:
          publish(_tellFactions, _tellFactions);
        case PlayerPart.station:
          stationPart.show();
        case _:
          publish(part, () => _shown.show(part, _player));
      }
    }
    notifyListeners();
  }

  void _clearPlayer() {
    _players = PlayerStates();
    _player = PlayerState();
    _fid = null;
    _since = null;
    _setCmdr(null);
    _atLastPlace = false;
    _place.clear();
    _shown.clear();
    stationPart.clear();
  }

  /// Notifies when the hold of the [player] changed - the input of `CargoService`.
  final ValueNotifier<int> cargoChanges = ValueNotifier<int>(0);

  /// The hold of the ship and what its cargo fetches nearby: made by
  /// `CargoService` where the journal is read, taken over from the server on
  /// clients.
  CargoHold? get cargo => _cargoBlock.value;
  final _cargoBlock = StateBlock<CargoHold?>(null, (v) => v?.toJson());

  void setCargo(final CargoHold? value) {
    if (_cargoBlock.update(value)) notifyListeners();
  }

  /// Takes [market] as the market of the station the player is at, see
  /// `CapiService`.
  void useMarket(final OpenedMarket market) {
    _player.cargo.useMarket(market);
    cargoChanges.value++;
  }

  /// What the Frontier Companion API tells - fleet, carrier, community goals:
  /// from `CapiService` where the journal is read, from the server on
  /// clients (the `capi` block of the game state).
  CapiState? get capi => _capi.value;
  final _capi = SharedBlock<CapiState?>(
    'capi',
    null,
    (v) => v?.toJson(),
    CapiState.tryFromJson,
  );

  void setCapi(final CapiState? value) {
    if (!_capi.update(value)) return;
    if (_combineFleet() && !_isLoading) fleetChanges.value++;
    notifyListeners();
  }

  /// The Frontier ID of the commander the journal read now tells of, `null`
  /// until it does.
  String? _fid;

  /// When they came into the game, in place of another one or none.
  DateTime? _since;

  /// Whether the journal read now tells of a commander: until then the one
  /// who played last is shown.
  bool get hasCommander => _fid != null;

  /// The name of who plays, or played last. The journal tells it a moment
  /// before [cmdr] does.
  String? get commanderName => commander?.name ?? cmdr?.name;

  /// The commander - ranks, credits, ship, reputation, Powerplay, squadron,
  /// engineers: from the [player], and from the server on clients.
  Commander? get cmdr => _cmdrBlock.value;
  @visibleForTesting
  set cmdr(final Commander? value) => _cmdrBlock.value = value;
  final _cmdrBlock = StateBlock<Commander?>(null, (v) => v?.toJson());

  void _setCmdr(final Commander? value) {
    final fid = cmdr?.fid;
    if (!_cmdrBlock.update(value)) return;
    if (fid != value?.fid) {
      _fleetLocations.clear();
      colonisationPart.forget();
      carrierPart.forget();
    }
  }

  /// The missions of the player: from the [player], and from the server
  /// on clients - as the `missions` block of the game state, see
  /// [StateSections].
  List<Mission> get missions => _shown.missions.value;

  /// The ship the commander flies: from the [player], and from the server on
  /// clients - the `ship` block of the game state.
  ShipLoadout? get ship => _shown.ship.value;
  @visibleForTesting
  set ship(final ShipLoadout? value) => _shown.ship.value = value;

  /// The credits earned and spent this session or, until the next begins, in
  /// the last one, see [EarningsTracker].
  EarningsState get earnings => _shown.earnings.value;

  /// The construction sites of the commander.
  late final colonisationPart = ColonisationPart(this, fid: () => cmdr?.fid);
  ColonisationState get colonisation => colonisationPart.state;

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

  /// Tells in the feed what changed about factions since the player was last
  /// in their system, see [FactionWatch]: in this session of the game.
  void _tellFactions() {
    feedPart.tellFactions(
      _player.factions.takeChanges(),
      since: _player.powerplay.state.sessionStarted,
    );
  }

  /// The Powerplay state and factions of the current system and the merits of
  /// the session, see [PowerplayTracker]; from the server on clients.
  PowerplayState get powerplay => _shown.powerplay.value;

  /// The survey of the current system, and what may still be found there.
  late final surveyPart = SurveyPart(this);
  SystemSurvey get survey => surveyPart.survey;
  HonkPrediction? get bodyPrediction => surveyPart.prediction;

  /// What the commander logged in the codex of the game, see [CodexTracker];
  /// from the server on clients.
  CodexLog get codexLog => _shown.codex.value;

  /// Unsold exploration data and organic samples, see [ExplorationTracker];
  /// from the server on clients.
  ExplorationState get exploration => _shown.exploration.value;

  /// What the docked station sells.
  late final stationPart = StationPart(this, journal: () => _player.station);
  StationServices get station => stationPart.services;

  /// The ships and stored modules of the commander: combined of what the
  /// journals and Frontier say, see [Fleet], and from the server on clients.
  Fleet get fleet => _fleet.value;
  final _fleet = SharedBlock<Fleet>(
    'fleet',
    const Fleet(),
    (v) => v.toJson(),
    (json) => Fleet.tryFromJson(json) ?? const Fleet(),
    isEmpty: (v) => v.isEmpty,
  );

  /// Returns whether [fleet] changed.
  bool _combineFleet() {
    final account = capi?.commander;
    // The Frontier account may be the one of another commander.
    final same =
        account == null || cmdr == null || sameCommander(cmdr!.name, account);
    return _fleet.update(
      Fleet.combine(
        journal: _player.fleet,
        fitted: _player.ship.fitted,
        frontier: same ? capi?.ships ?? const [] : const [],
        frontierAt: capi?.updated,
      ),
    );
  }

  /// The raw, manufactured and encoded materials of the ship: from the
  /// [player], and from the server on clients - the
  /// `shipMaterials` block of the game state.
  List<MaterialStack> get shipMaterials => _shown.materials.value;

  /// The ship locker and the backpack: from the [player], and from the server
  /// on clients - the `locker` block of the game state.
  LockerState get locker => _shown.locker.value;

  /// What the journal tells about the place the player is at, see
  /// [LocalNewsTracker]; from the server on clients - the
  /// `localNews` block of the game state.
  LocalNewsState get localNews => _shown.news.value;
  @visibleForTesting
  set localNews(final LocalNewsState value) => _shown.news.value = value;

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

  /// The photos of the game.
  late final galleryPart = GalleryPart(this);
  List<GalleryEntry> get gallery => galleryPart.gallery;
  ScreenshotConverter get screenshots => galleryPart.screenshots;

  /// The fleet carrier of the player.
  late final carrierPart = CarrierPart(this);
  CarrierState get carrier => carrierPart.carrier;
  FleetCarrierSnapshot? get fleetCarrier => carrierPart.snapshot;

  /// The bookmarks of the player and the names of their categories.
  late final bookmarksPart = BookmarksPart(
    this,
    here: () => (system: currentGalaxySystem, map: systemMap, place: place),
  );
  List<Bookmark> get bookmarks => bookmarksPart.bookmarks;
  List<String?> get bookmarkCategories => bookmarksPart.categories;

  /// Other commanders the player met, and which of them are hostile.
  late final hostilePart = HostilePart(this);
  HostileReport get hostiles => hostilePart.report;

  /// The Resource Extraction Sites the journal told of.
  late final resPart = ResPart(this);
  List<ResSighting> get resSightings => resPart.sightings;

  /// The route plotted at Spansh, advanced by the jumps of the player.
  late final plannerPart = PlannerPart(
    this,
    here: () => currentGalaxySystem?.name,
    jumpRange: () => ship?.maxJumpRange,
  );
  PlannedRoute get plannedRoute => plannerPart.route;
  bool get plannerBusy => plannerPart.busy;
  String? get plannerError => plannerPart.error;

  /// Vouchers to redeem and fines and bounties to pay, see [CrimeTracker];
  /// from the server on clients - the `crime` block of the game state.
  CrimeSheet get crime => _shown.crime.value;

  /// The route the player plotted in the game.
  late final routePart = RoutePart(this, position: () => jumpLog.current);
  NavRoute get navRoute => routePart.route;

  /// What the player mined, see [MiningTracker]; from the server on clients -
  /// the `mining` block of the game state.
  MiningSession get mining => _shown.mining.value;

  /// The community goals the player joined, see [CommunityGoalTracker]; from
  /// the server on clients - the `communityGoals` block of the game state.
  List<CommunityGoal> get communityGoals => _shown.goals.value;

  /// The notable events of the session.
  late final feedPart = FeedPart(this, missions: () => missions);
  List<FeedEntry> get feed => feedPart.entries;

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
  List<FleetLocation> get fleetLocations => _fleetLocations.value;
  final _fleetLocations = SharedBlock<List<FleetLocation>>(
    'fleetLocations',
    const [],
    (v) => [for (final item in v) item.toJson()],
    FleetLocation.listFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  void setFleetLocations(final List<FleetLocation> locations) {
    if (_fleetLocations.update(locations)) notifyListeners();
  }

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
    final surveyed = restored != null && surveyPart.restore(restored);
    if (_systemMapBlock.update(map) || surveyed) notifyListeners();
  }

  /// Whether the state is not known yet: from the start of the app until the
  /// journal was read up to its end (or the server told its state). Pages
  /// showing the state of the game wait for it - shown earlier they would
  /// show a game which ended long ago.
  bool _isLoading = true;
  @override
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
  @override
  bool get hasActiveCommander =>
      _isGameRunning &&
      !_isLoading &&
      _commanderActive &&
      _musicTrack != 'MainMenu';

  bool _isGameRunning = true;
  bool get isGameRunning => _isGameRunning;

  /// How long the journal has to be quiet for its replay to count as over.
  static const Duration _settleDelay = Duration(milliseconds: 500);

  /// Whether the game is gone without `Shutdown`.
  late final _gameWatch = GameWatch(
    isWatched: () => _isGameRunning && !_isLoading && _subscription != null,
    onGone: _endSession,
  );

  /// The subjects which look after themselves.
  late final List<SessionPart> _parts = [
    bookmarksPart,
    galleryPart,
    plannerPart,
    carrierPart,
    colonisationPart,
    hostilePart,
    resPart,
    surveyPart,
    routePart,
    feedPart,
    stationPart,
  ];

  SessionStorage._internal() {
    for (final part in _parts) {
      part.sections.forEach(StateSections.instance.register);
    }
    for (final block in [
      ..._shown.all,
      _place,
      _fleet,
      _fleetLocations,
      _capi,
    ]) {
      StateSections.instance.register(block.section);
    }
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
        produce: () => (_serverGalaxyPosition ?? _journalPosition)?.toJson(),
        apply: (json) => _serverGalaxyPosition = GalaxySystem.tryFromJson(json),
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
  @override
  void listenTo(PlayerJournalEventRecordSource source) {
    _subscription?.cancel();
    _journalSource = source;
    _hyperspace.clear();
    _commanderActive = false;
    _musicTrack = null;
    tracker.clear();
    jumpLog.clear();
    _serverGalaxyPosition = null;
    _clearPlayer();
    _combineFleet();
    _fleetLocations.clear();
    colonisationPart.clear();
    surveyPart.clear();
    galleryPart.clear();
    plannerPart.clear();
    carrierPart.clear();
    // The bookmarks are not in the journal: they are read from their file.
    unawaited(bookmarksPart.load());
    feedPart.clear();
    hostilePart.clear();
    // Only the instance which reads the journal remembers commanders.
    if (!kIsWeb && source is LocalPlayerJournalEventRecordSource) {
      unawaited(hostilePart.open());
      unawaited(resPart.open());
    }
    routePart.clear();
    wingTracker.clear();
    dockingTracker.clear();
    chatLog.clear();
    _setChat(const []);
    _setWing(null);
    _isLoading = true;
    _isGameRunning = true;
    _anyEvent = false;
    _reportedAt = null;
    _backlog.clear();
    _replayRead = false;
    _replayMarked = source is LocalPlayerJournalEventRecordSource;
    _deferred.clear();
    if (_replayMarked) galleryPart.watch();
    _settleTimer?.cancel();
    _gameWatch.stop();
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
        _gameWatch.stop();
        _isLoading = false;
        _isGameRunning = false;
        _hyperspace.clear();
        surveyPart.endPrediction();
        gameVersion.value = null;
        fileheader = null;
        loadGame = null;
        notifyListeners();
      },
    );

    // No journal to read at all: then no game is running either.
    Timer(const Duration(seconds: 2), () {
      if (_journalSource != source) return;
      if (_isLoading && !_anyEvent && !_replayRead) {
        if (_playerIsKept) {
          _isGameRunning = false;
          _finishLoading();
          return;
        }
        routePart.applyPendingFile();
        if (_replayMarked) unawaited(galleryPart.refresh());
        _isLoading = false;
        _isGameRunning = false;
        notifyListeners();
      }
    });
  }

  @override
  String get checkpointName => 'session';

  @override
  Object? toCheckpoint() => {
    'position': ?switch (_backlog.position) {
      final position? => {'path': position.path, 'end': position.end},
      _ => null,
    },
    'records': [for (final record in stateRecords) record.rawJson],
    'fileheader': ?fileheader?.rawJson,
    'loadGame': ?loadGame?.rawJson,
    'fid': ?_fid,
    'since': ?_since?.toIso8601String(),
    'active': _commanderActive,
    'music': ?_musicTrack,
    'running': _isGameRunning,
    'reportedAt': ?_reportedAt?.toIso8601String(),
    // A ride on a carrier is only shown as it happens.
    if (hyperspaceJump case final jump? when jump.carrier == null)
      'jump': jump.toJson(),
    'tracker': tracker.toJson(),
    'jumps': jumpLog.toJson(),
    'wing': wingTracker.toJson(),
    'docking': dockingTracker.toJson(),
    'chat': chatLog.toJson(),
    for (final (i, part) in _parts.indexed) 'part$i': part.toCheckpoint(),
  };

  @override
  void resume(final Object? json) {
    final saved = json! as Map;
    PlayerJournalEventRecord record(final Object? json) =>
        PlayerJournalEventRecord.fromJson(json! as Map<String, dynamic>);
    for (final json in saved['records'] as List) {
      _store(record(json));
    }
    if (saved['fileheader'] case final json?) {
      fileheader = record(json) as PlayerJournalFileheaderEventRecord;
      gameVersion.value = fileheader!.gameVersion;
    }
    if (saved['loadGame'] case final json?) {
      loadGame = record(json) as PlayerJournalLoadGameEventRecord;
    }
    DateTime? time(final Object? at) =>
        at == null ? null : DateTime.parse(at as String);
    _fid = saved['fid'] as String?;
    _since = time(saved['since']);
    _commanderActive = saved['active'] as bool;
    _musicTrack = saved['music'] as String?;
    _isGameRunning = saved['running'] as bool;
    _reportedAt = time(saved['reportedAt']);
    _hyperspace.jump = HyperspaceLeg.tryFromJson(saved['jump']);
    tracker.restore(saved['tracker']);
    jumpLog.restore(saved['jumps']);
    wingTracker.restore(saved['wing']);
    dockingTracker.restore(saved['docking']);
    chatLog.restore(saved['chat']);
    for (final (i, part) in _parts.indexed) {
      if (saved['part$i'] case final json?) part.resume(json);
    }
    _setWing(wingTracker.wing);
    _setChat(chatLog.messages);
    if (saved['position'] case {
      'path': final String path,
      'end': final int end,
    }) {
      _backlog.resume((path: path, end: end));
    }
    if (_fid case final fid?) {
      PlayerJournal().selectCommander(fid, since: _since, replayed: true);
    }
    _anyEvent = true;
    // Nothing was written since: no event ends the replay.
    final source = _journalSource;
    if (source is LocalPlayerJournalEventRecordSource) {
      unawaited(
        source.caughtUp.then((_) {
          if (_journalSource == source && _isLoading) _finishLoading();
        }),
      );
    }
  }

  /// The session of the game is over: by `Shutdown`, or because the game is
  /// gone, see [GameWatch].
  void _endSession() {
    _gameWatch.stop();
    _isGameRunning = false;
    _hyperspace.clear();
    _commanderActive = false;
    _musicTrack = null;
    feedPart.watchMissions();
    surveyPart.endPrediction();
    gameVersion.value = null;
    fileheader = null;
    loadGame = null;
    wingTracker.clear();
    dockingTracker.clear();
    _setWing(null);
    notifyListeners();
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
    if (feedPart.applyStatus(status)) changed = true;
    if (changed) notifyListeners();
  }

  /// Takes over the state of the session from the server [state] describes,
  /// replacing whatever was known before; `null` while the server cannot be
  /// reached, which leaves no session known at all.
  void applyServerState(GameStateMessage? state) {
    surveyPart.endPrediction();
    PlayerJournal().removeListener(_onStatus);
    _deferred.clear();
    _anyEvent = false;
    feedPart.dispose();
    _settleTimer?.cancel();
    _gameWatch.stop();
    _subscription?.cancel();
    _subscription = null;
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
    if (_atLastPlace &&
        (event is PlayerJournalCommanderEventRecord ||
            event is PlayerJournalLoadGameEventRecord ||
            event.event == 'NewCommander')) {
      _leaveLastPlace();
    }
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
    final wasActive = hasActiveCommander;
    var updated = !_isGameRunning && !_isLoading;
    _isGameRunning = true;
    if (!_isLoading) _gameWatch.start();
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
    if (_hyperspace.apply(event, _resolveHyperspaceLeg)) {
      updated = true;
      mapChanged = true;
    }
    final id = event.rawJson['FID'];
    if ((event.event == 'NewCommander' || event.event == 'ClearSavedGame') &&
        id is String &&
        id.isNotEmpty) {
      if (!_playerIsKept) _players.forget(id);
      if (id == (_fid ?? cmdr?.fid)) {
        _setCmdr(null);
        if (event.event == 'ClearSavedGame') {
          PlayerJournal().selectCommander(null);
        }
        _leavePlayer();
        _clearRecords();
        loadGame = null;
        _fid = null;
        _since = null;
        _fleetLocations.clear();
        carrierPart.clear();
        colonisationPart.clear();
        updated = mapChanged = true;
      }
    }
    if (_store(event)) updated = true;
    if (const {'Commander', 'NewCommander', 'LoadGame'}.contains(event.event)) {
      final fid = event.rawJson['FID'];
      // A new career goes on under the same Frontier ID.
      if (fid is String &&
          fid.isNotEmpty &&
          (fid != _fid || event.event == 'NewCommander')) {
        if (_fid != null) _leavePlayer();
        _fid = fid;
        _since = event.timestamp;
        PlayerJournal().selectCommander(
          fid,
          since: _since,
          newCareer: event.event == 'NewCommander',
          replayed: event.replayed,
        );
        mapChanged = true;
      }
      updated = true;
    }
    if (!_playerIsKept) {
      final changed = _players.apply(
        _fid ?? '',
        event.rawJson,
        event.companion,
      );
      final state = _players.state!;
      showPlayer(
        state,
        identical(state, _player) ? changed : state.parts.keys.toSet(),
      );
    }
    if (carrierPart.apply(
      event.rawJson,
      shown: _journalSource is! LocalPlayerJournalEventRecordSource,
    )) {
      updated = true;
    }
    if (carrierPart.tracker.rideStarted case final plan?
        when !_isLoading && !event.replayed) {
      _hyperspace.startCarrierJump(
        HyperspaceLeg.aboard(
          event.timestamp,
          plan,
          CarrierTransit.atDeparture(
            carrierPart.tracker,
            _player.cargo,
            null,
            inventory: fleetCarrier,
          ),
          route: routePart.tracked,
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
    if (plannerPart.apply(event.rawJson)) updated = true;
    if (surveyPart.apply(event.rawJson)) updated = true;
    if (mapChanged && !_isLoading) trackerChanges.value++;
    if (_journalSource is! LocalPlayerJournalEventRecordSource &&
        colonisationPart.apply(event.rawJson)) {
      updated = true;
    }
    if (stationPart.apply(event.rawJson)) updated = true;
    if (hostilePart.apply(event.rawJson)) updated = true;
    if (routePart.apply(event.rawJson, companion: event.companion)) {
      updated = true;
    }
    if (resPart.apply(event.rawJson)) updated = true;
    if (feedPart.apply(
      event.rawJson,
      replayed: _isLoading || event.replayed || event.endsReplay,
      conversion: conversion,
    )) {
      updated = true;
    }
    final said = chatLog.apply(event);
    if (said != null) {
      publish(_setChat, () => _setChat(chatLog.messages));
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
      publish(_setWing, () => _setWing(wingTracker.wing));
      updated = true;
    }
    if (dockingTracker.apply(event.rawJson)) updated = true;

    if (wasActive != hasActiveCommander) feedPart.watchMissions();
    if (updated) {
      notifyListeners();
    }
    if (event.endsReplay && _isLoading) _finishLoading();
  }

  /// The journal written before E.D.N.A. started has been read: what was put
  /// off while catching up on it ([publish], the change notifications) is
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
    routePart.applyPendingFile();
    _isLoading = false;
    feedPart.watchMissions();
    _onStatus();
    feedPart.checkMissions();
    // What waited for the replay to end - the EDSM look-ups of the system,
    // galaxy and cargo services - goes now.
    trackerChanges.value++;
    jumpLogChanges.value++;
    cargoChanges.value++;
    notifyListeners();
    // The replayed log may be the one of a game which crashed.
    if (_subscription != null && _isGameRunning) {
      _gameWatch.start();
      unawaited(_gameWatch.check());
    }
  }

  /// What the session shows of a tracker is set by [set] - right away, or
  /// once at the end while the journal is caught up on: the state shown is
  /// the one at its end, and working out each one in between only cost time.
  /// [key] names what is set; only its last [set] counts.
  @override
  void publish(final Object key, final VoidCallback set) {
    if (_isLoading) {
      _deferred[key] = set;
    } else {
      set();
    }
  }

  final Map<Object, VoidCallback> _deferred = {};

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
    route: routePart.tracked,
    current: jumpLog.current,
    galaxy: galaxyMap,
  );

  /// While the journal is caught up on, the listeners hear nothing: they are
  /// told once, at its end. Before the first event they are, so that they
  /// show that the state is being loaded.
  @override
  void notifyListeners() {
    if (_isLoading && _anyEvent) return;
    carrierPart.updateView();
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
    return true;
  }

  /// Until when the game told of the state shown, if that is over: the game
  /// does not run, or no commander is in it yet. `null` while it is live.
  DateTime? get asOf => _subscription == null
      ? _serverAsOf
      : _isLoading
      ? null
      : (_playerIsKept && !hasCommander ? _player.last : null) ??
            (_isGameRunning ? null : _reportedAt);
  DateTime? _serverAsOf;

  /// When the last event was written.
  DateTime? _reportedAt;

  /// What `galaxy.db` does not have yet.
  final _backlog = JournalBacklog();

  void _keep(final PlayerJournalEventRecord record) {
    _backlog.add(record);
    if (!_isLoading) journalChanges.value++;
  }

  /// What is to be saved with the position in the journal; `null` while that
  /// is still caught up on.
  JournalState? get journalState =>
      _isLoading && !_replayRead ? null : _backlog.state(_fid, _since);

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
    PlayerJournal().removeListener(_onStatus);
    _deferred.clear();
    feedPart.clear();
    routePart.clear();
    _settleTimer?.cancel();
    _gameWatch.stop();
    _clearRecords();
    tracker.clear();
    jumpLog.clear();
    _cargoBlock.value = null;
    _clearPlayer();
    _fleet.clear();
    _fleetLocations.clear();
    colonisationPart.clear();
    surveyPart.clear();
    galleryPart.clear();
    plannerPart.clear();
    carrierPart.clear();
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
    for (final part in _parts) {
      part.dispose();
    }
    _settleTimer?.cancel();
    _gameWatch.stop();
    _subscription?.cancel();
    super.dispose();
  }
}
