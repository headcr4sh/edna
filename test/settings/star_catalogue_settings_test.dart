import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/galaxy_map/star_catalogue.dart';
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

  Future<void> open(WidgetTester tester, String mode) async {
    mockPreferences({'app.mode': mode, 'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    await tester.binding.setSurfaceSize(const Size(1100, 1200));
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

  final spansh = find.byKey(const ValueKey('prefs-spansh'));
  final download = find.byKey(const ValueKey('stars-install'));
  final update = find.byKey(const ValueKey('stars-update'));
  final pause = find.byKey(const ValueKey('stars-pause'));
  final resume = find.byKey(const ValueKey('stars-resume'));
  final cancel = find.byKey(const ValueKey('stars-cancel'));

  testWidgets('clients do not offer a local catalogue download', (
    tester,
  ) async {
    await open(tester, 'client');
    expect(spansh, findsNothing);
  });

  testWidgets('Spansh reports transfer, import and estimated time left', (
    tester,
  ) async {
    await open(tester, 'server');
    await tester.tap(spansh);
    await tester.pumpAndSettle();
    final state = StarCatalogue.instance.state;
    addTearDown(() => state.value = const StarCatalogueState());

    StarCatalogueState importing(Duration remaining) => StarCatalogueState(
      task: StarCatalogueTask.importing,
      progress: 0.5,
      stats: CatalogueStats(
        receivedBytes: 3300250000,
        totalBytes: 6600500000,
        processed: 100000000,
        added: 59999999,
        megabytesPerSecond: 14.75,
        systemsPerSecond: 152435.9,
        remaining: remaining,
      ),
    );
    state.value = importing(const Duration(hours: 1, minutes: 2, seconds: 3));
    await tester.pump();
    expect(find.text('Importing… 50 %'), findsOneWidget);
    expect(find.byTooltip('Importing… 50 %'), findsNothing);
    final transfer = find.text('3,300.25 / 6,600.5 MB');
    final bar = find.byType(LinearProgressIndicator);
    expect(
      tester.getTopLeft(transfer).dy,
      greaterThan(tester.getBottomLeft(bar).dy),
    );
    expect(find.text('14.75 MB/s'), findsOneWidget);
    expect(
      find.text('100,000,000 processed · 59,999,999 added'),
      findsOneWidget,
    );
    expect(find.text('152,436 systems/s'), findsOneWidget);
    expect(find.text('1h 2m'), findsOneWidget);
    expect(pause, findsOneWidget);
    expect(resume, findsNothing);
    expect(cancel, findsNothing);
    await tester.binding.setSurfaceSize(const Size(360, 800));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1h 2m'), findsOneWidget);
    for (final (remaining, label) in const [
      (Duration(minutes: 11, seconds: 45), '12 min'),
      (Duration(minutes: 1), '1 min'),
      (Duration(seconds: 42), '42 s'),
    ]) {
      state.value = importing(remaining);
      await tester.pump();
      expect(find.text(label), findsOneWidget);
    }

    state.value = StarCatalogueState(
      progress: state.value.progress,
      stats: state.value.stats,
      paused: true,
      error: 'Connection interrupted',
    );
    await tester.pump();
    expect(find.text('Paused 50 %'), findsOneWidget);
    expect(find.byTooltip('Paused 50 %'), findsNothing);
    expect(find.text('Failed: Connection interrupted'), findsOneWidget);
    expect(transfer, findsOneWidget);
    expect(find.textContaining('59,999,999 added'), findsOneWidget);
    expect(find.textContaining('MB/s'), findsNothing);
    expect(find.textContaining('systems/s'), findsNothing);
    expect(find.textContaining('Estimated time left'), findsNothing);
    expect(find.text('42 s'), findsNothing);
    expect(pause, findsNothing);
    expect(resume, findsOneWidget);
    expect(cancel, findsOneWidget);
    expect(download, findsNothing);

    state.value = const StarCatalogueState(
      task: StarCatalogueTask.updating,
      progress: 1,
      stats: CatalogueStats(
        receivedBytes: 19000000,
        totalBytes: 19000000,
        processed: 500000,
        added: 0,
        megabytesPerSecond: 0,
        systemsPerSecond: 0,
        remaining: Duration.zero,
        finishing: true,
      ),
    );
    await tester.pump();
    expect(find.text('Finalizing catalogue…'), findsOneWidget);
    expect(find.textContaining('Estimated time left'), findsNothing);
    expect(find.text('500,000 processed · 0 added'), findsOneWidget);
    expect(pause, findsNothing);
    expect(resume, findsNothing);
    expect(cancel, findsNothing);
  });

  testWidgets('the server offers catalogue actions only under Spansh', (
    tester,
  ) async {
    await open(tester, 'server');
    await tester.tap(find.byKey(const ValueKey('prefs-edsm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('edsm-send')), findsOneWidget);
    expect(download, findsNothing);
    await tester.tap(spansh);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('credit-www.spansh.co.uk')),
      findsOneWidget,
    );
    expect(download, findsOneWidget);
    expect(update, findsNothing);
    expect(find.byKey(const ValueKey('edsm-send')), findsNothing);

    final state = StarCatalogue.instance.state;
    addTearDown(() => state.value = const StarCatalogueState());
    state.value = const StarCatalogueState(
      task: StarCatalogueTask.importing,
      progress: 0.375,
    );
    await tester.pump();
    expect(cancel, findsOneWidget);
    expect(pause, findsNothing);
    expect(download, findsNothing);
    expect(find.textContaining('37.5 %'), findsOneWidget);
    final bar = find.byType(LinearProgressIndicator);
    expect(tester.widget<LinearProgressIndicator>(bar).value, 0.375);

    state.value = StarCatalogueState(systems: 1000, dumpOf: DateTime.now());
    await tester.pump();
    expect(cancel, findsNothing);
    expect(update, findsOneWidget);
    expect(download, findsNothing);

    state.value = StarCatalogueState(
      systems: 1000,
      dumpOf: DateTime.now().subtract(const Duration(days: 365)),
    );
    await tester.pump();
    expect(download, findsOneWidget);
    expect(update, findsNothing);
    expect(find.textContaining('six months'), findsOneWidget);
  });
}
