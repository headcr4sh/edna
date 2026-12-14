import 'package:edna/app.dart' show EdnaApp;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/nav_structure.dart' show NavSection;
import 'package:edna/navigation.dart' show EdnaDrawerHeader;
import 'package:edna/network/client_display.dart';
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverLinkState;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => PlayerJournal());

  testWidgets('a client without connection keeps the navigation and says why', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'app.mode': 'client',
      'app.locale': 'en',
    });
    await EdnaAppSettings().initialize();
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    // Tall enough for the whole drawer: its list builds what is in view.
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    serverLinkState.value = ServerLinkState.failed;
    await tester.pumpWidget(EdnaApp());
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
    SharedPreferences.setMockInitialValues({
      'app.mode': 'client',
      'app.locale': 'en',
    });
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
