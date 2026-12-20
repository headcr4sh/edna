import 'package:edna/help/links.dart';
import 'package:edna/l10n/de/all.dart' show germanStrings;
import 'package:edna/status/info_panel.dart' show InfoScreen;
import 'package:edna/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import '../mock_preferences.dart';

void main() {
  test('every link is https, described briefly and translated', () {
    final urls = <String>{};
    for (final section in ednaLinks) {
      expect(section.links, isNotEmpty);
      for (final link in section.links) {
        final url = Uri.parse(link.url);
        expect(url.scheme, 'https', reason: link.url);
        expect(url.host, isNotEmpty, reason: link.url);
        expect(urls.add(link.url), isTrue, reason: 'twice: ${link.url}');
        expect(link.about.length, lessThan(160), reason: link.name);
        expect(germanStrings, contains(link.about), reason: link.about);
      }
    }
  });

  testWidgets('the info screen shows the mission and leads to the links', (
    tester,
  ) async {
    mockPreferences(<String, Object>{});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.pumpWidget(const MaterialApp(home: InfoScreen()));
    expect(find.byKey(const ValueKey('edna-mission')), findsOneWidget);
    expect(find.textContaining('EDMarketConnector'), findsOneWidget);

    // Below the card of E.D.N.A. and its logo.
    await tester.ensureVisible(
      find.byKey(const ValueKey('edna-mission-links')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('edna-mission-links')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('LINKS')),
      findsOneWidget,
    );
    final list = find
        .descendant(
          of: find.byKey(const ValueKey('links-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final key in [
      'links-services',
      'links-communities',
      'links-companions',
      'link-https://github.com/EDCD/EDDI',
      'link-https://github.com/iaincollins/icarus',
      'links-tools',
    ]) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        200,
        scrollable: list,
      );
    }
  });
}
