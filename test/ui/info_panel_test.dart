import 'package:edna/status/info_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  _webApp();
  testWidgets('the info page is read-only', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: InfoPage())),
    );
    expect(find.text('Elite Dangerous servers'), findsOneWidget);
    expect(find.text('Frontier account'), findsOneWidget);
    expect(find.text('Game'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Log in with Frontier'), findsNothing);
  });
}

void _webApp() {
  testWidgets('the web app address comes with a QR code', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfoPage(webAddresses: () => ['https://192.168.1.2:7500/']),
        ),
      ),
    );
    expect(find.text('https://192.168.1.2:7500/'), findsOneWidget);
    expect(find.byKey(const ValueKey('web-app-qr')), findsOneWidget);
  });
}
