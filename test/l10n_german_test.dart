import 'package:edna/l10n/tr.dart';
import 'package:edna/status/info_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => TrLocale.language = null);

  testWidgets('pages show German when the language is German', (tester) async {
    TrLocale.language = 'de';
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: InfoPage())),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Frontier account'), findsNothing);
    expect(find.text('Frontier-Konto'), findsOneWidget);
    expect(find.text('FEHLER, WÜNSCHE UND ANLIEGEN'), findsOneWidget);
  });
}
