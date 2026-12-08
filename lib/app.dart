import 'dart:io';

import 'package:edna/help/about_page.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/inara/inara.dart' show Inara;
import 'package:edna/edsm/edsm_journal_upload.dart' show EdsmJournalUpload;
import 'package:edna/eddn/eddn_upload.dart' show EddnUpload;
import 'package:edna/frontier/capi_service.dart' show CapiService;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/settings/settings_page.dart';
import 'package:edna/status/ship_status_page.dart';
import 'package:edna/status/on_foot_page.dart';
import 'package:edna/status/srv_page.dart';
import 'package:edna/status/pilot_information_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/material.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/adaptive_shell.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/status/chat_page.dart';
import 'package:edna/status/info_panel.dart'
    show InfoScreen, describeServerLink;
import 'package:edna/news/news_page.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/mdns_manager.dart' show MdnsManager;
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverConnectionIssue, serverLinkState;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/network/websocket_server.dart';

import 'package:edna/app_mode.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_colors.dart' show HudColors;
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

class _EdnaAppState extends State<EdnaApp> {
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
    'missions': () => const MissionsPage(),
    'route': () => const RoutePage(),
    'mining': () => const MiningPage(),
    'wing': () => const WingPage(),
    'camera_suite': () => const CameraSuitePage(),
    'comms': () => const ChatPage(),
    'feed': () => const FeedPage(),
    'crime': () => const CrimePage(),
    'fleet': () => const FleetPage(),
    'galnet_news': () => const GalnetNewsPage(),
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

  String _currentPage = 'ship_controls';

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
    'missions',
    'route',
    'mining',
    'wing',
    'camera_suite',
    'comms',
    'feed',
    'crime',
    'fleet',
    'galnet_news',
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
    'wing',
    'camera_suite',
  };

  // The galaxy map is not among them: it shows what is known of the galaxy
  // with or without a running game, see `GalaxyMapView`.

  /// The pages of the ship, of an SRV and on foot. They are mutually exclusive:
  /// only the pages of the location the player is at are shown, see
  /// [_effectivePage].
  static const _shipPages = {'ship_controls', 'ship_status'};
  static const _locationPages = {
    'ship_controls',
    'ship_status',
    'on_foot',
    'srv',
  };

  /// The page to show for [page]. While the game is not running no status page
  /// is shown at all, see [_gameNotRunningPage]. Otherwise where the player is
  /// decides which of the location pages can be shown: on foot and in an SRV
  /// those pages, in a ship - or while no game session tells where the player
  /// is - the ship pages.
  String _effectivePage(final String page) {
    if (_followsServer && !_serverReachable && _serverPages.contains(page)) {
      return _linkSettled ? _connectionLostPage : _startingPage;
    }
    // The camera suite is controlled from clients only.
    if (page == 'camera_suite' &&
        EdnaAppSettings().mode != EdnaAppMode.client) {
      return _effectivePage('ship_controls');
    }
    // The wing page exists while the player is in a wing only.
    if (page == 'wing' && _sessionStorage.wing == null) {
      return _effectivePage('ship_controls');
    }
    if (!_statusPages.contains(page)) {
      return page;
    }
    if (_sessionStorage.isLoading) {
      return _startingPage;
    }
    if (!_sessionStorage.isGameRunning) {
      return _gameNotRunningPage;
    }
    if (!_locationPages.contains(page)) {
      return page;
    }
    return switch (PlayerJournal().status.location) {
      PlayerLocation.onFoot => 'on_foot',
      PlayerLocation.srv => 'srv',
      PlayerLocation.ship || PlayerLocation.unknown =>
        _shipPages.contains(page) ? page : 'ship_controls',
    };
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
      _currentPage = page;
    });
  }

  final GlobalKey<ScaffoldMessengerState> _messenger =
      GlobalKey<ScaffoldMessengerState>();

  /// Goes to the page some part of the app asked for, see [pageRequest].
  void _onPageRequest() {
    final page = pageRequest.value;
    if (page == null || !mounted) return;
    pageRequest.value = null;
    if (_pages.containsKey(page)) currentPage = page;
  }

  /// What the player sees of a page in words.
  String _pageTitle(final String page) => switch (page) {
    'ship_controls' => tr('Ship Controls'),
    'ship_status' => tr('Ship Status'),
    'srv' => 'SRV',
    'on_foot' => tr('On Foot'),
    'system_map' => tr('System Map'),
    'galaxy_map' => tr('Galaxy Map'),
    'bounty_hunting' => tr('Bounty Hunting'),
    'cargo' => tr('Cargo'),
    'missions' => tr('Missions'),
    'route' => tr('Route'),
    'mining' => tr('Mining'),
    'camera_suite' => tr('Camera Suite'),
    'wing' => tr('Wing'),
    'pilot_information' => tr('Pilot Information'),
    'comms' => tr('Comms'),
    'feed' => tr('Feed'),
    'crime' => tr('Vouchers & Legal'),
    'fleet' => tr('Fleet & Carrier'),
    'galnet_news' => tr('Galnet News'),
    _ => page,
  };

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
          {'page': _pageTitle(_currentPage), 'reason': reason},
        ),
      );
    } else if (!unavailable) {
      _seenAvailable = true;
      _rememberedPage = null;
      final told = _toldUnavailable;
      _toldUnavailable = false;
      if (told && remembered != null && remembered == _currentPage) {
        _notify(
          tr('{page} is available again.', {'page': _pageTitle(remembered)}),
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

  Locale _locale = Locale(Platform.localeName);

  final SessionStorage _sessionStorage = SessionStorage();

  late PlayerJournalEventRecordSource _eventRecordSource;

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
      var followsServer = false;

      if (mode == EdnaAppMode.dummy) {
        _eventRecordSource = PlayerJournalEventRecordSource.dummy();
        PlayerJournal().followLocal();
        WebsocketServer().stop();
        SystemMapService.instance.stop();
        GalaxyService.instance.stop();
        CargoService.instance.stop();
        EdsmAccount.instance.stop();
        EdsmJournalUpload.instance.stop();
        EddnUpload.instance.stop();
        CapiService.instance.stop();
        HudColors().stopWatching();
        HudColors().matrix = null;
        actions.configure(EdnaAppMode.dummy);
        frontierAuth.configure(EdnaAppMode.dummy);
        inara.stop();
      } else if (mode == EdnaAppMode.client ||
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
          );
          followsServer = true;
          // Data of the internet - Galnet, EDSM - comes from the server too.
          RemoteData.instance.remote = source.fetchData;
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
          _eventRecordSource = PlayerJournalEventRecordSource.dummy();
          PlayerJournal().followLocal();
          actions.configure(EdnaAppMode.client);
          frontierAuth.configure(EdnaAppMode.client);
        }
        WebsocketServer().stop();
        SystemMapService.instance.stop();
        GalaxyService.instance.stop();
        CargoService.instance.stop();
        EdsmAccount.instance.stop();
        EdsmJournalUpload.instance.stop();
        EddnUpload.instance.stop();
        CapiService.instance.stop();
        HudColors().stopWatching();
        inara.stop();
      } else {
        _eventRecordSource = PlayerJournalEventRecordSource.local(
          path: journalDir,
        );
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
        // And, if the player opted in, what they find to EDDN.
        EddnUpload.instance.listenTo(_eventRecordSource);
        // And with the Frontier login, what the Companion API knows.
        CapiService.instance.listenTo(_eventRecordSource);
        // The colours of the HUD of the game are the colours of the app, and of
        // its clients.
        HudColors().watch();
        server.start(
          onActionRequest: actions.trigger,
          onAuthRequest: frontierAuth.handleAuthRequest,
          onAuthCallback: frontierAuth.handleCallback,
        );
      }
      if (!followsServer) {
        _sessionStorage.listenTo(_eventRecordSource);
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

  _EdnaAppState() {
    _eventRecordSource = PlayerJournalEventRecordSource.local();
    _sessionStorage.listenTo(_eventRecordSource);
  }

  void _onLocationChanged() {
    if (mounted) {
      _checkAvailability();
      setState(() {});
    }
  }

  /// Paired servers move: their address changes (DHCP) and they fall back to
  /// another port while the preferred one is taken. The servers announce
  /// themselves with their id, so the address a paired server was last reached
  /// at is corrected from what is announced - unless it is reached right now.
  void _followPairedServers() {
    final settings = EdnaAppSettings();
    if (settings.mode != EdnaAppMode.client) return;
    for (final service in MdnsManager.instance.services) {
      final id = service.serverId;
      final paired = id == null ? null : EdnaTrust().serverById(id);
      if (id == null ||
          paired == null ||
          (paired.host == service.host && paired.port == service.port)) {
        continue;
      }
      final selected = settings.serverId == id;
      if (selected && serverLinkState.value == ServerLinkState.connected) {
        continue;
      }
      EdnaTrust().updateServerEndpoint(id, service.host, service.port).then((
        final changed,
      ) {
        if (changed && selected && mounted) _resetEventSource();
      });
    }
  }

  @override
  void dispose() {
    MdnsManager.instance.removeListener(_followPairedServers);
    Inara().removeListener(_onCommanderMatch);
    EdsmAccount.instance.removeListener(_onCommanderMatch);
    pageRequest.removeListener(_onPageRequest);
    _sessionStorage.gameVersion.removeListener(_onGameVersion);
    EdnaAppSettings().removeListener(_onSettingsChanged);
    HudColors().removeListener(_onSettingsChanged);
    PlayerJournal().removeListener(_onLocationChanged);
    _sessionStorage.removeListener(_onLocationChanged);
    serverLinkState.removeListener(_onLocationChanged);
    super.dispose();
  }

  /// The settings are loaded once. Asking for them in `build` made every build
  /// load them again, which notified the listeners, which rebuilt: the app
  /// rebuilt - and re-laid out its pages - over and over.
  late final Future<EdnaAppSettings> _settingsLoaded = EdnaAppSettings()
      .initialize();

  void _onSettingsChanged() {
    if (!mounted) return;
    final settings = EdnaAppSettings();
    setState(() {
      _locale = settings.locale;
      TrLocale.language = _locale.languageCode;
    });
  }

  @override
  void initState() {
    super.initState();
    ServerStatus.instance.refresh();
    HudColors().addListener(_onSettingsChanged);
    _settingsLoaded.then((final settings) {
      // After the first load the listeners are told once, see `initialize`.
      settings.addListener(_onSettingsChanged);
    });
    // Which pages are shown depends on where the player is and whether the game
    // runs at all, see `_effectivePage`.
    PlayerJournal().addListener(_onLocationChanged);
    _sessionStorage.addListener(_onLocationChanged);
    serverLinkState.addListener(_onLocationChanged);
    MdnsManager.instance.addListener(_followPairedServers);
    // A key of another commander holds data back: the player is told at once.
    Inara().addListener(_onCommanderMatch);
    EdsmAccount.instance.addListener(_onCommanderMatch);
    pageRequest.addListener(_onPageRequest);
    // A journal of a game version E.D.N.A. does not know: told once, quietly.
    _sessionStorage.gameVersion.addListener(_onGameVersion);
    // Use addPostFrameCallback to initialize after build has run and settings loaded correctly
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _resetEventSource();
      }
    });
  }

  @override
  Widget build(final BuildContext context) => FutureBuilder<EdnaAppSettings>(
    future: _settingsLoaded,
    builder:
        (
          final BuildContext context,
          final AsyncSnapshot<EdnaAppSettings> snapshot,
        ) {
          Widget child;
          if (snapshot.hasData) {
            final settings = snapshot.requireData;
            _locale = settings.locale;
            TrLocale.language = _locale.languageCode;
            child = Builder(
              builder: (context) => AdaptiveShell(
                appBar: AppBar(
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
                            connectionLine:
                                EdnaAppSettings().mode == EdnaAppMode.client
                                ? describeServerLink
                                : null,
                            webAddresses:
                                EdnaAppSettings().mode == EdnaAppMode.server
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
                          builder: (context) =>
                              SettingsPage(onReset: _resetEventSource),
                        ),
                      ),
                    ),
                  ],
                ),
                body: _pages.containsKey(_effectivePage(_currentPage))
                    ? _pages[_effectivePage(_currentPage)]!()
                    : Center(child: Text(tr("Page Not Found"))),
                navigation: Builder(
                  builder: (scaffoldContext) => NavigationDrawer(
                    // Important: Remove any padding from the ListView.
                    tilePadding: EdgeInsets.zero,
                    children: [
                      const EdnaDrawerHeader(),
                      // Nothing of what the server tells can be shown without
                      // it: say why the list is short.
                      if (_followsServer && !_serverReachable)
                        ListTile(
                          leading: const Icon(Icons.cloud_off),
                          title: Text(tr('No connection to the server')),
                          subtitle: Text(describeServerLink()),
                        ),
                      // Only the pages of where the player is are listed, see
                      // `_effectivePage`.
                      // Status pages are only listed while the game runs, see
                      // `_effectivePage`.
                      if (_effectivePage('ship_controls') ==
                          'ship_controls') ...[
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'ship_controls',
                          title: Text(tr('Ship Controls').toUpperCase()),
                          subtitle: Text(tr('Systems & Flight Controls')),
                          leading: const Icon(Icons.tune),
                          onTap: () {
                            currentPage = 'ship_controls';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'ship_status',
                          title: Text(tr('Ship Status').toUpperCase()),
                          subtitle: Text(tr('<Ship_name>')),
                          leading: const Icon(Icons.dashboard_outlined),
                          onTap: () {
                            currentPage = 'ship_status';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      ],
                      if (_effectivePage('srv') == 'srv')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'srv',
                          title: const Text('SRV'),
                          subtitle: Text(tr('Surface Vehicle')),
                          leading: const Icon(Icons.directions_car),
                          onTap: () {
                            currentPage = 'srv';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('on_foot') == 'on_foot')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'on_foot',
                          title: Text(tr('On Foot').toUpperCase()),
                          subtitle: Text(tr('Suit & Surroundings')),
                          leading: const Icon(Icons.directions_walk),
                          onTap: () {
                            currentPage = 'on_foot';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('system_map') == 'system_map')
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'system_map',
                          title: Text(tr('System Map').toUpperCase()),
                          subtitle: Text(
                            _sessionStorage.systemMap?.name ??
                                tr('Current System'),
                          ),
                          leading: const Icon(Icons.public),
                          onTap: () {
                            currentPage = 'system_map';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('cargo') == 'cargo')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'cargo',
                          title: Text(tr('Cargo').toUpperCase()),
                          subtitle: Text(navSubtitle('cargo')),
                          leading: const Icon(Icons.inventory_2_outlined),
                          onTap: () {
                            currentPage = 'cargo';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('missions') == 'missions')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'missions',
                          title: Text(tr('Missions').toUpperCase()),
                          subtitle: Text(navSubtitle('missions')),
                          leading: const Icon(Icons.assignment_outlined),
                          onTap: () {
                            currentPage = 'missions';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('route') == 'route')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'route',
                          title: Text(tr('Route').toUpperCase()),
                          subtitle: Text(navSubtitle('route')),
                          leading: const Icon(Icons.route),
                          onTap: () {
                            currentPage = 'route';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('mining') == 'mining')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'mining',
                          title: Text(tr('Mining').toUpperCase()),
                          subtitle: Text(navSubtitle('mining')),
                          leading: const Icon(Icons.diamond_outlined),
                          onTap: () {
                            currentPage = 'mining';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('galaxy_map') == 'galaxy_map')
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'galaxy_map',
                          title: Text(tr('Galaxy Map').toUpperCase()),
                          subtitle: Text(tr('Where You Are & Have Been')),
                          leading: const Icon(Icons.blur_circular),
                          onTap: () {
                            currentPage = 'galaxy_map';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('bounty_hunting') == 'bounty_hunting')
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'bounty_hunting',
                          title: Text(tr('Bounty Hunting').toUpperCase()),
                          subtitle: Text(navSubtitle('bounty_hunting')),
                          leading: const Icon(Icons.gps_fixed),
                          onTap: () {
                            currentPage = 'bounty_hunting';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('camera_suite') == 'camera_suite')
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'camera_suite',
                          title: Text(tr('Camera Suite').toUpperCase()),
                          subtitle: Text(tr('Photo & Free Camera')),
                          leading: const Icon(Icons.photo_camera),
                          onTap: () {
                            currentPage = 'camera_suite';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('wing') == 'wing')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'wing',
                          title: Text(tr('Wing').toUpperCase()),
                          subtitle: Text(
                            tr('{count} wing mates', {
                              'count':
                                  _sessionStorage.wing?.members.length ?? 0,
                            }),
                          ),
                          leading: const Icon(Icons.groups),
                          onTap: () {
                            currentPage = 'wing';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('pilot_information') ==
                          'pilot_information')
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) ==
                              'pilot_information',
                          title: Text(tr('Pilot Information').toUpperCase()),
                          subtitle: Text(tr('Ranks & Stats')),
                          leading: const Icon(Icons.person_outline),
                          onTap: () {
                            currentPage = 'pilot_information';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('comms') == 'comms')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'comms',
                          title: Text(tr('Comms').toUpperCase()),
                          subtitle: Text(tr('Messages & Commanders')),
                          leading: const Icon(Icons.forum_outlined),
                          onTap: () {
                            currentPage = 'comms';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('crime') == 'crime')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'crime',
                          title: Text(tr('Vouchers & Legal').toUpperCase()),
                          subtitle: Text(navSubtitle('crime')),
                          leading: const Icon(Icons.gavel),
                          onTap: () {
                            currentPage = 'crime';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('fleet') == 'fleet')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'fleet',
                          title: Text(tr('Fleet & Carrier').toUpperCase()),
                          subtitle: Text(navSubtitle('fleet')),
                          leading: const Icon(Icons.directions_boat_outlined),
                          onTap: () {
                            currentPage = 'fleet';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('feed') == 'feed')
                        ListTile(
                          selected: _effectivePage(_currentPage) == 'feed',
                          title: Text(tr('Feed').toUpperCase()),
                          subtitle: Text(navSubtitle('feed')),
                          leading: const Icon(Icons.notifications_none),
                          onTap: () {
                            currentPage = 'feed';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                      if (_effectivePage('galnet_news') == 'galnet_news')
                        ListTile(
                          selected:
                              _effectivePage(_currentPage) == 'galnet_news',
                          title: Text(tr('Galnet News').toUpperCase()),
                          subtitle: Text(tr('Latest Galnet Intel')),
                          leading: const Icon(Icons.newspaper),
                          onTap: () {
                            currentPage = 'galnet_news';
                            Scaffold.maybeOf(scaffoldContext)?.closeDrawer();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            );
          } else if (snapshot.hasError) {
            child = Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.error_outline, color: EdnaTheme.danger, size: 64),
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(snapshot.error.toString()),
                ),
              ],
            );
          } else {
            child = SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(),
            );
          }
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
              key: ValueKey((
                HudColors().accent.toARGB32(),
                _locale.languageCode,
              )),
              child: child,
            ),
          );
        },
  );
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
