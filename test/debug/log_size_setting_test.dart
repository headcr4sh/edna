import 'package:edna/app_settings.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/l10n/app_localizations.dart';
import 'package:edna/settings/settings_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Its timer runs on the real clock, not on the one of a widget test.
  setUpAll(PlayerJournal.new);

  test('the log is 100 MB unless chosen otherwise, never less or more than '
      '100 MB to 1 GB', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = await EdnaAppSettings().initialize();
    expect(settings.logMaxMegabytes, 100);
    expect(settings.logMaxBytes, 100 * 1000 * 1000);

    settings.logMaxMegabytes = 500;
    await Future<void>.delayed(Duration.zero);
    expect(settings.logMaxMegabytes, 500);

    settings.logMaxMegabytes = 5000;
    await Future<void>.delayed(Duration.zero);
    expect(settings.logMaxMegabytes, 1000);

    settings.logMaxMegabytes = 10;
    await Future<void>.delayed(Duration.zero);
    expect(settings.logMaxMegabytes, 100);

    // Edited by hand: still within the bounds.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'debug.logMaxMegabytes': 99999,
    });
    await EdnaAppSettings().initialize();
    expect(EdnaAppSettings().logMaxMegabytes, 1000);
  });

  test('the choices offered stay within the bounds', () {
    expect(logSizeChoices.first, EdnaAppSettings.logMinMegabytes);
    expect(logSizeChoices.last, EdnaAppSettings.logMaxMegabytesLimit);
    expect(logSizeChoices, contains(EdnaAppSettings.logDefaultMegabytes));
  });

  testWidgets('the size is chosen in the general preferences', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.binding.setSurfaceSize(const Size(1200, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Log size'), findsOneWidget);
    expect(find.text('100 MB'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('log-size')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 GB').last);
    await tester.pumpAndSettle();
    expect(EdnaAppSettings().logMaxMegabytes, 1000);
    expect(find.text('1 GB'), findsOneWidget);
  });
}
