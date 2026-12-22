import 'package:edna/navigation.dart' show EdnaDrawerHeader;
import 'package:edna/widgets/edna_logo.dart' show EdnaLogo;
import 'package:edna/widgets/notice_ticker.dart' show NoticeTicker;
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

    await tester.pump(NoticeTicker.holdTime);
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
    await tester.pump(NoticeTicker.holdTime);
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

  testWidgets('the name is next to the logo, on one middle line', (
    tester,
  ) async {
    final rects = await layout(tester, const EdnaDrawerHeader());
    final header = rects['header']!, name = rects['name']!;
    final logo = tester.getRect(find.byType(EdnaLogo));
    expect(logo.left, header.left + 16);
    expect(name.left, closeTo(logo.right + 10, 0.5));
    expect(name.right, lessThanOrEqualTo(header.right - 16));
    // Lower with the wide font of the tests, which makes it fit the width.
    expect(name.height, lessThanOrEqualTo(logo.height + 0.5));
    // The middle of the capitals, by the metrics of Aldrich.
    final capitals = name.top + name.height * (1475 - 1434 / 2) / (1475 + 430);
    expect(capitals, closeTo(logo.center.dy, 0.5));
  });

  testWidgets('a notice of two lines fits under the name', (tester) async {
    await layout(tester, const EdnaDrawerHeader());
    await tester.pump(NoticeTicker.holdTime);
    await layout(
      tester,
      EdnaDrawerHeader(notice: 'Not answering: ${'EDSM, Inara, ' * 9}'),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('nav-notice'))).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(EdnaDrawerHeader)).bottom),
    );
  });
}
