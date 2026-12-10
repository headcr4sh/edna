import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/secrets/secrets.dart';
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../secrets/memory_secret_store.dart';

void main() {
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
  });

  Future<void> openEdsm(final WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'app.mode': 'server',
      'app.locale': 'en',
    });
    await EdnaAppSettings().initialize();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('prefs-edsm')));
    await tester.pumpAndSettle();
  }

  testWidgets('without a credential store, where keys are entered, it says '
      'that they are kept for this run only', (tester) async {
    Secrets.instance = Secrets(store: const NoSecretStore());
    await openEdsm(tester);
    expect(
      find.byKey(const ValueKey('prefs-no-credential-store')),
      findsOneWidget,
    );
  });

  testWidgets('with one, nothing is said', (tester) async {
    Secrets.instance = Secrets(store: MemorySecretStore());
    await openEdsm(tester);
    expect(
      find.byKey(const ValueKey('prefs-no-credential-store')),
      findsNothing,
    );
  });
}
