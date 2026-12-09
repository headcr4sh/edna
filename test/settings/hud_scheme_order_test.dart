import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart';
import 'package:edna/l10n/app_localizations.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edna/settings/settings_page.dart'
    show SettingsPage, hudSchemeName, hudSchemesInOrder;
import 'package:edna/theme/hud_colors.dart' show HudScheme;
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Its timer runs on the real clock, not on the one of a widget test.
  setUpAll(PlayerJournal.new);
  tearDown(() => TrLocale.language = 'en');

  testWidgets('every name fits the chooser, in both languages', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = (await tester.runAsync(
      () => EdnaAppSettings().initialize(),
    ))!;
    settings.mode = EdnaAppMode.server;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final language in ['en', 'de']) {
      TrLocale.language = language;
      for (final width in [1200.0, 420.0]) {
        await tester.binding.setSurfaceSize(Size(width, 2400));
        for (final scheme in HudScheme.values) {
          settings.hudScheme = scheme;
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey((language, width, scheme)),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SettingsPage(),
            ),
          );
          await tester.pumpAndSettle();
          final name = find.descendant(
            of: find.byKey(const ValueKey('prefs-hud-scheme')),
            matching: find.text(hudSchemeName(scheme)),
          );
          expect(name, findsWidgets, reason: '$language $width $scheme');
          final paragraph = tester.renderObject<RenderParagraph>(name.first);
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: '"${hudSchemeName(scheme)}" cut off at $width',
          );
        }
      }
    }
  });

  test('the game first, then by name in the language of the app', () {
    expect(hudSchemesInOrder().map(hudSchemeName), [
      'As in the game',
      'Blue',
      'Brown',
      'Cyan',
      'Elite orange',
      'Green',
      'Magenta',
      'Purple',
      'White',
    ]);
    TrLocale.language = 'de';
    final german = hudSchemesInOrder();
    expect(german.first, HudScheme.game);
    expect(german.skip(1).map(hudSchemeName), [
      'Blau',
      'Braun',
      'Cyan',
      'Elite-Orange',
      'Grün',
      'Lila',
      'Magenta',
      'Weiß',
    ]);
    expect(german, hasLength(HudScheme.values.length));
  });
}
