import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/preferences.dart' show preferences;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
  });

  testWidgets('overlay sliders preview immediately and save on release', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final settings = await EdnaAppSettings().initialize();
    final prefs = await preferences();
    await tester.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('prefs-overlay')));
    await tester.pumpAndSettle();

    Slider slider(final String id) =>
        tester.widget(find.byKey(ValueKey('game-overlay-$id')));
    expect(slider('horizontal-visor-curvature').value, 25);
    expect(slider('vertical-visor-curvature').value, 25);
    expect(slider('background-opacity').value, 75);

    slider('horizontal-visor-curvature').onChanged!(50);
    expect(settings.overlayAppearance.value.horizontalCurvature, 50);
    expect(settings.overlayAppearance.value.verticalCurvature, 25);
    expect(prefs.getInt('window.gameOverlayHorizontalCurvature'), isNull);
    slider('horizontal-visor-curvature').onChangeEnd!(50);
    expect(prefs.getInt('window.gameOverlayHorizontalCurvature'), 50);

    expect(slider('background-opacity').min, 30);
    expect(slider('background-opacity').max, 100);
    slider('background-opacity').onChanged!(30);
    expect(settings.overlayAppearance.value.backgroundOpacity, 30);
    expect(prefs.getInt('window.gameOverlayBackgroundOpacity'), isNull);
    slider('background-opacity').onChangeEnd!(30);

    slider('vertical-visor-curvature').onChanged!(0);
    expect(settings.overlayAppearance.value.verticalCurvature, 0);
    expect(settings.overlayAppearance.value.horizontalCurvature, 50);
    expect(prefs.getInt('window.gameOverlayVerticalCurvature'), isNull);
    slider('vertical-visor-curvature').onChangeEnd!(0);
    await tester.pumpAndSettle();
    await settings.initialize();
    expect(settings.overlayAppearance.value, (
      horizontalCurvature: 50,
      verticalCurvature: 0,
      backgroundOpacity: 30,
    ));

    // Saved before there was a least.
    await prefs.setInt('window.gameOverlayBackgroundOpacity', 0);
    await settings.initialize();
    expect(settings.overlayAppearance.value.backgroundOpacity, 30);
  });
}
