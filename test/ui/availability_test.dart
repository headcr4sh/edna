import 'package:edna/app.dart' show EdnaApp;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/navigation.dart' show EdnaDrawerHeader, pageRequest;
import 'package:edna/widgets/notice_ticker.dart' show NoticeTicker;
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverLinkState;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/pilot_activity.dart';
import 'package:edna/preferences.dart' show forgetPreferences;
import 'package:edna/status/cargo_page.dart' show CargoPage;
import 'package:edna/status/gallery_page.dart' show GalleryPage;
import 'package:edna/status/locker_page.dart' show LockerPage;
import 'package:edna/status/materials_page.dart' show MaterialsPage;
import 'package:edna/status/missions_page.dart' show MissionsPage;
import 'package:edna/status/pilot_information_page.dart'
    show PilotInformationPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/status/ship_controls_page.dart' show ShipControlsPage;
import 'package:edna/status/ship_status_page.dart' show ShipStatusPage;
import 'package:edna/status/wing_page.dart' show WingPage;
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

  testWidgets('browser page requests are remembered locally', (tester) async {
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
    expect(settings.pilotActivity, PilotActivity.cruising);
    await tester.tap(
      find.text('Switch to Exploration activity and open system map'),
    );
    await tester.pump();
    expect(settings.pilotActivity, PilotActivity.exploration);
    expect(settings.lastPage, 'system_map');
    expect(find.byKey(const ValueKey('nav-system_map')), findsOneWidget);
    pageRequest.value = 'galaxy_map';
    await tester.pump();
    expect(settings.lastPage, 'galaxy_map');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('every page is shown while the game is not running', (
    tester,
  ) async {
    mockPreferences({'app.mode': 'client', 'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(EdnaApp());
    serverLinkState.value = ServerLinkState.connected;
    SessionStorage().clear();
    expect(SessionStorage().isGameRunning, isFalse);
    for (final (page, shown) in [
      ('pilot_information', find.byType(PilotInformationPage)),
      ('missions', find.byType(MissionsPage)),
      ('ship_status', find.byType(ShipStatusPage)),
      ('cargo', find.byType(CargoPage)),
      ('materials', find.byType(MaterialsPage)),
      ('locker', find.byType(LockerPage)),
      ('wing', find.byType(WingPage)),
      // Remembered from when there was such a page.
      ('camera_suite', find.byType(GalleryPage)),
      // Without states: there is no ship to tell of.
      ('ship_controls', find.byType(ShipControlsPage)),
      (
        'ship_controls',
        find.text('No active game session. Controls disabled.'),
      ),
    ]) {
      pageRequest.value = page;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(shown, findsOneWidget, reason: page);
    }
    expect(find.text('SHIP SYSTEMS ONLINE'), findsNothing);
    expect(find.text('OFFLINE'), findsNothing);
    serverLinkState.value = null;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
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
    // The version is shown first, see `NoticeTicker.holdTime`.
    await tester.pump(NoticeTicker.holdTime);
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
}
