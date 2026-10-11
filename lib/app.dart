import 'dart:io';

import 'package:edna/help/about_page.dart';
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/settings/settings_page.dart';
import 'package:edna/status/ship_status_page.dart';
import 'package:edna/status/pilot_information_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/material.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/news/news_page.dart';
import 'package:edna/network/websocket_server.dart';

import 'package:edna/app_mode.dart';
import 'package:edna/theme/edna_theme.dart';
import 'app_settings.dart';
import 'ed_server_status/ed_server_status.dart'
    show ServerStatus, ServerStatusLabel;

import 'package:edna/status/ship_controls_page.dart';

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
        'pilot_information': () => const PilotInformationPage(),
        'galnet_news': () => const GalnetNewsPage(),
        'preferences': () => SettingsPage(onReset: _resetEventSource),
        'help_about': () => const AboutPage(),
        'raw_log': () => PlayerJournalEventRecordLogWidget(
            key: _rawLogKey, eventSource: _eventRecordSource),
      };

  String _currentPage = 'ship_controls';

  set currentPage(final String page) {
    setState(() => _currentPage = page);
  }

  Locale _locale = Locale(Platform.localeName);
  ThemeMode _themeMode = ThemeMode.system;

  final _overlayController = OverlayPortalController();

  final _serverStatus = ServerStatus()..refresh();
  final SessionStorage _sessionStorage = SessionStorage();

  late PlayerJournalEventRecordSource _eventRecordSource;

  /// Configures the source of player journal events and the emitter of game
  /// actions, both of which depend on the mode of this instance.
  void _resetEventSource() {
    setState(() {
      _sessionStorage.clear();
      final settings = EdnaAppSettings();
      final mode = settings.mode;
      final localPath = PlayerJournal.localJournalPath();
      final actions = EdnaActions();

      if (mode == EdnaAppMode.dummy) {
        _eventRecordSource = PlayerJournalEventRecordSource.dummy();
        WebsocketServer().stop();
        actions.configure(EdnaAppMode.dummy);
      } else if (mode == EdnaAppMode.client ||
          (mode == EdnaAppMode.server && localPath == null)) {
        if (settings.serverHost != null && settings.serverPort != null) {
          final source = PlayerJournalEventRecordSource.websocket(
              settings.serverHost!, settings.serverPort!);
          _eventRecordSource = source;
          // Actions are not triggered here but sent to the server, which has the
          // key bindings of the player and presses the keys on the machine the
          // game runs on.
          actions.configure(EdnaAppMode.client,
              transport: source.actionTransport);
          if (localPath == null && mode == EdnaAppMode.server) {
            debugPrint(
                'No local journal found while in server mode. Switching to client mode.');
          }
        } else {
          _eventRecordSource = PlayerJournalEventRecordSource.dummy();
          actions.configure(EdnaAppMode.client);
        }
        WebsocketServer().stop();
      } else {
        _eventRecordSource =
            PlayerJournalEventRecordSource.local(path: localPath);
        // This instance runs where the game runs: it triggers actions itself and
        // does so for the clients connected to it, too.
        actions.configure(EdnaAppMode.server);
        WebsocketServer()
            .start(_eventRecordSource, onActionRequest: actions.trigger);
      }
      _sessionStorage.listenTo(_eventRecordSource);
      _rawLogKey = UniqueKey();
    });
  }

  set eventRecordSource(
      final PlayerJournalEventRecordSource eventRecordSource) {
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

  @override
  void initState() {
    super.initState();
    // Use addPostFrameCallback to initialize after build has run and settings loaded correctly
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
         _resetEventSource();
      }
    });
  }

  @override
  Widget build(final BuildContext context) => FutureBuilder<EdnaAppSettings>(
        future: EdnaAppSettings().initialize(),
        builder: (final BuildContext context,
            final AsyncSnapshot<EdnaAppSettings> snapshot) {
          Widget child;
          if (snapshot.hasData) {
            final settings = snapshot.requireData;
            _locale = settings.locale;
            _themeMode = settings.themeMode;
            settings.addListener(() {
              setState(() {
                _locale = settings.locale;
                _themeMode = settings.themeMode;
              });
            });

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
                      actions: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: OverlayPortal(
                            child: IconButton(
                              icon: const Icon(Icons.account_circle_outlined),
                              tooltip:
                                  'Not logged in', // TODO: Implement login state
                              onPressed: () {
                                _overlayController.show();
                                //Navigator.push(context, MaterialPageRoute(builder: (context) => AboutPage()));
                              },
                            ),
                            overlayChildBuilder: (context) => Stack(
                              alignment: Alignment.topRight,
                              children: [
                                ModalBarrier(
                                  onDismiss: () {
                                    _overlayController.hide();
                                  },
                                ),
                                Dialog(
                                    child: Container(
                                  alignment: Alignment.topCenter,
                                  padding: EdgeInsets.fromLTRB(8, 4, 8, 8),
                                  decoration: BoxDecoration(
                                    color:
                                        Theme.of(context).secondaryHeaderColor,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  clipBehavior: Clip.hardEdge,
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          IconButton(
                                            onPressed: _overlayController.hide,
                                            icon: Icon(Icons.close),
                                            iconSize: 16.0,
                                          )
                                        ],
                                      ),
                                      Expanded(
                                        child: Container(
                                          alignment: Alignment.topCenter,
                                          padding: EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: Colors
                                                .white, // TODO adjust to theme
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                          clipBehavior: Clip.hardEdge,
                                          child: Text('haha'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ))
                              ],
                            ),
                            controller: _overlayController,
                          ),
                        )
                      ],
                    ),
                    body: _pages.containsKey(_currentPage)
                        ? _pages[_currentPage]!()
                        : const Center(child: Text("Page Not Found")),
                    drawer: Builder(
                      builder: (scaffoldContext) => NavigationDrawer(
                        // Important: Remove any padding from the ListView.
                        tilePadding: EdgeInsets.zero,
                        children: [
                          DrawerHeader(
                            decoration: BoxDecoration(
                              color: Colors.orange,
                            ),
                            child: Container(
                              width: 32.0,
                              height: 32.0,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black87,
                                    blurRadius: 2.0,
                                  ),
                                ],
                                border: Border.all(
                                  color: Colors.deepOrange,
                                  width: 2.0,
                                ),
                                image: DecorationImage(
                                  image: AssetImage(
                                      "assets/icons/ed_logo_clean.png"),
                                  fit: BoxFit.scaleDown,
                                ),
                              ),
                            ),
                          ),
                          ServerStatusLabel(status: _serverStatus),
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
                                      builder: (context) => SettingsPage(
                                          onReset: _resetEventSource)));
                            },
                          ),
                        ],
                      ),
                    )));
          } else if (snapshot.hasError) {
            child = Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const Icon(
                  Icons.error_outline,
                  color: Colors.red,
                  size: 64,
                ),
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
            home: child,
          );
        },
      );
}
