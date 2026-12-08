@Tags(['preview'])
library;

import 'dart:io' show File, Platform;
import 'dart:typed_data' show ByteData;

import 'package:edna/app.dart' show EdnaApp;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/help/about_page.dart' show AboutPage;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/news/news_page.dart' show GalnetNewsPage;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/pilot_information_page.dart'
    show PilotInformationPage;
import 'package:edna/status/ship_controls_page.dart' show ShipControlsPage;
import 'package:edna/status/ship_status_page.dart' show ShipStatusPage;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders the screens of E.D.N.A. at phone and desktop sizes and writes them
/// to `test/ui/goldens/` (run with `flutter test --update-goldens`), so that
/// layout problems on small screens become visible.
///
/// This is a scratch harness, not part of the test suite: it touches the file
/// system and the real settings of the machine it runs on. The `preview` tag
/// is skipped by default (see `dart_test.yaml`), so run it with
/// `flutter test --run-skipped --update-goldens test/ui/portrait_preview_test.dart`.

final _fontPath =
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';

Future<ByteData> _readFont(final String name) async =>
    (await File('$_fontPath/$name').readAsBytes()).buffer.asByteData();

/// Real file I/O never completes in the fake async zone of a widget test, so
/// the fonts are loaded in [WidgetTester.runAsync].
Future<void> _loadRealFonts(final WidgetTester tester) =>
    tester.runAsync(_loadFonts);

Future<void> _loadFonts() async {
  final roboto = FontLoader('Roboto');
  for (final file in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Light.ttf',
  ]) {
    roboto.addFont(_readFont(file));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons');
  icons.addFont(_readFont('MaterialIcons-Regular.otf'));
  await icons.load();
}

Widget _screen(final Widget page) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  theme: EdnaTheme.darkTheme,
  darkTheme: EdnaTheme.darkTheme,
  themeMode: ThemeMode.dark,
  home: page,
);

Future<void> _preview(
  final WidgetTester tester,
  final Size size,
  final String name,
) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  // Not pumpAndSettle: the journal pollers keep scheduling frames.
  for (final delay in const [
    Duration.zero,
    Duration(milliseconds: 50),
    Duration(milliseconds: 400),
  ]) {
    await tester.pump(delay);
  }
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The singleton starts a timer, which must not happen in the fake async of
  // whichever test touches it first.
  setUpAll(() => PlayerJournal());

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app.mode': 'server',
      'app.theme': 'dark',
    });
    await EdnaAppSettings().initialize();
  });

  for (final size in const [Size(360, 640), Size(390, 844)]) {
    final tag = '${size.width.round()}x${size.height.round()}';

    testWidgets('preferences $tag', (final tester) async {
      await _loadRealFonts(tester);
      await tester.pumpWidget(_screen(const SettingsPage()));
      await _preview(tester, size, 'settings_$tag');
    });

    testWidgets('ship controls $tag', (final tester) async {
      await _loadRealFonts(tester);
      await tester.pumpWidget(_screen(const ShipControlsPage()));
      await _preview(tester, size, 'ship_controls_$tag');
    });

    testWidgets('ship status $tag', (final tester) async {
      await _loadRealFonts(tester);
      await tester.pumpWidget(_screen(const ShipStatusPage()));
      await _preview(tester, size, 'ship_status_$tag');
    });

    testWidgets('pilot information $tag', (final tester) async {
      await _loadRealFonts(tester);
      await tester.pumpWidget(_screen(const PilotInformationPage()));
      await _preview(tester, size, 'pilot_$tag');
    });

    testWidgets('galnet $tag', (final tester) async {
      await _loadRealFonts(tester);
      await tester.pumpWidget(_screen(const GalnetNewsPage()));
      await _preview(tester, size, 'galnet_$tag');
    });

    testWidgets('about $tag', (final tester) async {
      await _loadRealFonts(tester);
      await tester.pumpWidget(_screen(const AboutPage()));
      await _preview(tester, size, 'about_$tag');
    });
  }

  testWidgets('app shell 390x844', (final tester) async {
    await _loadRealFonts(tester);
    await tester.pumpWidget(EdnaApp());
    await _preview(tester, const Size(390, 844), 'app_shell_390x844');
  });
}
