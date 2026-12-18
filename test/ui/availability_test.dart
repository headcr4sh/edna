import 'package:edna/app.dart' show EdnaApp;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/nav_structure.dart' show NavSection;
import 'package:edna/navigation.dart' show EdnaDrawerHeader, pageRequest;
import 'package:edna/network/client_display.dart';
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverLinkState;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/preferences.dart' show forgetPreferences;
import 'package:edna/web_client/web_app.dart' show WebShell;
import 'package:edna/web_client/web_connection.dart' show WebClientConnection;
import 'package:edna/widgets/hud_navigation.dart' show HudTabBar;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import '../mock_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => PlayerJournal());

  testWidgets('a restart restores the selected activity even while offline', (
    tester,
  ) async {
    mockPreferences({'app.mode': 'client', 'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = EdnaAppSettings();
    await tester.pumpWidget(EdnaApp());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('nav-section-activities')));
    await tester.pump();
    expect(settings.lastPage, 'survey');
    await tester.tap(find.byKey(const ValueKey('nav-mining')));
    await tester.pump();
    expect(settings.lastPage, 'mining');
    await tester.tap(find.byKey(const ValueKey('maximize-content-button')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    forgetPreferences();
    await settings.initialize();
    await tester.pumpWidget(EdnaApp());
    expect(find.byKey(const ValueKey('sub-navigation')), findsNothing);
    await tester.tap(find.byIcon(Icons.close_fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('nav-mining')), findsOneWidget);
    expect(tester.widget<HudTabBar>(find.byType(HudTabBar)).selected, 1);
    await tester.pumpWidget(const SizedBox());

    // An explicit --page wins over the page saved on the previous run.
    pageRequest.value = 'route';
    await tester.pumpWidget(EdnaApp());
    expect(find.byKey(const ValueKey('nav-route')), findsOneWidget);
    expect(settings.lastPage, 'route');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('browser page requests are remembered locally and respect pins', (
    tester,
  ) async {
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    settings.lastPage = 'survey';
    final connection = WebClientConnection(
      origin: Uri.parse('https://localhost'),
    );
    addTearDown(connection.dispose);
    final browser = MaterialApp(home: WebShell(connection: connection));
    await tester.pumpWidget(browser);
    expect(find.byKey(const ValueKey('nav-survey')), findsOneWidget);
    pageRequest.value = 'galaxy_map';
    await tester.pump();
    expect(settings.lastPage, 'galaxy_map');
    await tester.pumpWidget(const SizedBox());
    clientDisplay.value = const ClientDisplay(page: 'missions');
    await tester.pumpWidget(browser);
    expect(find.byKey(const ValueKey('maximize-content-button')), findsNothing);
    expect(find.byKey(const ValueKey('nav-galaxy_map')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    clientDisplay.value = ClientDisplay.standard;
  });

  testWidgets('a client without connection keeps the navigation and says why', (
    tester,
  ) async {
    mockPreferences({'app.mode': 'client', 'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    // Tall enough for the whole drawer: its list builds what is in view.
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    serverLinkState.value = ServerLinkState.failed;
    await tester.pumpWidget(EdnaApp());
    // The version is shown first, see `EdnaDrawerHeader.greetingTime`.
    await tester.pump(EdnaDrawerHeader.greetingTime);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('No connection to the server'), findsOneWidget);
    // Told in the header, by the logo: not as yet another entry of the list.
    expect(
      find.descendant(
        of: find.byType(EdnaDrawerHeader),
        matching: find.text('No connection to the server'),
      ),
      findsOneWidget,
    );
    // Nothing is hidden: every section is listed, the page tells.
    for (final section in [
      'CMDR',
      'SHIP',
      'NAV',
      'COMMS',
      'CAMERA SUITE',
      'NEWS',
    ]) {
      expect(find.text(section), findsOneWidget, reason: section);
    }
    expect(find.byKey(const ValueKey('sub-navigation')), findsOneWidget);
    expect(find.text('No connection to the E.D.N.A. server.'), findsOneWidget);

    serverLinkState.value = ServerLinkState.connected;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('COMMS'), findsOneWidget);
    expect(find.text('NEWS'), findsOneWidget);
    serverLinkState.value = null;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  });

  testWidgets('a client pinned by its server shows only what it was given', (
    tester,
  ) async {
    mockPreferences({'app.mode': 'client', 'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    serverLinkState.value = ServerLinkState.failed;
    await tester.pumpWidget(EdnaApp());
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('NAV'), findsOneWidget);

    // A section: its pages, no other section.
    clientDisplay.value = const ClientDisplay(section: NavSection.cmdr);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('NAV'), findsNothing);
    expect(find.byKey(const ValueKey('nav-missions')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-route')), findsNothing);

    // A page: no navigation at all, but preferences and information.
    clientDisplay.value = const ClientDisplay(page: 'missions');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('sub-navigation')), findsNothing);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byKey(const ValueKey('info-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('preferences-button')), findsOneWidget);

    // And back to the whole app.
    clientDisplay.value = ClientDisplay.standard;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('NAV'), findsOneWidget);
    serverLinkState.value = null;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  });
}
