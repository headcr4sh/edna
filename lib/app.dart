import 'dart:ui' show AppExitResponse;
import 'package:edna/l10n/dates.dart' show timeDisplay;
import 'dart:async' show unawaited;
import 'package:edna/debug/log_store.dart' show LogStore;

import 'package:edna/help/about_page.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/edastro/edastro_upload.dart' show EdastroUpload;
import 'package:edna/inara/inara.dart' show Inara;
import 'package:edna/edsm/edsm_journal_upload.dart' show EdsmJournalUpload;
import 'package:edna/eddn/eddn_upload.dart' show EddnUpload;
import 'package:edna/network/remote_images.dart' show RemoteImages;
import 'package:edna/frontier/capi_service.dart' show CapiService;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/settings/settings_page.dart';
import 'package:edna/status/ship_status_page.dart';
import 'package:edna/status/on_foot_page.dart';
import 'package:edna/status/srv_page.dart';
import 'package:edna/status/pilot_information_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/services.dart' show MethodCall, MissingPluginException;
import 'package:material_ui/material_ui.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/adaptive_shell.dart';
import 'package:edna/galaxy_map/bookmark_commands.dart';
import 'package:edna/galaxy_map/planner_commands.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/desktop/desktop_bus.dart'
    show DesktopBus, requestBackground;
import 'package:edna/input/device_lights.dart' show DeviceLights;
import 'package:edna/input/dark_mount.dart' show DarkMountKeys;
import 'package:edna/input/x52_display.dart' show X52Display, X52Mode;
import 'package:edna/input/x52_mode.dart' show X52ModeSelector;
import 'package:edna/input/x52_mode_actions.dart' show X52ModeActions;
import 'package:edna/input/x52_mouse.dart' show X52Mouse;
import 'package:edna/navigation.dart';
import 'package:edna/nav_structure.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/status/chat_page.dart';
import 'package:edna/status/info_panel.dart'
    show InfoScreen, describeServerLink;
import 'package:edna/news/frontier_news_page.dart' show FrontierNewsPage;
import 'package:edna/news/news_page.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/mdns_manager.dart' show MdnsManager;
import 'package:edna/network/client_display.dart';
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverConnectionIssue, serverLinkState;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/network/websocket_server.dart';

import 'package:edna/telemetry/telemetry.dart' show Telemetry;
import 'package:edna/mcp/mcp_server.dart' show McpServer;
import 'package:edna/app_mode.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/update_banner.dart' show UpdateBanner;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:edna/window/fullscreen.dart' show FullscreenKey;
import 'package:edna/window/game_overlay.dart' show GameOverlay;
import 'package:edna/window/window_state.dart' show desktopWindow;
import 'app_settings.dart';
import 'ed_server_status/ed_server_status.dart' show ServerStatus;

import 'package:edna/status/ship_controls_page.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/cargo/cargo_service.dart';
import 'package:edna/commander_match.dart' show CommanderMatch;
import 'package:edna/edsm/edsm_account.dart' show EdsmAccount;
import 'package:edna/player_journal/journal_format.dart'
    show journalFormatNotice;
import 'package:edna/galaxy_map/galaxy_service.dart';
import 'package:edna/status/bounty_hunting_page.dart';
import 'package:edna/status/cargo_page.dart';
import 'package:edna/status/bookmarks_page.dart';
import 'package:edna/status/carrier_page.dart';
import 'package:edna/status/station_page.dart';
import 'package:edna/status/earnings_page.dart';
import 'package:edna/status/colonisation_page.dart';
import 'package:edna/codex/codex_page.dart';
import 'package:edna/status/emergency_page.dart';
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/raven_colonial_sync.dart'
    show RavenColonialSync;
import 'package:edna/hostile/hostile_commands.dart';
import 'package:edna/status/powerplay_page.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/status/gallery_page.dart';
import 'package:edna/status/local_news_page.dart';
import 'package:edna/status/locker_page.dart';
import 'package:edna/status/materials_page.dart';
import 'package:edna/status/missions_page.dart';
import 'package:edna/status/feed_page.dart';
import 'package:edna/status/crime_page.dart';
import 'package:edna/status/mining_page.dart';
import 'package:edna/status/route_page.dart';
import 'package:edna/status/fleet_page.dart';
import 'package:edna/status/galaxy_map_page.dart';
import 'package:edna/status/wing_page.dart';
import 'package:edna/status/camera_suite_page.dart';
import 'package:edna/system_map/system_map_service.dart';

const String title = 'E.D.N.A.';

class EdnaApp extends StatefulWidget {
  EdnaApp({super.key});

  @override
  State<StatefulWidget> createState() => _EdnaAppState();
}

class _EdnaAppState extends State<EdnaApp> with WidgetsBindingObserver {
  UniqueKey _rawLogKey = UniqueKey();

  Map<String, Widget Function()> get _pages => {
    'ship_controls': () => const ShipControlsPage(),
    'ship_status': () => const ShipStatusPage(),
    'on_foot': () => const OnFootPage(),
    'srv': () => const SrvPage(),
    'pilot_information': () => const PilotInformationPage(),
    'system_map': () => const SystemMapPage(),
    'galaxy_map': () => const GalaxyMapPage(),
    'bounty_hunting': () => const BountyHuntingPage(),
    'cargo': () => const CargoPage(),
    'materials': () => const MaterialsPage(),
    'locker': () => const LockerPage(),
    'missions': () => const MissionsPage(),
    'route': () => const RoutePage(),
    'mining': () => const MiningPage(),
    'earnings': () => const EarningsPage(),
    'colonisation': () => const ColonisationPage(),
    'powerplay': () => const PowerplayPage(),
    'codex': () => const CodexPage(),
    'emergency': () => const EmergencyPage(),
    'survey': () => const SurveyPage(),
    'wing': () => const WingPage(),
    'camera_suite': () => const CameraSuitePage(),
    'gallery': () => const GalleryPage(),
    'bookmarks': () => const BookmarksPage(),
    'carrier': () => const CarrierPage(),
    'carrier_cargo': () => const CarrierPage(tab: CarrierTab.cargo),
    'carrier_market': () => const CarrierPage(tab: CarrierTab.market),
    'carrier_bartender': () => const CarrierPage(tab: CarrierTab.bartender),
    'carrier_finance': () => const CarrierPage(tab: CarrierTab.finance),
    'carrier_history': () => const CarrierPage(tab: CarrierTab.history),
    'station': () => const StationPage(),
    'comms': () => const ChatPage(),
    'feed': () => const FeedPage(),
    'crime': () => const CrimePage(),
    'fleet': () => const FleetPage(),
    'galnet_news': () => const GalnetNewsPage(),
    'frontier_news': () => const FrontierNewsPage(),
    'local_news': () => const LocalNewsPage(),
    'preferences': () => SettingsPage(onReset: _resetEventSource),
    'help_about': () => const AboutPage(),
    'raw_log': () => PlayerJournalEventRecordLogWidget(
      key: _rawLogKey,
      eventSource: _eventRecordSource,
    ),
    _gameNotRunningPage: () => const _GameNotRunningPage(),
    _connectionLostPage: () => const _ConnectionLostPage(),
    _startingPage: () => const _StartingPage(),
  };

  late String _currentPage;

  /// The last page of each section of the navigation, see [SectionMemory].
  final SectionMemory _sectionMemory = SectionMemory();

  /// Where the player is: it names the vehicle section of the navigation.
  /// Unknown while no game runs.
  PlayerLocation get _location => _sessionStorage.isGameRunning
      ? PlayerJournal().status.location
      : PlayerLocation.unknown;

  /// The page shown instead of any status page while the game is not running.
  static const _gameNotRunningPage = 'game_not_running';

  /// The page shown instead of the pages which need the server while a client
  /// has no connection to it.
  static const _connectionLostPage = 'connection_lost';

  /// The page shown instead of the pages of the game while their state is not
  /// known yet: the app has just started (or changed its source) and neither
  /// has the journal been read nor did the server answer. Any page of the
  /// game shown then could be wrong - the ship of a game which ended hours
  /// ago.
  static const _startingPage = 'starting';

  /// Whether the server this instance follows answered - or failed to - since
  /// the source was set: until then it is not lost, just not reached yet.
  bool _linkSettled = false;

  /// The pages which show what the server tells: a client without connection
  /// to its server has none of them, see [_effectivePage].
  static const _serverPages = {
    'ship_controls',
    'ship_status',
    'on_foot',
    'srv',
    'pilot_information',
    'system_map',
    'galaxy_map',
    'bounty_hunting',
    'cargo',
    'materials',
    'locker',
    'missions',
    'route',
    'mining',
    'earnings',
    'colonisation',
    'powerplay',
    'survey',
    'wing',
    'camera_suite',
    'gallery',
    'bookmarks',
    'carrier',
    'carrier_cargo',
    'carrier_market',
    'carrier_bartender',
    'carrier_finance',
    'carrier_history',
    'station',
    'comms',
    'feed',
    'crime',
    'fleet',
    'galnet_news',
    'frontier_news',
    'local_news',
  };

  /// Whether this instance gets everything from a server, see [_serverPages].
  bool get _followsServer =>
      EdnaAppSettings().mode == EdnaAppMode.client ||
      serverLinkState.value != null;

  bool get _serverReachable =>
      serverLinkState.value == ServerLinkState.connected;

  /// The pages showing the state of the game: the ship, an SRV, on foot and
  /// the pilot. None of them is shown while the game is not running.
  static const _statusPages = {
    'ship_controls',
    'ship_status',
    'on_foot',
    'srv',
    'pilot_information',
    'system_map',
    'cargo',
    'materials',
    'locker',
    'wing',
    'camera_suite',
  };

  // The galaxy map is not among them: it shows what is known of the galaxy
  // with or without a running game, see `GalaxyMapView`.

  /// Pages which are no status page but ask other services about what the
  /// journal says (where the player is, their depots): shown only once the
  /// journal has been caught up on, or they would ask about places passed
  /// long ago.
  static const _journalPages = {'bounty_hunting', 'colonisation'};

  /// The control pages of the ship, of an SRV and on foot. They are mutually
  /// exclusive: only the one of the location the player is at is shown, see
  /// [_effectivePage].
  static const _locationPages = {'ship_controls', 'on_foot', 'srv'};

  /// The page to show for [page]. While the game is not running no status page
  /// is shown at all, see [_gameNotRunningPage]. Otherwise where the player is
  /// decides which of the location pages can be shown: on foot and in an SRV
  /// those pages, in a ship - or while no game session tells where the player
  /// is - the ship pages.
  String _effectivePage(final String page) {
    // A direct page request or a remembered client tab can outlive a mode change.
    if (page == 'camera_suite' && !_followsServer) return 'gallery';
    if (_followsServer && !_serverReachable && _serverPages.contains(page)) {
      return _linkSettled ? _connectionLostPage : _startingPage;
    }
    if (_sessionStorage.isLoading &&
        (_statusPages.contains(page) || _journalPages.contains(page))) {
      return _startingPage;
    }
    if (!_statusPages.contains(page)) {
      return page;
    }
    if (!_sessionStorage.isGameRunning) {
      return _gameNotRunningPage;
    }
    if (!_locationPages.contains(page)) {
      return page;
    }
    final vehiclePage = vehiclePageFor(PlayerJournal().status.location);
    // Only clients control the ship: a server shows its status instead.
    return vehiclePage == 'ship_controls' && !_followsServer
        ? 'ship_status'
        : vehiclePage;
  }

  /// The page the player was on when it became unavailable - the game stopped
  /// or the connection to the server was lost - and which they have not left
  /// since. It is shown again as soon as it is available again; once the player
  /// goes to another page there is nothing to go back to, see
  /// [_checkAvailability].
  String? _rememberedPage;

  /// Whether the player was told that the page is gone, and so is told that it
  /// is back. A page which never was available (the app has just started and
  /// is not connected yet) is nothing to report.
  bool _seenAvailable = false;
  bool _toldUnavailable = false;

  /// Set by the player going to a page: whatever was remembered is forgotten.
  set currentPage(final String page) {
    setState(() {
      _rememberedPage = null;
      _currentPage = navPageId(page);
      _sectionMemory.remember(_currentPage);
    });
  }

  final GlobalKey<ScaffoldMessengerState> _messenger =
      GlobalKey<ScaffoldMessengerState>();

  /// Goes to the page some part of the app asked for, see [pageRequest].
  void _onPageRequest() {
    final page = pageRequest.value;
    if (page == null || !mounted) return;
    pageRequest.value = null;
    // A client pinned by its server stays where it was pinned.
    if (_pages.containsKey(page) && clientDisplay.value.allows(page)) {
      currentPage = page;
    }
  }

  /// What this client shows changed, see [ClientDisplay]: it goes there and
  /// remembers it for its next start.
  void _onClientDisplay() {
    _rememberDisplay();
    final display = clientDisplay.value;
    if (!mounted) return;
    final page = navPageId(display.constrain(_currentPage, _sectionMemory));
    if (page != _currentPage) {
      currentPage = page;
    } else {
      setState(() {});
    }
  }

  /// Remembers what this client shows and what its server suggested.
  void _rememberDisplay() {
    final settings = EdnaAppSettings();
    final server = settings.serverId;
    if (_followsServer && server != null) {
      settings.rememberedDisplay = rememberDisplay(server);
    }
  }

  /// What the desktop asks the running instance for, through the runner: the
  /// D-Bus actions `show-page` and `toggle-fullscreen` (`edna --page` while
  /// E.D.N.A. runs, `gapplication action com.cathive.edna ...`), and
  /// `quitting` before it quits; see `linux/runner/my_application.cc`.
  Future<void> _onRunnerCall(final MethodCall call) async {
    switch (call.method) {
      case 'showPage':
        requestDesktopPage(call.arguments as String);
      case 'toggleFullscreen':
        await FullscreenKey.toggle();
      case 'windowHidden':
        await desktopWindow.flush();
        await _keepRunningInBackground();
      case 'quitting':
        await _prepareExit();
      default:
        throw MissingPluginException(call.method);
    }
  }

  /// Whether the desktop lets E.D.N.A. run without a window, asked once.
  bool? _background;

  /// The window of the Flatpak was closed and only hidden: E.D.N.A. keeps
  /// running if the desktop allows it, and quits otherwise.
  Future<void> _keepRunningInBackground() async {
    _background ??= await requestBackground(
      tr(
        'E.D.N.A. keeps running while its window is closed. Start it again '
        'to show the window.',
      ),
    );
    if (_background == false) {
      await _prepareExit();
      await FullscreenKey.channel.invokeMethod<void>('quit');
    }
  }

  bool _quitting = false;

  /// The runner also calls this for `edna --quit` and signals. Wait for
  /// hardware handoffs alongside the window state save before replying.
  Future<void> _prepareExit() async {
    // Disconnecting the X52 can notify the mode listener synchronously.
    _quitting = true;
    RavenColonialSync.instance.stop();
    _gameOverlay.dispose();
    X52Display.instance.configure(enabled: false);
    X52Mouse.instance.configure(enabled: false);
    X52ModeActions.instance.configure(enabled: false);
    X52ModeSelector.instance.configure(enabled: false);
    await Future.wait([
      desktopWindow.flush(),
      DeviceLights.lampArray.close(),
      DarkMountKeys.instance.close(),
      DeviceLights.qmk.close(),
      DeviceLights.razer.close(),
    ]);
  }

  /// The window was closed.
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await _prepareExit();
    return AppExitResponse.exit;
  }

  /// Remembers the page of the player when it stops being viewable, tells them
  /// so, and tells them again when it is back. The page itself comes back
  /// without any help: [_currentPage] is not touched, only what is shown for it
  /// changes, see [_effectivePage].
  void _checkAvailability() {
    final link = serverLinkState.value;
    if (link == ServerLinkState.connected || link == ServerLinkState.failed) {
      _linkSettled = true;
    }
    // Nothing known yet: neither gone nor there.
    if (_effectivePage(_currentPage) == _startingPage) return;
    final unavailable = {
      _gameNotRunningPage,
      _connectionLostPage,
    }.contains(_effectivePage(_currentPage));
    final remembered = _rememberedPage;
    if (unavailable && remembered == null) {
      _rememberedPage = _currentPage;
      if (!_seenAvailable) return;
      _toldUnavailable = true;
      final reason = _followsServer && !_serverReachable
          ? tr('the connection to the server is lost')
          : tr('Elite Dangerous is not running');
      _notify(
        tr(
          '{page} is not available: {reason}. It opens again as soon as it is.',
          {'page': pageTitle(_currentPage) ?? _currentPage, 'reason': reason},
        ),
      );
    } else if (!unavailable) {
      _seenAvailable = true;
      _rememberedPage = null;
      final told = _toldUnavailable;
      _toldUnavailable = false;
      if (told && remembered != null && remembered == _currentPage) {
        _notify(
          tr('{page} is available again.', {
            'page': pageTitle(remembered) ?? remembered,
          }),
        );
      }
    }
  }

  /// What the player was last warned about, per service: each warning once.
  final Map<String, CommanderMatch> _warnedMatch = {};

  /// Warns when a key turns out to be another commander's (or cannot be
  /// checked), see `CommanderMatch`.
  void _onCommanderMatch() {
    void check(
      final String service,
      final CommanderMatch match,
      final String? journal,
      final String? account,
    ) {
      final warn =
          match == CommanderMatch.mismatch ||
          match == CommanderMatch.unverifiable;
      if (!warn) {
        if (match == CommanderMatch.match ||
            match == CommanderMatch.notConfigured) {
          _warnedMatch.remove(service);
        }
        return;
      }
      if (_warnedMatch[service] == match) return;
      _warnedMatch[service] = match;
      _notify(match.describe(service, journal: journal, account: account));
    }

    if (!mounted) return;
    final inara = Inara();
    check(
      'Inara',
      inara.commanderMatch,
      inara.commanderName,
      inara.accountCommander,
    );
    final edsm = EdsmAccount.instance;
    check('EDSM', edsm.state, edsm.commander, null);
  }

  /// The game versions the player was told about, see [_onGameVersion].
  final Set<String> _toldFormats = {};

  /// Tells the player - once per game version and run, in a snackbar - that
  /// the journal is of a version E.D.N.A. does not know. It is read anyway.
  void _onGameVersion() {
    final version = _sessionStorage.gameVersion.value;
    final notice = journalFormatNotice(version);
    if (notice == null || !_toldFormats.add(version!) || !mounted) return;
    _notify(notice);
  }

  void _notify(final String message) => _messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Locale _locale = deviceLocale();

  final SessionStorage _sessionStorage = SessionStorage();

  // _resetEventSource starts the appropriate live source after the first frame.
  PlayerJournalEventRecordSource _eventRecordSource =
      PlayerJournalEventRecordSource.empty();

  /// Configures the source of player journal events and the emitter of game
  /// actions, both of which depend on the mode of this instance.
  /// Shows the state of the game and of the login a server instance sends, see
  /// `GameStateMessage`: `null` while the server cannot be reached.
  void _followServer(final GameStateMessage? state) {
    PlayerJournal().followServer(state);
    SessionStorage().applyServerState(state);
    if (state != null) {
      EdnaActions().observeStatus(state.status);
    } else {
      EdnaActions().clearPending();
    }
  }

  void _resetEventSource() {
    setState(() {
      // Whatever the previous source held open - e.g. the connection to a
      // server - is released, it must not feed the state of this instance.
      _eventRecordSource.close();
      _sessionStorage.clear();
      _linkSettled = false;
      final settings = EdnaAppSettings();
      final mode = settings.mode;
      final journalDir = PlayerJournal.journalDirectory();
      // Status.json lives next to the journal, wherever that is configured.
      PlayerJournal().refreshLocation();
      final actions = EdnaActions();
      final frontierAuth = FrontierAuth();
      final inara = Inara();
      RemoteData.instance.remote = null;
      RemoteImages.instance.useServer(null);
      PlannerCommands.instance.remote = null;
      BookmarkCommands.instance.remote = null;
      ColonisationCommands.instance.remote = null;
      HostileCommands.instance.remote = null;
      var followsServer = false;

      if (mode == EdnaAppMode.client ||
          (mode == EdnaAppMode.server && journalDir == null)) {
        final server = settings.serverId == null
            ? null
            : EdnaTrust().serverById(settings.serverId!);
        if (server != null && server.host != null && server.port != null) {
          // The state of the game comes from the server alone, see
          // `_followServer`; until it arrives nothing is known.
          PlayerJournal().followServer(null);
          final source = PlayerJournalEventRecordSource.websocket(
            server.host!,
            server.port!,
            serverFingerprint: server.fingerprint,
            onGameState: _followServer,
            // Servers move: their address changes (DHCP), and a server with
            // several network adapters announces some a client cannot reach.
            // What mDNS announces is tried, but only kept once it worked.
            alternatives: () => [
              for (final service in MdnsManager.instance.services)
                if (service.serverId == server.id)
                  for (final host in service.connectableHosts)
                    (host: host, port: service.port),
            ],
            onReached: (final host, final port) {
              unawaited(
                EdnaTrust().updateServerEndpoint(server.id, host, port),
              );
              RemoteImages.instance.followServer(
                host,
                port,
                server.fingerprint,
              );
            },
          );
          followsServer = true;
          // What this client showed last time with this server.
          restoreDisplay(settings.rememberedDisplay, server.id);
          // Data of the internet - Galnet, EDSM - comes from the server too.
          RemoteData.instance.remote = source.fetchData;
          // So do the images: logos, Galnet.
          RemoteImages.instance.followServer(
            server.host!,
            server.port!,
            server.fingerprint,
          );
          PlannerCommands.instance.remote = source.sendPlanner;
          BookmarkCommands.instance.remote = source.sendBookmark;
          ColonisationCommands.instance.remote = source.sendColonisation;
          HostileCommands.instance.remote = source.sendHostile;
          _eventRecordSource = source;
          // Actions are not triggered here but sent to the server, which has the
          // key bindings of the player and presses the keys on the machine the
          // game runs on.
          actions.configure(
            EdnaAppMode.client,
            transport: source.actionTransport,
          );
          // The same holds for the login at Frontier: this instance asks for it
          // and shows what the server has to say about it.
          frontierAuth.configure(
            EdnaAppMode.client,
            transport: source.authTransport,
          );
          if (journalDir == null && mode == EdnaAppMode.server) {
            debugPrint(
              'No local journal found while in server mode. Switching to client mode.',
            );
          }
        } else {
          // No server to wait for: there is no connection, and that is all.
          _linkSettled = true;
          restoreDisplay(null, '');
          _eventRecordSource = PlayerJournalEventRecordSource.empty();
          PlayerJournal().followLocal();
          actions.configure(EdnaAppMode.client);
          frontierAuth.configure(EdnaAppMode.client);
        }
        WebsocketServer().stop();
        _isServer = false;
        SystemMapService.instance.stop();
        GalaxyService.instance.stop();
        CargoService.instance.stop();
        EdsmAccount.instance.stop();
        EdsmJournalUpload.instance.stop();
        RavenColonialSync.instance.stop();
        EddnUpload.instance.stop();
        EdastroUpload.instance.stop();
        CapiService.instance.stop();
        HudColors().stopWatching();
        // The colours of the server, as it told last time, until it tells.
        HudColors().applyJson(settings.rememberedHud);
        inara.stop();
      } else {
        _eventRecordSource = PlayerJournalEventRecordSource.local(
          path: journalDir,
        );
        // A server shows everything; it suggests for its clients.
        restoreDisplay(null, '');
        PlayerJournal().followLocal();
        // This instance runs where the game runs: it triggers actions itself and
        // does so for the clients connected to it, too.
        actions.configure(EdnaAppMode.server);
        final server = WebsocketServer();
        // And this instance is where players log into Frontier: it talks to
        // Frontier, holds their tokens and tells every client how it went.
        frontierAuth.configure(
          EdnaAppMode.server,
          redirectEndpoints: () => server.reachableEndpoints,
          broadcast: server.broadcastAuth,
        );
        // The same holds for inara.cz: this instance reads the journal, so it
        // is the one which reports it, see `Inara`.
        inara.listenTo(_eventRecordSource);
        // And it is the one which knows the bodies of the system, from the
        // journal and from EDSM, and tells the clients.
        SystemMapService.instance.start();
        GalaxyService.instance.start();
        CargoService.instance.start();
        // The EDSM key is checked against the commander of the journal before
        // it is used for anything.
        EdsmAccount.instance.start();
        // With the key confirmed, and if the player opted in, the journal goes
        // to their EDSM travel log.
        EdsmJournalUpload.instance.listenTo(_eventRecordSource);
        RavenColonialSync.instance.listenTo(_eventRecordSource);
        // And, if the player opted in, what they find to EDDN.
        EddnUpload.instance.listenTo(_eventRecordSource);
        // And to EDAstro, if they switched that on.
        EdastroUpload.instance.listenTo(_eventRecordSource);
        // The colours of the HUD of the game are the colours of the app, and of
        // its clients.
        HudColors()
          ..scheme = settings.hudScheme
          ..watch();
        server.start(
          onActionRequest: actions.trigger,
          onAuthRequest: frontierAuth.handleAuthRequest,
          onAuthCallback: frontierAuth.handleCallback,
        );
        _isServer = true;
      }
      _configureMcp();
      if (!followsServer) {
        _sessionStorage.listenTo(_eventRecordSource);
        if (_isServer) CapiService.instance.listenTo(_eventRecordSource);
      }
      _rawLogKey = UniqueKey();
    });
  }

  set eventRecordSource(
    final PlayerJournalEventRecordSource eventRecordSource,
  ) {
    setState(() {
      _eventRecordSource = eventRecordSource;
      _sessionStorage.listenTo(_eventRecordSource);
      _rawLogKey = UniqueKey();
    });
  }

  void _onLocationChanged() {
    if (mounted) {
      _checkAvailability();
      _configureGameOverlay();
      setState(() {});
    }
  }

  @override
  void didChangeLocales(final List<Locale>? locales) {
    // `build` resolves the language again.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    RavenColonialSync.instance.stop();
    WidgetsBinding.instance.removeObserver(this);
    Inara().removeListener(_onCommanderMatch);
    EdsmAccount.instance.removeListener(_onCommanderMatch);
    pageRequest.removeListener(_onPageRequest);
    clientDisplay.removeListener(_onClientDisplay);
    serverDisplay.removeListener(_rememberDisplay);
    if (FullscreenKey.supported) {
      FullscreenKey.channel.setMethodCallHandler(null);
    }
    unawaited(DesktopBus.instance.stop());
    _sessionStorage.gameVersion.removeListener(_onGameVersion);
    EdnaAppSettings().removeListener(_onSettingsChanged);
    X52ModeSelector.instance.removeListener(_onSettingsChanged);
    HudColors().removeListener(_onSettingsChanged);
    PlayerJournal().removeListener(_onLocationChanged);
    _sessionStorage.removeListener(_onLocationChanged);
    serverLinkState.removeListener(_onLocationChanged);
    _gameOverlay.dispose();
    FullscreenKey.uninstall();
    super.dispose();
  }

  /// Whether this instance reads the journal and serves it, see
  /// `_resetEventSource`.
  bool _isServer = false;

  /// The MCP server runs on a server instance whose player turned it on; so
  /// do the display of the X52 and its ministick as a mouse, the stick next
  /// to the game, the lights of Razer devices and keyboards, and telemetry.
  void _configureMcp() {
    if (_quitting) return;
    final settings = EdnaAppSettings();
    unawaited(
      McpServer.instance.configure(
        enabled: _isServer && settings.mcpEnabled,
        token: settings.mcpToken,
      ),
    );
    final x52 = _isServer && settings.x52Display;
    X52ModeSelector.instance.configure(enabled: x52);
    X52ModeActions.instance.configure(enabled: x52);
    X52Display.instance.configure(enabled: x52);
    DeviceLights.razer.configure(enabled: _isServer && settings.razerChroma);
    DeviceLights.qmk.configure(enabled: _isServer && settings.qmkLights);
    final darkMount = _isServer && settings.darkMount;
    DeviceLights.lampArray.configure(enabled: darkMount);
    DarkMountKeys.instance.configure(
      enabled: darkMount && settings.darkMountKeysOn,
      bindings: EdnaActions().localBindings,
      lights: darkMount ? DeviceLights.lampArray : null,
    );
    // As set up for the mode selected on the stick.
    final mode = X52ModeSelector.instance.mode ?? X52Mode.one;
    X52Mouse.instance.configure(enabled: _isServer && settings.x52Mouse(mode));
    Telemetry.instance.configure(
      enabled: _isServer && settings.telemetryEnabled,
      endpoint: settings.telemetryEndpoint,
      headers: settings.telemetryHeaders,
      logs: settings.telemetryLogs,
      metrics: settings.telemetryMetrics,
    );
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    final settings = EdnaAppSettings();
    _configureMcp();
    // Only a server chooses the colours; clients take its.
    if (_isServer) HudColors().scheme = settings.hudScheme;
    HudFx.enabled.value = settings.hudEffects;
    HudFx.ambient.value = settings.hudAmbient;
    unawaited(LogStore.instance.limitTo(settings.logMaxBytes));
    final timesChanged = timeDisplay != settings.timeDisplay;
    timeDisplay = settings.timeDisplay;
    setState(() {
      _locale = settings.locale ?? deviceLocale();
      TrLocale.language = _locale.languageCode;
    });
    _configureGameOverlay();
    // Times are formatted in the build of every page: all of them again.
    if (timesChanged) {
      void rebuild(final Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    }
  }

  final _gameOverlay = GameOverlay();

  void _configureGameOverlay() {
    final settings = EdnaAppSettings();
    final status = PlayerJournal().status;
    final jump = _sessionStorage.hyperspaceJump;
    final docking = _sessionStorage.dockingTracker.granted;
    final showFlight =
        _sessionStorage.isGameRunning &&
        !_sessionStorage.isLoading &&
        !status.telepresenceMulticrew;
    _gameOverlay.configure(
      enabled: !_quitting && settings.gameOverlay,
      debug: settings.gameOverlayDebug,
      focus: status.guiFocus,
      current: _sessionStorage.currentGalaxySystem,
      jump: showFlight && jump?.carrier == null ? jump : null,
      inHyperspace: status.inHyperspace,
      docking: showFlight && docking?.position != null ? docking : null,
    );
  }

  @override
  void initState() {
    super.initState();
    // The device's language changed: the app follows unless one was chosen.
    WidgetsBinding.instance.addObserver(this);
    ServerStatus.instance.refresh();
    // F11: fullscreen on Linux and Windows.
    FullscreenKey.install();
    HudColors().addListener(_onSettingsChanged);
    // Startup already loaded the settings. Draw the actual page on the
    // first frame so it is ready when the startup overlay fades away.
    EdnaAppSettings().addListener(_onSettingsChanged);
    _configureGameOverlay();
    X52ModeSelector.instance.addListener(_onSettingsChanged);
    // Which pages are shown depends on where the player is and whether the game
    // runs at all, see `_effectivePage`.
    PlayerJournal().addListener(_onLocationChanged);
    _sessionStorage.addListener(_onLocationChanged);
    serverLinkState.addListener(_onLocationChanged);
    // A key of another commander holds data back: the player is told at once.
    Inara().addListener(_onCommanderMatch);
    EdsmAccount.instance.addListener(_onCommanderMatch);
    pageRequest.addListener(_onPageRequest);
    clientDisplay.addListener(_onClientDisplay);
    serverDisplay.addListener(_rememberDisplay);
    _currentPage = navPageId(
      clientDisplay.value.constrain(_sectionMemory.restore(), _sectionMemory),
    );
    // A page asked for before the app was built (`edna --page`).
    _onPageRequest();
    if (FullscreenKey.supported) {
      FullscreenKey.channel.setMethodCallHandler(_onRunnerCall);
    }
    // The state of the game for the Linux desktop, see `DesktopBus`.
    unawaited(DesktopBus.instance.start());
    // A journal of a game version E.D.N.A. does not know: told once, quietly.
    _sessionStorage.gameVersion.addListener(_onGameVersion);
    // Let the first page mount before starting the event source.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _resetEventSource();
      }
    });
  }

  @override
  Widget build(final BuildContext context) {
    final settings = EdnaAppSettings();
    _locale = settings.locale ?? deviceLocale();
    TrLocale.language = _locale.languageCode;
    final display = clientDisplay.value;
    final child = Builder(
      builder: (context) => AdaptiveShell(
        pageKey: _effectivePage(_currentPage),
        title: EdnaAppBarTitle(page: _effectivePage(_currentPage)),
        actions: [
          IconButton(
            key: const ValueKey('info-button'),
            icon: const Icon(Icons.info_outline),
            tooltip: tr('Status & information'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => InfoScreen(
                  connectionLine: EdnaAppSettings().mode == EdnaAppMode.client
                      ? describeServerLink
                      : null,
                  webAddresses: EdnaAppSettings().mode == EdnaAppMode.server
                      ? () => WebsocketServer().webAddresses
                      : null,
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('preferences-button'),
            icon: const Icon(Icons.settings_outlined),
            tooltip: tr('Preferences'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => SettingsPage(onReset: _resetEventSource),
              ),
            ),
          ),
        ],
        body: Column(
          children: [
            // A newer version, told once, see `ClientVersions`.
            const UpdateBanner(),
            Expanded(
              child: _pages.containsKey(_effectivePage(_currentPage))
                  ? _pages[_effectivePage(_currentPage)]!()
                  : Center(child: Text(tr("Page Not Found"))),
            ),
          ],
        ),
        bottomNavigationBar: display.showsPages
            ? subNavigationBar(
                currentPage: _currentPage,
                showClientControls: _followsServer,
                location: _location,
                onPage: (page) => currentPage = page,
              )
            : null,
        // Pinned to a section or a page by its server, a client has
        // no sections to choose from, see `ClientDisplay`.
        navigation: !display.showsSections
            ? null
            : EdnaSectionNavigation(
                currentPage: _currentPage,
                hasCarrier: _sessionStorage.carrier.isKnown,
                showClientControls: _followsServer,
                location: _location,
                // Nothing of what the server tells can be shown without
                // it: say why the pages are empty.
                header: _followsServer && !_serverReachable
                    ? EdnaDrawerHeader(
                        notice: tr('No connection to the server'),
                        noticeDetail: describeServerLink(),
                      )
                    : const EdnaDrawerHeader(),
                onSection: (section) =>
                    currentPage = _sectionMemory.pageFor(section),
              ),
      ),
    );
    return MaterialApp(
      title: title,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: _locale,
      scaffoldMessengerKey: _messenger,
      darkTheme: EdnaTheme.darkTheme,
      theme: EdnaTheme.darkTheme,
      themeMode: ThemeMode.dark,
      builder: (context, child) =>
          EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
      // The colours are those of the HUD, see `HudColors`: whatever was
      // built with the old ones is built again.
      home: KeyedSubtree(
        key: ValueKey((HudColors().accent.toARGB32(), _locale.languageCode)),
        child: child,
      ),
    );
  }
}

/// Shown instead of the status pages while the game is not running. It shows
/// nothing of the state of the game.
class _ConnectionLostPage extends StatelessWidget {
  const _ConnectionLostPage();

  @override
  Widget build(final BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off,
            size: 48,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            tr('No connection to the E.D.N.A. server.'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String?>(
            valueListenable: serverConnectionIssue,
            builder: (final context, final issue, _) => Text(
              issue ?? describeServerLink(),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tr('The view comes back by itself once the connection is up.'),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

/// Shown instead of the pages of the game until their state is known, see
/// `_EdnaAppState._startingPage`.
class _StartingPage extends StatelessWidget {
  const _StartingPage();

  @override
  Widget build(final BuildContext context) =>
      const Center(child: EliteSpinner(key: ValueKey('starting'), size: 80));
}

class _GameNotRunningPage extends StatelessWidget {
  const _GameNotRunningPage();

  @override
  Widget build(final BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.power_settings_new,
          size: 48,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(tr('Elite Dangerous is not running.')),
        // A client which the server does not accept (any more) can not know
        // whether the game runs, and has to be told what to do about it.
        ValueListenableBuilder<String?>(
          valueListenable: serverConnectionIssue,
          builder: (final context, final issue, _) => issue == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    issue,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}

/// The account button of the app bar: how far the login of the player at
/// Frontier has come and the way to log in and out of it.
///
/// An instance in client mode asks its server for the login here as well: the
/// login is performed there and its state comes back over the connection, see
/// `FrontierAuth`.
