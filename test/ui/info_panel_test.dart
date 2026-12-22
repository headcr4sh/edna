import 'package:edna/status/info_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the info page is read-only', (tester) async {
    // Tall enough for every card below the mission of E.D.N.A.
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfoPage(connection: () => (text: 'Connecting…', up: false)),
        ),
      ),
    );
    // Everything it is connected to is in one section.
    final connections = find.byKey(const ValueKey('info-connections'));
    for (final title in [
      'E.D.N.A. server',
      'Elite Dangerous servers',
      'Frontier account',
      'Game',
    ]) {
      expect(
        find.descendant(of: connections, matching: find.text(title)),
        findsOneWidget,
        reason: title,
      );
    }
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.byKey(const ValueKey('edna-mission')), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Log in with Frontier'), findsNothing);
  });
}
