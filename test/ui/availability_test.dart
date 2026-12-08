import 'package:edna/app.dart' show EdnaApp;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/network/pairing.dart'
    show ServerLinkState, serverLinkState;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => PlayerJournal());

  testWidgets('a client without connection hides what needs the server', (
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
    expect(find.text('GALNET NEWS'), findsNothing);
    expect(find.text('COMMS'), findsNothing);
    expect(find.text('No connection to the E.D.N.A. server.'), findsOneWidget);

    serverLinkState.value = ServerLinkState.connected;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('GALNET NEWS'), findsOneWidget);
    expect(find.text('COMMS'), findsOneWidget);
    serverLinkState.value = null;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  });
}
