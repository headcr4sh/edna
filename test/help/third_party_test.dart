import 'package:edna/status/info_panel.dart' show InfoScreen;
import 'package:edna/app_settings.dart';
import 'package:edna/help/license_view.dart';
import 'package:edna/help/third_party.dart';
import 'package:edna/widgets/hud_navigation.dart' show HudTabBar;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io' show File;
import '../mock_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the status screen opens on the status; the bar leads to the '
      'licences, E.D.N.A.\'s own first', (tester) async {
    mockPreferences(<String, Object>{});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.pumpWidget(const MaterialApp(home: InfoScreen()));
    expect(find.text('STATUS & INFORMATION'), findsOneWidget);
    final bar = tester.widget<HudTabBar>(
      find.byKey(const ValueKey('info-nav')),
    );
    expect(bar.selected, 0);
    expect(bar.tabs.map((t) => t.label), [
      'Status',
      'Licenses',
      'Links',
      'Books',
      'Debug',
    ]);

    await tester.tap(find.byKey(const ValueKey('info-tab-licenses')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('LICENSES')),
      findsOneWidget,
    );
    final scrollable = find
        .descendant(
          of: find.byType(LicensesView),
          matching: find.byType(Scrollable),
        )
        .first;
    // E.D.N.A.'s authors come first, then its licence, named.
    final authors = tester.getTopLeft(
      find.byKey(const ValueKey('licenses-authors')),
    );
    final own = tester.getTopLeft(find.byKey(const ValueKey('licenses-edna')));
    expect(find.text('MIT LICENSE'), findsOneWidget);
    expect(find.text('Benjamin P. Jung'), findsOneWidget);
    // Side by side where there is room.
    expect(
      tester.getTopLeft(find.text('Klaus Reimer')).dy,
      tester.getTopLeft(find.text('Benjamin P. Jung')).dy,
    );
    expect(
      tester.getTopLeft(find.text('Klaus Reimer')).dx,
      greaterThan(tester.getTopLeft(find.text('Benjamin P. Jung')).dx),
    );
    expect(find.text('CMDR Kayahr'), findsOneWidget);
    for (final a in ednaAuthors) {
      final path = 'assets/authors/${a.github}.webp';
      expect(File(path).existsSync(), isTrue, reason: path);
    }
    for (final key in [
      'credit-Aldrich (headings, tabs and buttons)',
      'credit-Sintony (text)',
      'credit-Share Tech Mono (numeric readouts)',
      'credit-libx52 (how the display, lights and ministick of the X52 work)',
      'credit-Elite Dangerous Astrometrics – Planets and Moons',
      'credit-EDMC-Canonn – Orbital encounters',
      'credit-EDSM - Elite Dangerous Star Map',
      'credit-Spansh',
      // Inara asks for support: the players can give it there.
      'credit-support-Inara',
      // The licence of the wiki is linked, its text is not bundled.
      'credit-licence-Elite Dangerous Wiki (codex: links)',
      'third-party-filter',
    ]) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        300,
        scrollable: scrollable,
      );
      // Lay out the new viewport before looking for the next credit.
      await tester.pump();
    }
    expect(authors.dy, lessThan(200));
    expect(own.dy, greaterThan(authors.dy));
  });

  testWidgets('the bar spans the whole width', (tester) async {
    mockPreferences(<String, Object>{});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.pumpWidget(const MaterialApp(home: InfoScreen()));
    final bar = tester.getRect(find.byKey(const ValueKey('info-nav')));
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(bar.width, width);
    final tab = tester.getRect(find.byKey(const ValueKey('info-tab-debug')));
    expect(tab.width, closeTo(width / 5, 1));
  });

  testWidgets('the licence view shows the licence text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LicenseView(text: Future.value('Copyright\n\nPermission\n')),
        ),
      ),
    );
    await tester.pump();
    final shown = tester.widget<SelectableText>(
      find.byKey(const ValueKey('edna-license-text')),
    );
    expect(shown.data, 'Copyright\n\nPermission');
  });

  test('the LICENSE file is bundled as it is', () async {
    // A widget test above began the load under its fake clock, where it never
    // ends; the bundle would hand out that load again.
    rootBundle.evict(ednaLicenseAsset);
    expect(
      await rootBundle.loadString(ednaLicenseAsset),
      File('LICENSE').readAsStringSync(),
    );
  });

  testWidgets('libraries are listed, filtered and their licences shown', (
    tester,
  ) async {
    final licenses = Future.value(<String, List<LicenseEntry>>{
      'http': [
        const LicenseEntryWithLineBreaks(['http'], 'BSD http licence text'),
      ],
      'path': [
        const LicenseEntryWithLineBreaks(['path'], 'BSD path licence text'),
      ],
    });
    await tester.binding.setSurfaceSize(const Size(360, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LicensesView(
            licenses: licenses,
            ednaLicense: Future.value('Copyright X'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('library-path')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LIBRARIES (2)'), findsOneWidget);
    expect(find.byKey(const ValueKey('library-http')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-path')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('third-party-filter')),
      'htt',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('library-http')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-path')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('library-http')));
    await tester.pumpAndSettle();
    expect(find.text('BSD http licence text'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the bundled licences come with the libraries', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerBundledLicenses();
    // The registry itself: collectLicenses() keeps what an earlier test of
    // this file collected.
    final licenses = await LicenseRegistry.licenses.toList();
    for (final font in [
      'Aldrich (headings, tabs and buttons)',
      'Sintony (text)',
      'Share Tech Mono (numeric readouts)',
    ]) {
      final entries = [
        for (final e in licenses)
          if (e.packages.contains(font)) e,
      ];
      expect(entries, hasLength(1), reason: font);
      expect(
        entries.first.paragraphs.map((p) => p.text).join(),
        contains('SIL Open Font License'),
      );
    }
  });
}
