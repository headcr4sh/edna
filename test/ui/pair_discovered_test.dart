import 'package:edna/network/trust.dart';
import 'package:edna/settings/pairing_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a discovered server only asks for the code', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() => EdnaTrust().initialize());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPairManuallyDialog(
              context,
              host: 'fd17::1',
              port: 7500,
              serverName: 'Gaming PC',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Pair with Gaming PC'), findsOneWidget);
    expect(find.textContaining('[fd17::1]:7500'), findsOneWidget);
    expect(find.text('Server address'), findsNothing, reason: 'known already');
    expect(find.byType(TextField), findsOneWidget);

    // Only six digits are taken.
    await tester.enterText(find.byType(TextField), '12ab345678');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '123456',
    );

    // Without a server address typed, the manual variant asks for one.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('pairing manually asks for address and code', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPairManuallyDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Server address'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });
}
