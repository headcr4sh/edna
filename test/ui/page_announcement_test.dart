import 'package:edna/navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('screen readers hear the name of the page and when it changes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Widget app(final String page) => MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: EdnaAppBarTitle(page: page)),
      ),
    );
    await tester.pumpWidget(app('cargo'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cargo')),
      isSemantics(label: 'Cargo', isHeader: true),
    );
    tester.takeAnnouncements();

    await tester.pumpWidget(app('route'));
    expect(tester.takeAnnouncements().map((final a) => a.message), ['Route']);

    // The same page again, or none of the navigation: nothing to tell.
    await tester.pumpWidget(app('route'));
    await tester.pumpWidget(app('game_not_running'));
    expect(tester.takeAnnouncements(), isEmpty);
    handle.dispose();
  });
}
