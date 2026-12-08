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
}
