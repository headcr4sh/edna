import 'dart:io';

import 'package:edna/help/about_page.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/inara/inara.dart' show Inara;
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
import 'package:edna/news/news_page.dart';
import 'package:edna/network/protocol.dart'
    show AuthStateMessage, FrontierAuthStatus, GameStateMessage;
import 'package:edna/network/mdns_manager.dart' show MdnsManager;
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverConnectionIssue, serverLinkState;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/network/websocket_server.dart';

import 'package:edna/app_mode.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'app_settings.dart';
import 'ed_server_status/ed_server_status.dart'
    show ServerStatus, ServerStatusLabel;

import 'package:edna/status/ship_controls_page.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/galaxy_map/galaxy_service.dart';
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
    'wing': () => const WingPage(),
    'camera_suite': () => const CameraSuitePage(),
    'galnet_news': () => const GalnetNewsPage(),
    'preferences': () => SettingsPage(onReset: _resetEventSource),
    'help_about': () => const AboutPage(),
    'raw_log': () => PlayerJournalEventRecordLogWidget(
      key: _rawLogKey,
      eventSource: _eventRecordSource,
    ),
    _gameNotRunningPage: () => const _GameNotRunningPage(),
  };

  String _currentPage = 'ship_controls';

  /// The page shown instead of any status page while the game is not running.
  static const _gameNotRunningPage = 'game_not_running';

  /// The pages showing the state of the game: the ship, an SRV, on foot and
  /// the pilot. None of them is shown while the game is not running.
  static const _statusPages = {
    'ship_controls',
    'ship_status',
    'on_foot',
    'srv',
    'pilot_information',
    'system_map',
    'galaxy_map',
    'wing',
    'camera_suite',
  };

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
    // The camera suite is controlled from clients only.
    if (page == 'camera_suite' && EdnaAppSettings().mode != EdnaAppMode.client) {
      return _effectivePage('ship_controls');
    }
    // The wing page exists while the player is in a wing only.
    if (page == 'wing' && _sessionStorage.wing == null) {
      return _effectivePage('ship_controls');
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
    return switch (PlayerJournal().status.location) {
      PlayerLocation.onFoot => 'on_foot',
      PlayerLocation.srv => 'srv',
      PlayerLocation.ship || PlayerLocation.unknown =>
        _shipPages.contains(page) ? page : 'ship_controls',
    };
  }

  set currentPage(final String page) {
    setState(() => _currentPage = page);
  }

  Locale _locale = Locale(Platform.localeName);
  ThemeMode _themeMode = ThemeMode.system;

  final _serverStatus = ServerStatus()..refresh();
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
      final settings = EdnaAppSettings();
      final mode = settings.mode;
      final journalDir = PlayerJournal.journalDirectory();
      final actions = EdnaActions();
      final frontierAuth = FrontierAuth();
      final inara = Inara();
      var followsServer = false;

      if (mode == EdnaAppMode.dummy) {
        _eventRecordSource = PlayerJournalEventRecordSource.dummy();
        PlayerJournal().followLocal();
        WebsocketServer().stop();
        SystemMapService.instance.stop();
        GalaxyService.instance.stop();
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
          _eventRecordSource = PlayerJournalEventRecordSource.dummy();
          PlayerJournal().followLocal();
          actions.configure(EdnaAppMode.client);
          frontierAuth.configure(EdnaAppMode.client);
        }
        WebsocketServer().stop();
        SystemMapService.instance.stop();
        GalaxyService.instance.stop();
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
    EdnaAppSettings().removeListener(_onSettingsChanged);
    HudColors().removeListener(_onSettingsChanged);
    PlayerJournal().removeListener(_onLocationChanged);
    _sessionStorage.removeListener(_onLocationChanged);
    super.dispose();
  }

  @override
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
      _themeMode = settings.themeMode;
    });
  }

  @override
  void initState() {
    super.initState();
    HudColors().addListener(_onSettingsChanged);
    _settingsLoaded.then((final settings) {
      // After the first load the listeners are told once, see `initialize`.
      settings.addListener(_onSettingsChanged);
    });
    // Which pages are shown depends on where the player is and whether the game
    // runs at all, see `_effectivePage`.
    PlayerJournal().addListener(_onLocationChanged);
    _sessionStorage.addListener(_onLocationChanged);
    MdnsManager.instance.addListener(_followPairedServers);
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
            _themeMode = settings.themeMode;
            child = Builder(
              builder: (context) => Scaffold(
                appBar: AppBar(
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.appTitle,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        AppLocalizations.of(context)!.appName,
                        textScaler: const TextScaler.linear(0.6),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  actions: const [_FrontierAccountButton()],
                ),
                body: _pages.containsKey(_effectivePage(_currentPage))
                    ? _pages[_effectivePage(_currentPage)]!()
                    : const Center(child: Text("Page Not Found")),
                drawer: Builder(
                  builder: (scaffoldContext) => NavigationDrawer(
                    // Important: Remove any padding from the ListView.
                    tilePadding: EdgeInsets.zero,
                    children: [
                      DrawerHeader(
                        decoration: BoxDecoration(color: Colors.orange),
                        child: Container(
                          width: 32.0,
                          height: 32.0,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(color: Colors.black87, blurRadius: 2.0),
                            ],
                            border: Border.all(
                              color: Colors.deepOrange,
                              width: 2.0,
                            ),
                            image: DecorationImage(
                              image: AssetImage(
                                "assets/icons/ed_logo_clean.png",
                              ),
                              fit: BoxFit.scaleDown,
                            ),
                          ),
                        ),
                      ),
                      ServerStatusLabel(status: _serverStatus),
                      // Only the pages of where the player is are listed, see
                      // `_effectivePage`.
                      // Status pages are only listed while the game runs, see
                      // `_effectivePage`.
                      if (_effectivePage('ship_controls') ==
                          'ship_controls') ...[
                        ListTile(
                          title: const Text('Ship Controls'),
                          subtitle: const Text('Systems & Flight Controls'),
                          leading: const Icon(Icons.tune),
                          onTap: () {
                            currentPage = 'ship_controls';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                        ListTile(
                          title: const Text('Ship Status'),
                          subtitle: const Text('<Ship_name>'),
                          leading: const Icon(Icons.dashboard_outlined),
                          onTap: () {
                            currentPage = 'ship_status';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      ],
                      if (_effectivePage('srv') == 'srv')
                        ListTile(
                          title: const Text('SRV'),
                          subtitle: const Text('Surface Vehicle'),
                          leading: const Icon(Icons.directions_car),
                          onTap: () {
                            currentPage = 'srv';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      if (_effectivePage('on_foot') == 'on_foot')
                        ListTile(
                          title: const Text('On Foot'),
                          subtitle: const Text('Suit & Surroundings'),
                          leading: const Icon(Icons.directions_walk),
                          onTap: () {
                            currentPage = 'on_foot';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      if (_effectivePage('system_map') == 'system_map')
                        ListTile(
                          title: const Text('System Map'),
                          subtitle: Text(
                            _sessionStorage.systemMap?.name ?? 'Current System',
                          ),
                          leading: const Icon(Icons.public),
                          onTap: () {
                            currentPage = 'system_map';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      if (_effectivePage('galaxy_map') == 'galaxy_map')
                        ListTile(
                          title: const Text('Galaxy Map'),
                          subtitle: const Text('Where You Are & Have Been'),
                          leading: const Icon(Icons.blur_circular),
                          onTap: () {
                            currentPage = 'galaxy_map';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      if (_effectivePage('camera_suite') == 'camera_suite')
                        ListTile(
                          title: const Text('Camera Suite'),
                          subtitle: const Text('Photo & Free Camera'),
                          leading: const Icon(Icons.photo_camera),
                          onTap: () {
                            currentPage = 'camera_suite';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      if (_effectivePage('wing') == 'wing')
                        ListTile(
                          title: const Text('Wing'),
                          subtitle: Text(
                            '${_sessionStorage.wing?.members.length ?? 0} '
                            'wing mates',
                          ),
                          leading: const Icon(Icons.groups),
                          onTap: () {
                            currentPage = 'wing';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      if (_effectivePage('pilot_information') ==
                          'pilot_information')
                        ListTile(
                          title: const Text('Pilot Information'),
                          subtitle: const Text('Ranks & Stats'),
                          leading: const Icon(Icons.person_outline),
                          onTap: () {
                            currentPage = 'pilot_information';
                            Scaffold.of(scaffoldContext).closeDrawer();
                          },
                        ),
                      ListTile(
                        title: const Text('Galnet News'),
                        subtitle: const Text('Latest Galnet Intel'),
                        leading: const Icon(Icons.newspaper),
                        onTap: () {
                          currentPage = 'galnet_news';
                          Scaffold.of(scaffoldContext).closeDrawer();
                        },
                      ),
                      ListTile(
                        title: const Text('Preferences'),
                        leading: const Icon(Icons.settings_outlined),
                        onTap: () {
                          Scaffold.of(scaffoldContext).closeDrawer();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  SettingsPage(onReset: _resetEventSource),
                            ),
                          );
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
                const Icon(Icons.error_outline, color: Colors.red, size: 64),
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
            darkTheme: EdnaTheme.darkTheme,
            theme: EdnaTheme.lightTheme,
            themeMode: _themeMode,
            // The colours are those of the HUD, see `HudColors`: whatever was
            // built with the old ones is built again.
            home: KeyedSubtree(
              key: ValueKey(HudColors().accent.toARGB32()),
              child: child,
            ),
          );
        },
  );
}

/// Shown instead of the status pages while the game is not running. It shows
/// nothing of the state of the game.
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
        const Text('Elite Dangerous is not running.'),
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
class _FrontierAccountButton extends StatefulWidget {
  const _FrontierAccountButton();

  @override
  State<_FrontierAccountButton> createState() => _FrontierAccountButtonState();
}

class _FrontierAccountButtonState extends State<_FrontierAccountButton> {
  final OverlayPortalController _controller = OverlayPortalController();

  @override
  Widget build(final BuildContext context) {
    final auth = FrontierAuth();
    return ListenableBuilder(
      listenable: auth,
      builder: (final BuildContext context, final Widget? _) {
        final state = auth.state;
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: OverlayPortal(
            controller: _controller,
            child: IconButton(
              icon: Icon(
                state.status == FrontierAuthStatus.loggedIn
                    ? Icons.account_circle
                    : Icons.account_circle_outlined,
              ),
              tooltip: _tooltip(state),
              onPressed: _controller.show,
            ),
            overlayChildBuilder: (final BuildContext context) =>
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape):
                        _controller.hide,
                  },
                  child: Focus(
                    autofocus: true,
                    child: Stack(
                      alignment: Alignment.topRight,
                      children: [
                        ModalBarrier(onDismiss: _controller.hide),
                        Dialog(
                          child: Container(
                            width: 340,
                            alignment: Alignment.topCenter,
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                            decoration: BoxDecoration(
                              color: Theme.of(context).secondaryHeaderColor,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    IconButton(
                                      onPressed: _controller.hide,
                                      icon: const Icon(Icons.close),
                                      iconSize: 16.0,
                                    ),
                                  ],
                                ),
                                Container(
                                  width: double.infinity,
                                  alignment: Alignment.topCenter,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).cardColor,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  clipBehavior: Clip.hardEdge,
                                  child: _actions(context, state),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ),
        );
      },
    );
  }

  /// What a player can do about the login as it looks right now.
  Widget _actions(final BuildContext context, final AuthStateMessage state) {
    final auth = FrontierAuth();
    return switch (state.status) {
      FrontierAuthStatus.loggedIn => _column([
        Text('Logged in to Frontier as ${state.user ?? '<unknown>'}'),
        OutlinedButton.icon(
          onPressed: () {
            _controller.hide();
            auth.logout();
          },
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
        ),
      ]),
      FrontierAuthStatus.awaitingLogin => _column([
        const Text(
          'Open this address in a browser on the machine the E.D.N.A. server '
          'runs on to log in:',
        ),
        SelectableText(
          state.loginUrl ?? '<none>',
          style: const TextStyle(fontFamily: 'monospace'),
        ),
        _hint(
          'The login is performed by the E.D.N.A. server, so this device '
          'never sees your Frontier password. The browser will warn about the '
          'certificate of the server: it is self-signed, accept it to continue.',
        ),
        TextButton(
          onPressed: auth.cancelLogin,
          child: const Text('Do it later'),
        ),
      ]),
      FrontierAuthStatus.failed => _column([
        Text(
          state.message ?? 'The login at Frontier did not work.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        FilledButton.icon(
          onPressed: auth.login,
          icon: const Icon(Icons.login),
          label: const Text('Try again'),
        ),
      ]),
      FrontierAuthStatus.loggedOut => _column([
        const Text('Not logged in to Frontier.'),
        _hint(
          'E.D.N.A. needs to know which player it is reading the journal '
          'of and may ask Frontier for information about the galaxy.',
        ),
        FilledButton.icon(
          onPressed: auth.login,
          icon: const Icon(Icons.login),
          label: const Text('Log in with Frontier'),
        ),
      ]),
    };
  }

  Widget _column(final List<Widget> children) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final child in children) ...[child, const SizedBox(height: 12)],
    ],
  );

  Widget _hint(final String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  String _tooltip(final AuthStateMessage state) => switch (state.status) {
    FrontierAuthStatus.loggedOut => 'Not logged in to Frontier',
    FrontierAuthStatus.awaitingLogin => 'Waiting for the login at Frontier',
    FrontierAuthStatus.loggedIn =>
      'Logged in to Frontier as ${state.user ?? '<unknown>'}',
    FrontierAuthStatus.failed =>
      'Frontier login failed: ${state.message ?? 'unknown reason'}',
  };
}
