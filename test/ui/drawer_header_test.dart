import 'package:edna/navigation.dart' show EdnaDrawerHeader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(EdnaDrawerHeader.debugResetGreeting);

  Future<Map<String, Rect>> layout(
    final WidgetTester tester,
    final EdnaDrawerHeader header,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 300, child: header),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    return {
      'header': tester.getRect(find.byType(EdnaDrawerHeader)),
      'name': tester.getRect(find.text('E.D.N.A.')),
    };
  }

  testWidgets('the version shows first, for five seconds', (tester) async {
    await layout(tester, const EdnaDrawerHeader(notice: 'No connection'));
    expect(find.textContaining('0.'), findsOneWidget);
    expect(find.text('No connection'), findsNothing);

    await tester.pump(EdnaDrawerHeader.greetingTime);
    expect(find.textContaining('0.'), findsNothing);
    expect(find.text('No connection'), findsOneWidget);

    // Not again for a header built anew.
    await tester.pumpWidget(const SizedBox());
    await layout(tester, const EdnaDrawerHeader());
    expect(find.byKey(const ValueKey('nav-notice')), findsNothing);
  });

  testWidgets('a notice shows in the header, nothing moves or resizes', (
    tester,
  ) async {
    final greeting = await layout(tester, const EdnaDrawerHeader());
    await tester.pump(EdnaDrawerHeader.greetingTime);
    final plain = await layout(tester, const EdnaDrawerHeader());
    expect(find.byKey(const ValueKey('nav-notice')), findsNothing);

    final told = await layout(
      tester,
      const EdnaDrawerHeader(
        notice: 'No connection to the server',
        noticeDetail:
            'A very long description of the server link that cannot '
            'possibly fit into the narrow header of the navigation',
      ),
    );
    expect(find.byKey(const ValueKey('nav-notice')), findsOneWidget);
    expect(find.text('No connection to the server'), findsOneWidget);
    expect(told, plain);
    expect(greeting, plain);
  });
}
