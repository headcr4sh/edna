import 'package:edna/network/client_display.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/network/websocket_server.dart';
import 'package:edna/settings/pairing_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('pairing mode dialog shows', (tester) async {
    final handle = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await EdnaTrust().initialize();
      await WebsocketServer().start();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: const SingleChildScrollView(child: PairedClientsList()),
          ),
        ),
      ),
    );
    expect(find.text('Pair new device'), findsOneWidget);
    await tester.tap(find.text('Pair new device'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pair a new device'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      find.text('Pair a new device'),
      findsNothing,
      reason: 'Escape closes the dialog',
    );
    await tester.runAsync(() => WebsocketServer().stop());
    handle.dispose();
  });

  testWidgets('the server chooses what a paired client shows', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await EdnaTrust().initialize();
      await EdnaTrust().rememberClient(
        const PairedPeer(id: 'tablet', name: 'Tablet', fingerprint: 'f'),
      );
    });
    addTearDown(() => EdnaTrust().forgetClient('tablet'));
    await tester.pumpWidget(
      const MaterialApp(home: ClientDisplayDialog(clientId: 'tablet')),
    );
    ClientDisplay display() =>
        EdnaTrust().clients.singleWhere((c) => c.id == 'tablet').display;

    await tester.tap(find.byKey(const ValueKey('client-pin')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CMDR › Missions').last);
    await tester.pumpAndSettle();
    expect(display(), const ClientDisplay(page: 'missions'));

    await tester.tap(find.text('Landscape'));
    await tester.pumpAndSettle();
    expect(
      display(),
      const ClientDisplay(
        page: 'missions',
        orientation: ClientOrientation.landscape,
      ),
    );
    expect(find.text('CMDR › Missions'), findsOneWidget);
  });
}
