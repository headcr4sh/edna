import 'package:edna/web_client/web_app.dart';
import 'package:edna/web_client/web_connection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the pairing page shows what the server answered', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final connection = WebClientConnection(
      origin: Uri.parse('https://127.0.0.1:7500'),
      client: MockClient(
        (_) async => http.Response('{"error":"not_pairing"}', 409),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: WebPairingPage(connection: connection)),
    );
    await tester.enterText(find.byKey(const ValueKey('pair-code')), '123456');
    await tester.tap(find.byKey(const ValueKey('pair-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pair-error')), findsOneWidget);
    expect(find.textContaining('pairing mode'), findsWidgets);
  });
}
