import 'package:edna/navigation.dart' show EdnaDrawerHeader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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

  testWidgets('a notice shows in the header, nothing moves or resizes', (
    tester,
  ) async {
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
  });
}
