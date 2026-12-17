import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/razer_chroma.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

/// Two devices which take everything.
class _FakeBackend implements RazerBackend {
  @override
  Future<List<RazerDevice>> devices() async => const [
    RazerDevice(id: 'DK1', name: 'Razer Dock'),
    RazerDevice(id: 'PM1', name: 'Razer Mouse'),
  ];

  final written = <String>[];

  @override
  Future<void> light(final RazerDevice device, final RazerLight light) async =>
      written.add(device.id);

  @override
  bool get breathes => true;

  @override
  bool get restoresOnClose => false;

  @override
  Future<void> close() async {}
}

void main() {
  // Outside of the fake time of a widget test: their timers are real ones.
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
  });

  testWidgets('the Razer page lists the devices, each to turn off', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    mockPreferences({
      'app.mode': 'server',
      'app.locale': 'en',
      'hardware.razerChroma': true,
    });
    final settings = EdnaAppSettings();
    await settings.initialize();
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final backend = _FakeBackend();
    final previous = RazerChroma.instance;
    final chroma = RazerChroma.instance = RazerChroma(
      backend: backend,
      accent: () => 0xFFFF8000,
      danger: () => false,
      jumping: () => false,
      changes: settings,
    )..configure(enabled: true);

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('prefs-hardware')));
    await tester.pumpAndSettle();
    // The X52 first; Razer Chroma along the bottom.
    expect(find.byKey(const ValueKey('x52-display')), findsOneWidget);
    expect(find.byKey(const ValueKey('razer-chroma')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('hardware-tab-razer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('razer-chroma')), findsOneWidget);
    expect(find.byKey(const ValueKey('razer-state-ready')), findsOneWidget);
    expect(find.text('Razer Dock'), findsOneWidget);
    expect(find.text('Razer Mouse'), findsOneWidget);

    // Turned off: left alone from now on.
    await tester.tap(find.byKey(const ValueKey('razer-device-PM1')));
    await tester.pumpAndSettle();
    expect(settings.razerChromaOff, {'PM1'});
    backend.written.clear();
    chroma.configure(enabled: false);
    await tester.pump();
    expect(backend.written, isEmpty);

    // Turned off as a whole: no devices to choose from.
    await tester.tap(find.byKey(const ValueKey('razer-chroma')));
    await tester.pumpAndSettle();
    expect(settings.razerChroma, isFalse);
    expect(find.text('Razer Dock'), findsNothing);

    RazerChroma.instance = previous;
    debugDefaultTargetPlatformOverride = null;
  });
}
