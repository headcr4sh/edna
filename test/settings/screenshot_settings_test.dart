import 'package:edna/app_settings.dart';
import 'package:edna/camera/screenshot_format.dart';
import 'package:edna/l10n/app_localizations.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/secrets/secrets.dart';
import 'package:edna/settings/settings_page.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../secrets/memory_secret_store.dart';

void main() {
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
    Secrets.instance = Secrets(store: MemorySecretStore());
  });

  Future<void> open(final WidgetTester tester, final String mode) async {
    SharedPreferences.setMockInitialValues({'app.mode': mode});
    await EdnaAppSettings().initialize();
    await tester.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  final camera = find.byKey(const ValueKey('prefs-camera'));

  testWidgets('clients do not offer screenshot conversion', (tester) async {
    await open(tester, 'client');
    expect(camera, findsNothing);
  });

  testWidgets('JPEG and lossy WebP remember separate quality levels', (
    tester,
  ) async {
    await open(tester, 'server');
    await tester.tap(camera);
    await tester.pumpAndSettle();
    final settings = EdnaAppSettings();
    final lossless = find.byKey(const ValueKey('screenshots-webp-lossless'));
    final jpeg = find.byKey(const ValueKey('screenshots-jpeg-quality'));
    final webp = find.byKey(const ValueKey('screenshots-webp-quality'));

    Future<void> select(String label) async {
      await tester.tap(find.byKey(const ValueKey('screenshots-format')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).hitTestable());
      await tester.pumpAndSettle();
    }

    expect(find.byType(Slider), findsNothing);
    expect(lossless, findsNothing);
    await select('JPEG');
    expect(tester.widget<Slider>(jpeg).value, 95);
    await tester.tap(jpeg);
    await tester.pumpAndSettle();
    final jpegQuality = settings.screenshotJpegQuality;
    expect(jpegQuality, inInclusiveRange(49, 51));
    expect(find.text('$jpegQuality'), findsOneWidget);

    await select('WebP');
    expect(tester.widget<Checkbox>(lossless).value, isTrue);
    expect(find.byType(Slider), findsNothing);
    await tester.tap(lossless);
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(webp).value, 90);
    await tester.tapAt(tester.getCenter(webp) + const Offset(-40, 0));
    await tester.pumpAndSettle();
    final webpQuality = settings.screenshotWebpQuality;
    expect(webpQuality, lessThan(jpegQuality));
    await select('JPEG');
    expect(tester.widget<Slider>(jpeg).value, jpegQuality);
    await select('WebP');
    expect(tester.widget<Slider>(webp).value, webpQuality);
    await tester.tap(lossless);
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    expect(settings.screenshotWebpLossless, isTrue);
    expect(settings.screenshotJpegQuality, jpegQuality);
    expect(settings.screenshotWebpQuality, webpQuality);
  });

  testWidgets(
    'manual conversion works independently of the automatic setting',
    (tester) async {
      await open(tester, 'server');
      await tester.tap(camera);
      await tester.pumpAndSettle();
      final settings = EdnaAppSettings();
      expect(settings.convertScreenshots, isFalse);
      expect(settings.archiveOriginalScreenshots, isTrue);
      final archive = find.byKey(const ValueKey('screenshots-archive'));
      expect(tester.widget<Checkbox>(archive).value, isTrue);
      expect(find.textContaining('“originals”'), findsOneWidget);
      expect(find.textContaining('matching Screenshot event'), findsOneWidget);
      expect(
        find.textContaining('commander name and location'),
        findsOneWidget,
      );
      expect(settings.screenshotFormat, ScreenshotFormat.png);
      final manual = find.byKey(const ValueKey('screenshots-convert'));
      expect(tester.widget<FilledButton>(manual).onPressed, isNotNull);

      await tester.tap(find.byKey(const ValueKey('screenshots-format')));
      await tester.pumpAndSettle();
      expect(find.text('JPEG').hitTestable(), findsOneWidget);
      await tester.tap(find.text('WebP').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(archive);
      await tester.pump();
      expect(settings.convertScreenshots, isFalse);
      expect(settings.archiveOriginalScreenshots, isFalse);
      await tester.tap(find.byKey(const ValueKey('screenshots-auto')));
      await tester.pumpAndSettle();

      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      expect(settings.convertScreenshots, isTrue);
      expect(settings.archiveOriginalScreenshots, isFalse);
      expect(preferences.getBool('camera.archiveOriginalScreenshots'), isFalse);
      expect(settings.screenshotFormat, ScreenshotFormat.webp);
      expect(SessionStorage().screenshots.progress.value, isNull);
    },
  );
}
