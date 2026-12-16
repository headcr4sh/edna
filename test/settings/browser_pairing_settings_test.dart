import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/network/client_display.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/settings/settings_page.dart'
    show BrowserPairing, SettingsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import '../mock_preferences.dart';

class _Browser extends ChangeNotifier implements BrowserPairing {
  @override
  String deviceName = 'Firefox';
  bool forgotten = false;

  @override
  Future<void> rename(final String name) async {
    deviceName = name;
    notifyListeners();
  }

  @override
  Future<void> forget() async => forgotten = true;
}

void main() {
  // Outside of the fake time of a widget test: their timers are real ones.
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
  });

  testWidgets('a browser names itself and forgets its pairing there', (
    tester,
  ) async {
    mockPreferences({'app.mode': 'client', 'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final browser = _Browser();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (final context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsPage(browser: browser)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('prefs-devices')));
    await tester.pumpAndSettle();
    expect(find.text('Firefox'), findsOneWidget);
    // No servers to choose from: a browser has the one it came from.
    expect(find.text('E.D.N.A Servers'), findsNothing);
    // It chooses what it shows itself.
    await tester.tap(find.byKey(const ValueKey('client-display')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CMDR › Missions').last);
    await tester.pumpAndSettle();
    expect(clientDisplay.value, const ClientDisplay(page: 'missions'));
    clientDisplay.value = ClientDisplay.standard;
    await tester.tap(find.byKey(const ValueKey('forget-pairing')));
    await tester.pumpAndSettle();
    expect(browser.forgotten, isTrue);
    expect(find.byType(SettingsPage), findsNothing);
  });
}
