import 'dart:io';

import 'package:edna/network/trust.dart';
import 'package:edna/network/websocket_server.dart';
import 'package:edna/settings/pairing_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../mock_preferences.dart';

void main() {
  testWidgets('pairing mode dialog shows', (tester) async {
    final handle = tester.ensureSemantics();
    mockPreferences({});
    await tester.runAsync(() async {
      // The real letters: those of tests are wider than the dialog.
      for (final font in ['Aldrich', 'Sintony']) {
        final data = File('assets/fonts/$font-Regular.ttf').readAsBytesSync();
        await (FontLoader(
          font,
        )..addFont(Future.value(ByteData.sublistView(data)))).load();
      }
      await EdnaTrust().initialize();
      await WebsocketServer().start();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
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
    double width() =>
        tester.getSize(find.byType(SingleChildScrollView).last).width;
    final appWidth = width();
    expect(appWidth, 360);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      find.text('Pair a new device'),
      findsNothing,
      reason: 'Escape closes the dialog',
    );
    // A browser is sent to the web app, and needs the code as well.
    await tester.tap(find.byKey(const ValueKey('connect-browser')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(width(), appWidth);
    expect(WebsocketServer().pairing.value, isNotNull);
    final code = WebsocketServer().pairing.value!.code;
    expect(
      find.text('${code.substring(0, 3)} ${code.substring(3)}'),
      findsOneWidget,
    );
    for (final address in WebsocketServer().webAddresses) {
      expect(find.text(address), findsOneWidget);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(WebsocketServer().pairing.value, isNull);
    await tester.runAsync(() => WebsocketServer().stop());
    handle.dispose();
  });

  testWidgets('closing the dialog leaves the preferences open', (tester) async {
    mockPreferences({});
    await tester.runAsync(() async {
      await EdnaTrust().initialize();
      await WebsocketServer().start();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(
                  body: SingleChildScrollView(child: PairedClientsList()),
                ),
              ),
            ),
            child: const Text('Preferences'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Preferences'));
    await tester.pumpAndSettle();
    final cancel = find.text('Cancel');
    for (final button in ['Pair new device', 'Connect web browser']) {
      for (final close in [
        () => tester.tap(cancel),
        () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
        // Paired, or the time is up: the dialog closes by itself.
        () async => WebsocketServer().stopPairing(),
      ]) {
        await tester.tap(find.widgetWithText(FilledButton, button));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(cancel, findsOneWidget);
        await tester.ensureVisible(cancel);
        await close();
        await tester.pumpAndSettle();
        expect(cancel, findsNothing);
        expect(find.byType(PairedClientsList), findsOneWidget);
        expect(WebsocketServer().pairing.value, isNull);
      }
    }
    await tester.runAsync(() => WebsocketServer().stop());
  });
}
