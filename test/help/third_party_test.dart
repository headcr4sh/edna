import 'package:edna/status/info_panel.dart' show InfoScreen;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edna/app_settings.dart';
import 'package:edna/help/license_view.dart';
import 'package:edna/help/third_party.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io' show File;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the status screen opens on the status, the bar leads to '
      'third parties', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.pumpWidget(const MaterialApp(home: InfoScreen()));
    expect(find.text('Status & Information'), findsOneWidget);
    final nav = tester.widget<NavigationBar>(
      find.byKey(const ValueKey('info-nav')),
    );
    expect(nav.selectedIndex, 0);

    await tester.tap(find.text('Third Party').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('credit-Oxanium')), findsOneWidget);
    final edsm = find.byKey(
      const ValueKey('credit-EDSM - Elite Dangerous Star Map'),
    );
    await tester.scrollUntilVisible(
      edsm,
      200,
      scrollable: find
          .descendant(
            of: find.byType(ThirdPartyView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(edsm, findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('credit-Spansh')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ThirdPartyView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  });

  testWidgets('the licence tab sits between status and third parties', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.pumpWidget(const MaterialApp(home: InfoScreen()));
    final labels = tester
        .widget<NavigationBar>(find.byKey(const ValueKey('info-nav')))
        .destinations
        .map((d) => (d as NavigationDestination).label)
        .toList();
    expect(labels, ['Status', 'License', 'Third Party']);

    await tester.tap(find.text('License').last);
    await tester.pump();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('License')),
      findsOneWidget,
    );
    expect(find.byType(LicenseView), findsOneWidget);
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
        home: Scaffold(body: ThirdPartyView(licenses: licenses)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Libraries (2)'), findsOneWidget);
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
    final oxanium = [
      await for (final e in LicenseRegistry.licenses)
        if (e.packages.contains('Oxanium')) e,
    ];
    expect(oxanium, hasLength(1));
    expect(
      oxanium.first.paragraphs.map((p) => p.text).join(),
      contains('SIL Open Font License'),
    );
  });
}
