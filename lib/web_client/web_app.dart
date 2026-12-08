import 'package:edna/l10n/tr.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/camera_suite_page.dart';
import 'package:edna/status/bounty_hunting_page.dart';
import 'package:edna/status/cargo_page.dart';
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
import 'package:edna/navigation.dart';
import 'package:edna/news/news_page.dart' show GalnetNewsPage;
import 'package:edna/status/chat_page.dart';
import 'package:edna/status/info_panel.dart' show InfoScreen;
import 'package:edna/web_client/web_connection.dart';
import 'package:flutter/material.dart';

/// The E.D.N.A. app as a web page: the client of the server which delivered
/// the page, and only of that one. Until the browser is paired it asks for the
/// code; afterwards it shows the same pages as an app in client mode.
class EdnaWebApp extends StatelessWidget {
  const EdnaWebApp({super.key, required this.connection});

  final WebClientConnection connection;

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
        darkTheme: EdnaTheme.darkTheme,
        theme: EdnaTheme.darkTheme,
        themeMode: ThemeMode.dark,
        builder: (context, child) =>
            EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
        home: ListenableBuilder(
          listenable: connection,
          builder: (final context, _) => switch (connection.state) {
            WebLinkState.needsPairing ||
            WebLinkState.unpaired => WebPairingPage(connection: connection),
            _ => WebShell(connection: connection),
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
  String _selected = 'ship_controls';

  /// The page the visitor was on when it stopped being viewable and which they
  /// have not left since: it is shown again when it is back, see [_check].
  bool _unavailableTold = false;
  bool _seenAvailable = false;

  bool _viewable(final String page) =>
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
  }

  /// Goes to the page some part of the app asked for, see [pageRequest].
  void _onPageRequest() {
    final page = pageRequest.value;
    if (page == null || !mounted) return;
    pageRequest.value = null;
    setState(() => _selected = page);
  }

  @override
  void dispose() {
    widget.connection.removeListener(_check);
    SessionStorage().removeListener(_check);
    pageRequest.removeListener(_onPageRequest);
    super.dispose();
  }

  /// The pages which make sense now: where the player is decides which of the
  /// ship, SRV and on foot pages exist, and the wing page only while in a wing.
  List<_Page> _pages() {
    final location = PlayerJournal().status.location;
    final running = SessionStorage().isGameRunning;
    // The same pages in the same order as the app lists them, see `EdnaApp`:
    // while the game does not run only the pages which do not need it remain.
    return [
      if (running) ...[
        if (location == PlayerLocation.onFoot)
          _Page(
            'on_foot',
            tr('On Foot'),
            Icons.directions_walk,
            () => const OnFootPage(),
          )
        else if (location == PlayerLocation.srv)
          _Page('srv', 'SRV', Icons.directions_car, () => const SrvPage())
        else ...[
          _Page(
            'ship_controls',
            tr('Ship Controls'),
            Icons.tune,
            () => const ShipControlsPage(),
          ),
          _Page(
            'ship_status',
            tr('Ship Status'),
            Icons.dashboard_outlined,
            () => const ShipStatusPage(),
          ),
        ],
        _Page(
          'system_map',
          tr('System Map'),
          Icons.public,
          () => const SystemMapPage(),
        ),
        _Page(
          'cargo',
          tr('Cargo'),
          Icons.inventory_2_outlined,
          () => const CargoPage(),
        ),
      ],
      _Page(
        'missions',
        tr('Missions'),
        Icons.assignment_outlined,
        () => const MissionsPage(),
      ),
      _Page('route', tr('Route'), Icons.route, () => const RoutePage()),
      _Page(
        'mining',
        tr('Mining'),
        Icons.diamond_outlined,
        () => const MiningPage(),
      ),
      _Page(
        'galaxy_map',
        tr('Galaxy Map'),
        Icons.blur_circular,
        () => const GalaxyMapPage(),
      ),
      _Page(
        'bounty_hunting',
        tr('Bounty Hunting'),
        Icons.gps_fixed,
        () => const BountyHuntingPage(),
      ),
      if (running)
        _Page(
          'camera_suite',
          tr('Camera Suite'),
          Icons.photo_camera,
          () => const CameraSuitePage(),
        ),
      if (running && SessionStorage().wing != null)
        _Page('wing', tr('Wing'), Icons.groups, () => const WingPage()),
      if (running)
        _Page(
          'pilot_information',
          tr('Pilot Information'),
          Icons.person_outline,
          () => const PilotInformationPage(),
        ),
      _Page('comms', tr('Comms'), Icons.forum_outlined, () => const ChatPage()),
      _Page(
        'crime',
        tr('Vouchers & Legal'),
        Icons.gavel,
        () => const CrimePage(),
      ),
      _Page(
        'fleet',
        tr('Fleet & Carrier'),
        Icons.directions_boat_outlined,
        () => const FleetPage(),
      ),
      _Page(
        'feed',
        tr('Feed'),
        Icons.notifications_none,
        () => const FeedPage(),
      ),
      _Page(
        'galnet_news',
        tr('Galnet News'),
        Icons.newspaper,
        () => const GalnetNewsPage(),
      ),
    ];
  }

  Future<void> _rename() async {
    final controller = TextEditingController(
      text: widget.connection.deviceName,
    );
    final name = await showDialog<String>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Name of this browser')),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(tr('Rename')),
          ),
        ],
      ),
    );
    if (name != null) await widget.connection.rename(name);
  }

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.connection,
      SessionStorage(),
      PlayerJournal(),
    ]),
    builder: (final context, _) {
      final pages = _pages();
      final page = pages.firstWhere(
        (final p) => p.id == _selected,
        orElse: () => pages.first,
      );
      final connected = widget.connection.state == WebLinkState.connected;
      final running = SessionStorage().isGameRunning;
      // The page of the visitor needs the game, and the game does not run: say
      // so, as the app does, instead of showing another page.
      final gone = !running && _needsGame.contains(_selected);
      return AdaptiveShell(
        appBar: AppBar(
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
          ],
        ),
        navigation: Builder(
          builder: (final context) => NavigationDrawer(
            tilePadding: EdgeInsets.zero,
            children: [
              const EdnaDrawerHeader(),
              // Without the server there is nothing to show: no entries.
              if (!connected)
                ListTile(
                  leading: const Icon(Icons.cloud_off),
                  title: Text(tr('No connection to the server')),
                ),
              if (connected)
                for (final p in pages)
                  ListTile(
                    key: ValueKey('nav-${p.id}'),
                    leading: Icon(p.icon),
                    title: Text(p.title.toUpperCase()),
                    subtitle: Text(switch (p.id) {
                      'system_map' =>
                        SessionStorage().systemMap?.name ??
                            navSubtitle('system_map'),
                      'wing' => tr('{count} wing mates', {
                        'count': SessionStorage().wing?.members.length ?? 0,
                      }),
                      _ => navSubtitle(p.id),
                    }),
                    selected: p.id == page.id,
                    onTap: () {
                      setState(() {
                        _selected = p.id;
                        _unavailableTold = false;
                      });
                      Scaffold.maybeOf(context)?.closeDrawer();
                    },
                  ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.edit),
                title: Text(tr('Rename this browser')),
                subtitle: Text(widget.connection.deviceName),
                onTap: () {
                  Scaffold.maybeOf(context)?.closeDrawer();
                  _rename();
                },
              ),
              ListTile(
                leading: const Icon(Icons.link_off),
                title: Text(tr('Forget this pairing')),
                onTap: () {
                  Scaffold.maybeOf(context)?.closeDrawer();
                  widget.connection.forget();
                },
              ),
            ],
          ),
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
              child: !connected || gone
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
