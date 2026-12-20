import 'package:edna/l10n/dates.dart' show timeDisplay;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:edna/window/fullscreen.dart' show FullscreenKey;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/camera_suite_page.dart';
import 'package:edna/status/bounty_hunting_page.dart';
import 'package:edna/status/cargo_page.dart';
import 'package:edna/status/bookmarks_page.dart';
import 'package:edna/status/carrier_page.dart';
import 'package:edna/status/station_page.dart';
import 'package:edna/status/earnings_page.dart';
import 'package:edna/status/colonisation_page.dart';
import 'package:edna/codex/codex_page.dart';
import 'package:edna/status/emergency_page.dart';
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
import 'package:edna/status/on_foot_page.dart';
import 'package:edna/status/pilot_information_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/ship_controls_page.dart';
import 'package:edna/status/ship_status_page.dart';
import 'package:edna/status/srv_page.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/status/wing_page.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/adaptive_shell.dart';
import 'package:edna/nav_structure.dart';
import 'package:edna/network/client_display.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/navigation.dart';
import 'package:edna/news/frontier_news_page.dart' show FrontierNewsPage;
import 'package:edna/news/news_page.dart' show GalnetNewsPage;
import 'package:edna/status/chat_page.dart';
import 'package:edna/status/info_panel.dart' show InfoScreen;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/web_client/web_connection.dart';
import 'package:material_ui/material_ui.dart';

/// The E.D.N.A. app as a web page: the client of the server which delivered
/// the page, and only of that one. Until the browser is paired it asks for the
/// code; afterwards it shows the same pages as an app in client mode.
class EdnaWebApp extends StatefulWidget {
  const EdnaWebApp({super.key, required this.connection});

  final WebClientConnection connection;

  @override
  State<EdnaWebApp> createState() => _EdnaWebAppState();
}

class _EdnaWebAppState extends State<EdnaWebApp> {
  @override
  void initState() {
    super.initState();
    _apply();
    EdnaAppSettings().addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    EdnaAppSettings().removeListener(_onSettingsChanged);
    super.dispose();
  }

  /// Takes on the preferences of this browser, see `SettingsPage`.
  void _apply() {
    final settings = EdnaAppSettings();
    TrLocale.language = (settings.locale ?? deviceLocale()).languageCode;
    timeDisplay = settings.timeDisplay;
    HudFx.enabled.value = settings.hudEffects;
    HudFx.ambient.value = settings.hudAmbient;
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    final language = TrLocale.language;
    final times = timeDisplay;
    _apply();
    setState(() {});
    // Texts and times are made in the build of every page: all of them again.
    if (language != TrLocale.language || times != timeDisplay) {
      void rebuild(final Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    }
  }

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    // The colours of the HUD of the game are the colours of the page.
    listenable: HudColors(),
    builder: (final context, _) => KeyedSubtree(
      key: ValueKey(EdnaTheme.orange),
      child: MaterialApp(
        title: 'E.D.N.A.',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(TrLocale.language),
        darkTheme: EdnaTheme.darkTheme,
        theme: EdnaTheme.darkTheme,
        themeMode: ThemeMode.dark,
        builder: (context, child) =>
            EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
        home: ListenableBuilder(
          listenable: widget.connection,
          builder: (final context, _) => switch (widget.connection.state) {
            WebLinkState.needsPairing || WebLinkState.unpaired =>
              WebPairingPage(connection: widget.connection),
            _ => WebShell(connection: widget.connection),
          },
        ),
      ),
    ),
  );
}

/// Asks for the code the server shows while it is in pairing mode.
class WebPairingPage extends StatefulWidget {
  const WebPairingPage({super.key, required this.connection, this.code});

  final WebClientConnection connection;

  /// A code to start with, e.g. from the address of the page.
  final String? code;

  @override
  State<WebPairingPage> createState() => _WebPairingPageState();
}

class _WebPairingPageState extends State<WebPairingPage> {
  late final _code = TextEditingController(text: widget.code);
  late final _name = TextEditingController(text: widget.connection.deviceName);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.connection.pair(_code.text, _name.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    final notice = widget.connection.message;
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Text(tr('Pair this browser'), style: text.titleLarge),
              const SizedBox(height: 8),
              Text(
                tr(
                  'On the computer which runs Elite Dangerous, open the '
                  'preferences of E.D.N.A., choose "Pair new device" and enter '
                  'the six digits it shows.',
                ),
              ),
              if (notice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    notice,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('pair-code'),
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(labelText: tr('Pairing code')),
                onSubmitted: (_) => _pair(),
              ),
              TextField(
                key: const ValueKey('pair-name'),
                controller: _name,
                decoration: InputDecoration(
                  labelText: tr('Name of this browser'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    key: const ValueKey('pair-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('pair-button'),
                onPressed: _busy ? null : _pair,
                child: Text(_busy ? tr('Pairing…') : tr('Pair')),
              ),
              const SizedBox(height: 24),
              Text(
                tr(
                  'The server uses a certificate it made itself, which is why '
                  'your browser warned you. Only enter the code if this '
                  'address is the one of your own computer.',
                ),
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pages of the connected web client with their drawer.
class WebShell extends StatefulWidget {
  const WebShell({super.key, required this.connection});

  final WebClientConnection connection;

  @override
  State<WebShell> createState() => _WebShellState();
}

class _Page {
  const _Page(this.id, this.title, this.icon, this.build);
  final String id;
  final String title;
  final IconData icon;
  final Widget Function() build;
}

/// The pages which need no server: help in distress is never out of reach,
/// and the codex only links to the wiki.
const _withoutServer = {'emergency', 'codex'};

const _needsGame = {
  'ship_controls',
  'ship_status',
  'srv',
  'on_foot',
  'system_map',
  'camera_suite',
  'wing',
  'pilot_information',
};

class _WebShellState extends State<WebShell> {
  late String _selected;

  /// The page the visitor was on when it stopped being viewable and which they
  /// have not left since: it is shown again when it is back, see [_check].
  bool _unavailableTold = false;
  bool _seenAvailable = false;

  bool _viewable(final String page) =>
      _withoutServer.contains(page) ||
      widget.connection.state == WebLinkState.connected &&
          (SessionStorage().isGameRunning || !_needsGame.contains(page));

  /// Tells the visitor when the page they are on is gone and when it is back.
  /// The page stays selected, so it comes back by itself; going to another
  /// page is the only thing which moves the visitor.
  void _check() {
    if (!mounted) return;
    final viewable = _viewable(_selected);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (!viewable && _seenAvailable && !_unavailableTold) {
      _unavailableTold = true;
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.connection.state != WebLinkState.connected
                  ? tr(
                      'The connection to the server is lost. The view opens again as soon as it is back.',
                    )
                  : tr(
                      'Elite Dangerous is not running. The view opens again as soon as it is.',
                    ),
            ),
          ),
        );
    } else if (viewable) {
      if (_unavailableTold) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(tr('The view is available again.'))),
          );
      }
      _seenAvailable = true;
      _unavailableTold = false;
    }
  }

  @override
  void initState() {
    super.initState();
    widget.connection.addListener(_check);
    SessionStorage().addListener(_check);
    pageRequest.addListener(_onPageRequest);
    clientDisplay.addListener(_onClientDisplay);
    serverDisplay.addListener(_rememberDisplay);
    // Pinned as remembered from the start, see `main`.
    _selected = navPageId(
      clientDisplay.value.constrain(_sectionMemory.restore(), _sectionMemory),
    );
    // Follows the browser in and out of fullscreen, see `FullscreenButton`.
    FullscreenKey.install();
  }

  /// Goes to the page some part of the app asked for, see [pageRequest].
  void _onPageRequest() {
    final page = pageRequest.value;
    if (page == null || !mounted) return;
    pageRequest.value = null;
    // A browser pinned by its server stays where it was pinned.
    if (clientDisplay.value.allows(page)) _select(page);
  }

  /// What this browser shows changed, see [ClientDisplay]: it goes there and
  /// remembers it for its next start.
  void _onClientDisplay() {
    _rememberDisplay();
    final display = clientDisplay.value;
    if (!mounted) return;
    final page = navPageId(display.constrain(_selected, _sectionMemory));
    if (page != _selected) _select(page);
  }

  /// Remembers what this browser shows and what its server suggested.
  void _rememberDisplay() =>
      EdnaAppSettings().rememberedDisplay = rememberDisplay(webServer);

  @override
  void dispose() {
    widget.connection.removeListener(_check);
    SessionStorage().removeListener(_check);
    pageRequest.removeListener(_onPageRequest);
    clientDisplay.removeListener(_onClientDisplay);
    serverDisplay.removeListener(_rememberDisplay);
    FullscreenKey.uninstall();
    super.dispose();
  }

  /// The page for [id]: where the player is decides what the controls page
  /// of the vehicle section shows.
  _Page _page(final String id) {
    final effective = id == 'ship_controls'
        ? vehiclePageFor(PlayerJournal().status.location)
        : id;
    return switch (effective) {
      'on_foot' => _Page(
        id,
        tr('On Foot'),
        Icons.directions_walk,
        () => const OnFootPage(),
      ),
      'srv' => _Page(id, 'SRV', Icons.directions_car, () => const SrvPage()),
      'ship_controls' => _Page(
        id,
        tr('Ship Controls'),
        Icons.tune,
        () => const ShipControlsPage(),
      ),
      'ship_status' => _Page(
        id,
        tr('Ship Status'),
        Icons.dashboard_outlined,
        () => const ShipStatusPage(),
      ),
      'system_map' => _Page(
        id,
        tr('System Map'),
        Icons.public,
        () => const SystemMapPage(),
      ),
      'cargo' => _Page(
        id,
        tr('Cargo'),
        Icons.inventory_2_outlined,
        () => const CargoPage(),
      ),
      'materials' => _Page(
        id,
        tr('Materials'),
        Icons.science_outlined,
        () => const MaterialsPage(),
      ),
      'locker' => _Page(
        id,
        tr('Locker'),
        Icons.luggage_outlined,
        () => const LockerPage(),
      ),
      'local_news' => _Page(
        id,
        tr('Local News'),
        Icons.location_city,
        () => const LocalNewsPage(),
      ),
      'gallery' => _Page(
        id,
        tr('Gallery'),
        Icons.photo_library_outlined,
        () => const GalleryPage(),
      ),
      'bookmarks' => _Page(
        id,
        tr('Bookmarks'),
        Icons.bookmarks_outlined,
        () => const BookmarksPage(),
      ),
      'station' => _Page(
        id,
        tr('Station'),
        Icons.storefront_outlined,
        () => const StationPage(),
      ),
      'survey' => _Page(
        id,
        tr('Exploration'),
        Icons.travel_explore,
        () => const SurveyPage(),
      ),
      'earnings' => _Page(
        id,
        tr('Earnings'),
        Icons.payments_outlined,
        () => const EarningsPage(),
      ),
      'colonisation' => _Page(
        id,
        tr('Colonisation'),
        Icons.construction,
        () => const ColonisationPage(),
      ),
      'powerplay' => _Page(
        id,
        tr('Powerplay'),
        Icons.bolt,
        () => const PowerplayPage(),
      ),
      'codex' => _Page(
        id,
        tr('Codex'),
        Icons.menu_book_outlined,
        () => const CodexPage(),
      ),
      'emergency' => _Page(
        id,
        tr('Emergency'),
        Icons.sos,
        () => const EmergencyPage(),
      ),
      'carrier' => _Page(
        id,
        tr('Fleet Carrier'),
        Icons.directions_boat_outlined,
        () => const CarrierPage(),
      ),
      'carrier_cargo' => _Page(
        id,
        tr('Cargo'),
        Icons.inventory_2_outlined,
        () => const CarrierPage(tab: CarrierTab.cargo),
      ),
      'carrier_market' => _Page(
        id,
        tr('Market'),
        Icons.storefront_outlined,
        () => const CarrierPage(tab: CarrierTab.market),
      ),
      'carrier_bartender' => _Page(
        id,
        tr('Bartender'),
        Icons.local_bar_outlined,
        () => const CarrierPage(tab: CarrierTab.bartender),
      ),
      'carrier_finance' => _Page(
        id,
        tr('Finance'),
        Icons.account_balance_wallet_outlined,
        () => const CarrierPage(tab: CarrierTab.finance),
      ),
      'carrier_history' => _Page(
        id,
        tr('History'),
        Icons.route,
        () => const CarrierPage(tab: CarrierTab.history),
      ),
      'missions' => _Page(
        id,
        tr('Missions'),
        Icons.assignment_outlined,
        () => const MissionsPage(),
      ),
      'route' => _Page(id, tr('Route'), Icons.route, () => const RoutePage()),
      'mining' => _Page(
        id,
        tr('Mining'),
        Icons.diamond_outlined,
        () => const MiningPage(),
      ),
      'galaxy_map' => _Page(
        id,
        tr('Galaxy Map'),
        Icons.blur_circular,
        () => const GalaxyMapPage(),
      ),
      'bounty_hunting' => _Page(
        id,
        tr('Bounty Hunting'),
        Icons.gps_fixed,
        () => const BountyHuntingPage(),
      ),
      'camera_suite' => _Page(
        id,
        tr('Camera Suite'),
        Icons.photo_camera,
        () => const CameraSuitePage(),
      ),
      'wing' => _Page(id, tr('Wing'), Icons.groups, () => const WingPage()),
      'pilot_information' => _Page(
        id,
        tr('Pilot Information'),
        Icons.person_outline,
        () => const PilotInformationPage(),
      ),
      'comms' => _Page(
        id,
        tr('Comms'),
        Icons.forum_outlined,
        () => const ChatPage(),
      ),
      'crime' => _Page(
        id,
        tr('Vouchers & Legal'),
        Icons.gavel,
        () => const CrimePage(),
      ),
      'fleet' => _Page(
        id,
        tr('Fleet & Carrier'),
        Icons.directions_boat_outlined,
        () => const FleetPage(),
      ),
      'feed' => _Page(
        id,
        tr('Feed'),
        Icons.notifications_none,
        () => const FeedPage(),
      ),
      'frontier_news' => _Page(
        id,
        tr('News from Frontier'),
        Icons.campaign_outlined,
        () => const FrontierNewsPage(),
      ),
      _ => _Page(
        id,
        tr('Galnet News'),
        Icons.newspaper,
        () => const GalnetNewsPage(),
      ),
    };
  }

  final SectionMemory _sectionMemory = SectionMemory();

  void _select(final String page) {
    setState(() {
      _selected = navPageId(page);
      _sectionMemory.remember(_selected);
      _unavailableTold = false;
    });
  }

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.connection,
      SessionStorage(),
      PlayerJournal(),
      clientDisplay,
    ]),
    builder: (final context, _) {
      final page = _page(_selected);
      final location = SessionStorage().isGameRunning
          ? PlayerJournal().status.location
          : PlayerLocation.unknown;
      final connected = widget.connection.state == WebLinkState.connected;
      final display = clientDisplay.value;
      final running = SessionStorage().isGameRunning;
      // The page of the visitor needs the game, and the game does not run: say
      // so, as the app does, instead of showing another page.
      final gone = !running && _needsGame.contains(_selected);
      return AdaptiveShell(
        pageKey: page.id,
        title: EdnaAppBarTitle(page: page.id),
        actions: [
          IconButton(
            key: const ValueKey('info-button'),
            icon: const Icon(Icons.info_outline),
            tooltip: tr('Status & information'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => InfoScreen(
                  connectionLine: () =>
                      widget.connection.message ?? tr('Connected'),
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
                builder: (_) => SettingsPage(browser: widget.connection),
              ),
            ),
          ),
        ],
        bottomNavigationBar: display.showsPages
            ? subNavigationBar(
                currentPage: _selected,
                location: location,
                onPage: _select,
              )
            : null,
        // Pinned to a section or a page by its server, a browser has no
        // sections to choose from, see `ClientDisplay`.
        navigation: !display.showsSections
            ? null
            : EdnaSectionNavigation(
                currentPage: _selected,
                hasCarrier: SessionStorage().carrier.isKnown,
                location: location,
                header: connected
                    ? const EdnaDrawerHeader()
                    : EdnaDrawerHeader(
                        notice: tr('No connection to the server'),
                      ),
                onSection: (section) =>
                    _select(_sectionMemory.pageFor(section)),
              ),
        body: Column(
          children: [
            if (!connected)
              MaterialBanner(
                content: Text(
                  widget.connection.message ?? tr('Connecting to the server…'),
                ),
                actions: const [SizedBox.shrink()],
              ),
            Expanded(
              child: (!connected && !_withoutServer.contains(_selected)) || gone
                  ? _NotRunning(connected: connected)
                  : page.build(),
            ),
          ],
        ),
      );
    },
  );
}

class _NotRunning extends StatelessWidget {
  const _NotRunning({required this.connected});

  final bool connected;

  @override
  Widget build(final BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          connected ? Icons.power_settings_new : Icons.sync,
          size: 48,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          connected
              ? tr('Elite Dangerous is not running.')
              : tr('Waiting for the server…'),
        ),
      ],
    ),
  );
}
