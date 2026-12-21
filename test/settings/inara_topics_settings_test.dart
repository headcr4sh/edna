import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/inara/inara_topics.dart' show InaraTopic;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/secrets/secrets.dart';
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';
import '../secrets/memory_secret_store.dart';

void main() {
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
    Secrets.instance = Secrets(store: MemorySecretStore());
  });

  testWidgets('a switch for every topic, and one for all of them', (
    tester,
  ) async {
    mockPreferences({'app.mode': 'server', 'app.locale': 'en'});
    final settings = await EdnaAppSettings().initialize();
    settings.inaraApiKey = 'key';
    await tester.binding.setSurfaceSize(const Size(1100, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('prefs-inara')));
    await tester.pumpAndSettle();

    final all = find.byKey(const ValueKey('inara-topic-all'));
    final combat = find.byKey(const ValueKey('inara-topic-combat'));
    final cargo = find.byKey(const ValueKey('inara-topic-cargo'));
    for (final topic in InaraTopic.values) {
      expect(find.byKey(ValueKey('inara-topic-${topic.name}')), findsOneWidget);
    }
    // Several in a row: dense.
    expect(tester.getTopLeft(cargo).dy, isNot(tester.getTopLeft(combat).dy));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('inara-topic-travel'))).dy,
      tester.getTopLeft(find.byKey(const ValueKey('inara-topic-landings'))).dy,
    );

    // Nothing to choose while sending is off.
    await tester.tap(cargo);
    await tester.pump();
    expect(settings.inaraTopicsOff, {InaraTopic.combat});

    await tester.tap(find.byKey(const ValueKey('inara-send')));
    await tester.pumpAndSettle();
    await tester.tap(cargo);
    await tester.pumpAndSettle();
    expect(settings.inaraTopicsOff, {InaraTopic.combat, InaraTopic.cargo});
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(settings.inaraTopicsOff, isEmpty);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(settings.inaraTopicsOff, InaraTopic.values.toSet());
  });
}
