@Tags(['preview'])
library;

import 'dart:io' show File, Platform;
import 'dart:typed_data' show ByteData;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _fontPath =
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';

Future<ByteData> _readFont(final String name) async =>
    (await File('$_fontPath/$name').readAsBytes()).buffer.asByteData();

void main() {
  // The singleton starts a timer, which must not happen in the fake async of
  // the test.
  setUpAll(() => PlayerJournal());

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('step by step', (final tester) async {
    print('T1 start');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EdnaAppSettings().initialize();
    print('T2 settings ready');

    // Platform channel work: outside of the fake async zone of the tester.
    await tester.runAsync(() async {
      final roboto = FontLoader('Roboto');
      roboto.addFont(_readFont('Roboto-Regular.ttf'));
      roboto.addFont(_readFont('Roboto-Medium.ttf'));
      roboto.addFont(_readFont('Roboto-Bold.ttf'));
      roboto.addFont(_readFont('Roboto-Light.ttf'));
      await roboto.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(_readFont('MaterialIcons-Regular.otf'));
      await icons.load();
    });
    print('T3 fonts loaded');

    await tester.binding.setSurfaceSize(const Size(360, 640));
    print('T4 surface set');

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        darkTheme: EdnaTheme.darkTheme,
        theme: EdnaTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const SettingsPage(),
      ),
    );
    print('T5 pumped');
    await tester.pump(const Duration(milliseconds: 100));
    print('T6 pumped again');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/step_by_step.png'),
    );
    print('T7 golden written');
  });
}
