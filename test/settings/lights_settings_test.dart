import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/device_lights.dart';
import 'package:edna/input/display_keys.dart' show DisplayKeyFunction;
import 'package:edna/input/qmk_via.dart';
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
class _FakeBackend implements LightBackend<RazerDevice> {
  @override
  Future<List<RazerDevice>> devices() async => const [
    RazerDevice(id: 'DK1', name: 'Razer Dock'),
    RazerDevice(id: 'PM1', name: 'Razer Mouse'),
  ];

  final written = <String>[];

  @override
  Future<void> light(final RazerDevice device, final DeviceLight light) async =>
      written.add(device.id);

  @override
  bool get breathes => true;

  @override
  bool get restoresOnClose => false;

  @override
  Future<void> release(final RazerDevice device) async {}

  @override
  Future<void> close() async {}
}

/// A keyboard with VIA: its backlight and underglow.
class _FakeKeyboards implements LightBackend<QmkLights> {
  @override
  Future<List<QmkLights>> devices() async => const [
    QmkLights(
      id: '5436:6060/backlight',
      name: 'Tokyo Keyboard Tokyo60',
      group: QmkGroup.backlight,
      node: '/dev/hidraw8',
    ),
    QmkLights(
      id: '5436:6060/underglow',
      name: 'Tokyo Keyboard Tokyo60',
      group: QmkGroup.underglow,
      node: '/dev/hidraw8',
    ),
  ];

  final released = <String>[];

  @override
  Future<void> light(final QmkLights lights, final DeviceLight light) async {}

  @override
  Future<void> release(final QmkLights lights) async => released.add(lights.id);

  @override
  bool get breathes => false;

  @override
  bool get restoresOnClose => true;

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
    final previous = DeviceLights.razer;
    final chroma = DeviceLights.razer = DeviceLights(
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

    DeviceLights.razer = previous;
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the QMK page lists the light groups of each keyboard', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    mockPreferences({
      'app.mode': 'server',
      'app.locale': 'en',
      'hardware.qmkLights': true,
    });
    final settings = EdnaAppSettings();
    await settings.initialize();
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final backend = _FakeKeyboards();
    final previous = DeviceLights.qmk;
    final lights = DeviceLights.qmk = DeviceLights(
      backend: backend,
      off: () => settings.qmkLightsOff,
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
    await tester.tap(find.byKey(const ValueKey('hardware-tab-qmk')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('qmk-lights')), findsOneWidget);
    expect(find.byKey(const ValueKey('qmk-state-ready')), findsOneWidget);
    expect(find.text('TOKYO KEYBOARD TOKYO60'), findsOneWidget);
    expect(find.text('Backlight'), findsOneWidget);
    expect(find.text('Underglow'), findsOneWidget);

    // The underglow turned off: its own lighting back.
    await tester.tap(
      find.byKey(const ValueKey('qmk-lights-5436:6060/underglow')),
    );
    await tester.pumpAndSettle();
    expect(settings.qmkLightsOff, {'5436:6060/underglow'});
    expect(backend.released, ['5436:6060/underglow']);

    lights.configure(enabled: false);
    await tester.tap(find.byKey(const ValueKey('qmk-lights')));
    await tester.pumpAndSettle();
    expect(settings.qmkLights, isFalse);
    expect(find.text('Underglow'), findsNothing);

    DeviceLights.qmk = previous;
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the be quiet! page shows the display keys without a keyboard', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    mockPreferences({'app.mode': 'server', 'app.locale': 'en'});
    final settings = EdnaAppSettings();
    await settings.initialize();
    await tester.binding.setSurfaceSize(const Size(1400, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('prefs-hardware')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hardware-tab-bequiet')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lamp-array')), findsOneWidget);
    expect(find.byKey(const ValueKey('dark-mount-keys')), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      expect(find.byKey(ValueKey('dark-mount-key-$i')), findsOneWidget);
    }

    // The first key shows the shields from now on.
    await tester.tap(find.byKey(const ValueKey('dark-mount-key-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dark-mount-key-0-shields')));
    await tester.pumpAndSettle();
    expect(settings.darkMountKeys.first, DisplayKeyFunction.shields);

    // The danger preview runs, and stops.
    await tester.tap(find.byKey(const ValueKey('lamp-array-preview-danger')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Stop the preview'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lamp-array-preview-danger')));
    await tester.pumpAndSettle();

    debugDefaultTargetPlatformOverride = null;
  });
}
