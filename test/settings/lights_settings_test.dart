import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:edna/app_mode.dart';
import 'package:edna/input/action_emitter.dart';
import 'package:edna/input/edna_actions.dart';
import 'package:edna/input/input_bindings_file.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/dark_mount_layout.dart';
import 'package:edna/input/device_lights.dart';
import 'package:edna/input/display_keys.dart' show DisplayKeyFunction;
import 'package:edna/input/lamp_array.dart';
import 'package:edna/input/qmk_via.dart';
import 'package:edna/input/razer_chroma.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/settings/dark_mount_preview.dart';
import 'package:edna/input/dark_mount.dart' show DarkMountStatus;
import 'package:edna/settings/settings_page.dart'
    show SettingsPage, darkMountToldByLights;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../input/lamp_array_fake.dart';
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
  test('a missing Dark Mount is told once, not by the lights and the keys', () {
    expect(
      darkMountToldByLights(DarkMountStatus.notFound, LightStatus.notFound),
      isTrue,
    );
    expect(
      darkMountToldByLights(DarkMountStatus.noAccess, LightStatus.noAccess),
      isTrue,
    );
    // The lights tell nothing about it: the keys do.
    expect(
      darkMountToldByLights(DarkMountStatus.notFound, LightStatus.ready),
      isFalse,
    );
    expect(
      darkMountToldByLights(DarkMountStatus.noNumpad, LightStatus.ready),
      isFalse,
    );
    expect(
      darkMountToldByLights(DarkMountStatus.otherApp, LightStatus.notFound),
      isFalse,
    );
  });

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

  testWidgets('key assignments are optional and there is no detached keypad', (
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
    expect(find.byKey(const ValueKey('lamp-array')), findsNothing);
    expect(find.byKey(const ValueKey('dark-mount-keys')), findsNothing);
    final connect = find.byKey(const ValueKey('dark-mount'));
    expect(connect, findsOneWidget);
    expect(settings.darkMount, isFalse);
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(settings.darkMount, isTrue);
    final assignments = find.byKey(const ValueKey('dark-mount-keys'));
    expect(settings.darkMountKeysOn, isFalse);
    expect(find.byType(DisplayKeysPreview), findsNothing);
    await tester.tap(assignments);
    await tester.pumpAndSettle();
    expect(settings.darkMountKeysOn, isTrue);
    expect(find.byType(DisplayKeysPreview), findsNothing);
    await tester.tap(assignments);
    await tester.pumpAndSettle();
    expect(find.byType(DisplayKeysPreview), findsNothing);
    await settings.initialize();
    expect(settings.darkMountKeysOn, isFalse);
    expect(settings.darkMount, isTrue);

    expect(
      find.byKey(const ValueKey('lamp-array-preview-danger')),
      findsNothing,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  test('retired icon-only keys never acquire a game action', () async {
    mockPreferences({
      'hardware.darkMountKeys': [
        'shields',
        'silentRunning',
        'massLock',
        'nightVision',
      ],
    });
    final settings = await EdnaAppSettings().initialize();
    expect(
      settings.darkMountKeys.take(3),
      everyElement(DisplayKeyFunction.none),
    );
    expect(settings.darkMountKeys[3], DisplayKeyFunction.nightVision);
    expect(settings.darkMountKeys.last, DisplayKeyFunction.none);
  });

  test(
    'existing opt-in is carried over only for both Dark Mount features',
    () async {
      mockPreferences({'hardware.lampArray': true});
      final settings = await EdnaAppSettings().initialize();
      expect(settings.darkMount, isFalse);
      mockPreferences({
        'hardware.darkMountKeysOn': true,
        'hardware.lampArray': true,
      });
      await settings.initialize();
      expect(settings.darkMount, isTrue);
      expect(settings.darkMountKeysOn, isTrue);
    },
  );

  testWidgets('display menu shows the in-game shortcut and assigns usable keys', (
    tester,
  ) async {
    mockPreferences({'app.locale': 'en', 'hardware.darkMountKeysOn': true});
    final settings = await EdnaAppSettings().initialize();
    // The test harness provides its own empty home directory.
    final file = inputBindingsCustomFile();
    expect(file.absolute.path, startsWith(Directory.systemTemp.absolute.path));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('''<Root>
      <Supercruise>
        <Secondary Device="Keyboard" Key="Key_J">
          <Modifier Device="Keyboard" Key="Key_LeftShift" />
        </Secondary>
      </Supercruise>
      <NightVisionToggle>
        <Primary Device="SaitekX52Pro" Key="Joy_13" />
        <Secondary Device="Keyboard" Key="Key_N" />
      </NightVisionToggle>
      <GalaxyMapOpen>
        <Primary Device="Keyboard" Key="Key_G" />
      </GalaxyMapOpen>
    </Root>''');
    final actions = EdnaActions();
    await tester.runAsync(() async {
      actions.configure(EdnaAppMode.server);
      await (actions.emitter as LocalActionEmitter).bindings.reload();
    });
    addTearDown(() => actions.configure(EdnaAppMode.client));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 240, height: 120, child: DisplayKeysPreview()),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('dark-mount-key-0')));
    await tester.pumpAndSettle();
    Finder item(String name) => find.byKey(ValueKey('dark-mount-key-0-$name'));
    expect(find.byType(PopupMenuItem<DisplayKeyFunction>), findsNWidgets(20));
    expect(
      find.descendant(
        of: item('supercruise'),
        matching: find.text('Left Shift + J'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: item('nightVision'), matching: find.text('N')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<PopupMenuItem<DisplayKeyFunction>>(item('supercruise'))
          .enabled,
      isTrue,
    );
    expect(
      tester
          .widget<PopupMenuItem<DisplayKeyFunction>>(item('shipLights'))
          .enabled,
      isFalse,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(item('shipLights')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'In Elite Dangerous under Options → Controls, assign a key with or without Shift, Ctrl, Alt or Win.',
      ),
      findsOneWidget,
    );
    await mouse.removePointer();
    await tester.pumpAndSettle();
    await tester.tap(item('supercruise'));
    await tester.pumpAndSettle();
    expect(settings.darkMountKeys.first, DisplayKeyFunction.supercruise);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('dark-mount-key-0')),
        matching: find.byTooltip('Supercruise · Left Shift + J'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('dark-mount-key-0')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(item('nightVision'));
    await tester.pumpAndSettle();
    await tester.tap(item('nightVision'));
    await tester.pumpAndSettle();
    expect(settings.darkMountKeys.first, DisplayKeyFunction.nightVision);
    await tester.tap(find.byKey(const ValueKey('dark-mount-key-0')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(item('galaxyMap'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: item('galaxyMap'), matching: find.text('G')),
      findsOneWidget,
    );
    await tester.tap(item('galaxyMap'));
    await tester.pumpAndSettle();
    expect(settings.darkMountKeys.first, DisplayKeyFunction.galaxyMap);
  }, skip: !Platform.isLinux && !Platform.isWindows);

  testWidgets('edit and restore the colours of individual Dark Mount LEDs', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    mockPreferences({
      'app.mode': 'server',
      'app.locale': 'en',
      'hardware.darkMount': true,
    });
    final settings = await EdnaAppSettings().initialize();
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final root = Directory.systemTemp.createTempSync('lamparray');
    addTearDown(() => root.deleteSync(recursive: true));
    final dir = Directory('${root.path}/hidraw3/device')
      ..createSync(recursive: true);
    File(
      '${dir.path}/uevent',
    ).writeAsStringSync('HID_ID=0003:0000373F:00000001\n');
    File(
      '${dir.path}/report_descriptor',
    ).writeAsBytesSync(lampArrayDescriptor());
    // All lamps report the same purpose. Even identical coordinates must
    // produce distinct, clickable keys for each layout.
    final device = FakeLampArray(List.filled(201, (x: 0, y: 0, purposes: 2)));
    final previous = DeviceLights.lampArray;
    var danger = false;
    final lights = DeviceLights.lampArray = DeviceLights(
      backend: LampArray(root: root.path, open: (_) => device),
      lampColours: () => settings.darkMountColours,
      accent: () => 0xffff8000,
      danger: () => danger,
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
    await tester.tap(find.byKey(const ValueKey('hardware-tab-bequiet')));
    await tester.pumpAndSettle();
    expect(device.autonomous, isFalse);
    final counts = find.text('104 keys · 96 edge LEDs');
    expect(counts, findsOneWidget);
    final layout = find.byKey(const ValueKey('dark-mount-layout'));
    expect(
      tester.getRect(layout).left - tester.getRect(counts).right,
      closeTo(12, .5),
    );
    expect(
      tester.getCenter(layout).dy,
      closeTo(tester.getCenter(counts).dy, 1),
    );
    expect(find.byTooltip('Reset palette'), findsNothing);
    Finder led(int id) => find.byKey(ValueKey('dark-mount-led-$id'));
    Rect box(int id) => tester.getRect(led(id));
    final key = led(67);
    final edge = led(16);
    expect(find.descendant(of: key, matching: find.text('W')), findsOneWidget);
    expect(
      find.descendant(of: led(88), matching: find.text('S')),
      findsOneWidget,
    );
    expect(box(67).center.dx, inInclusiveRange(box(88).left, box(88).right));
    expect(box(67).bottom, closeTo(box(88).top, .01));
    expect(led(151), findsNothing);
    expect(box(101).right, closeTo(box(102).left, .01));
    expect(box(101).width, closeTo(2.25 * box(88).width, .01));
    expect(box(78).right, closeTo(box(98).right, .01));
    expect(box(78).bottom, closeTo(box(98).top, .01));
    expect(box(98).height, closeTo(box(88).height, .01));
    expect(box(98).width, closeTo(2.25 * box(88).width, .01));

    Finder display(int i) => find.byKey(ValueKey('dark-mount-key-$i'));
    final assignments = find.byKey(const ValueKey('dark-mount-keys'));
    for (var i = 0; i < 8; i++) {
      final face = tester.getRect(display(i));
      final num = box(166 + i % 4);
      expect(face.center.dx, closeTo(num.center.dx, .01));
      expect(face.bottom, lessThan(num.top));
      if (i >= 4) {
        expect(face.top, greaterThan(tester.getRect(display(i - 4)).bottom));
      }
    }
    await tester.tap(display(0));
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuButton<DisplayKeyFunction>), findsNothing);

    await tester.tap(assignments);
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuButton<DisplayKeyFunction>), findsNWidgets(8));
    await tester.tap(display(0));
    await tester.pumpAndSettle();
    final disabled = find.byKey(const ValueKey('dark-mount-key-0-supercruise'));
    expect(
      tester.widget<PopupMenuItem<DisplayKeyFunction>>(disabled).enabled,
      isFalse,
    );
    expect(
      find.descendant(
        of: disabled,
        matching: find.byTooltip(
          'In Elite Dangerous under Options → Controls, assign a key with or without Shift, Ctrl, Alt or Win.',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(disabled);
    await tester.pumpAndSettle();
    expect(settings.darkMountKeys.first, DisplayKeyFunction.landingGear);
    await tester.ensureVisible(
      find.byKey(const ValueKey('dark-mount-key-0-none')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dark-mount-key-0-none')));
    await tester.pumpAndSettle();
    expect(settings.darkMountKeys.first, DisplayKeyFunction.none);
    await tester.tap(assignments);
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuButton<DisplayKeyFunction>), findsNothing);
    expect(display(0), findsOneWidget);
    expect(settings.darkMountKeys.first, DisplayKeyFunction.none);

    final selector = find.byKey(const ValueKey('dark-mount-layout'));
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('DE ISO').last);
    await tester.pumpAndSettle();
    expect(find.text('105 keys · 96 edge LEDs'), findsOneWidget);
    expect(box(151).right, closeTo(box(102).left, .01));
    expect(box(98).height, closeTo(2 * box(88).height, .01));
    for (final (id, legend) in [
      (71, 'Z'),
      (76, 'Ü'),
      (78, '#'),
      (96, 'Ö'),
      (97, 'Ä'),
      (102, 'Y'),
      (151, '<'),
    ]) {
      expect(
        find.descendant(of: led(id), matching: find.text(legend)),
        findsOneWidget,
      );
    }
    expect(box(119).width, greaterThan(6 * box(88).width));
    expect(box(175).height, closeTo(2 * box(174).height, .01));
    expect(box(192).bottom, closeTo(box(191).bottom, .01));
    expect(box(190).left, greaterThan(box(126).right));
    expect(device.colours[67], 0xffffff);
    expect(device.colours[16], 0xff0000);
    await tester.tap(find.byKey(const ValueKey('dark-mount-colour-170')));
    await tester.pumpAndSettle();
    await tester.tap(edge);
    await tester.pumpAndSettle();
    expect(device.colours[16], 0x0000aa);
    // ISO Enter's bounding box overlaps the # key. Its cutout must
    // leave the right side of # clickable.
    await tester.tapAt(box(78).centerRight - const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(device.colours[78], 0x0000aa);
    expect(device.colours[98], 0xffff22);
    await tester.tapAt(box(98).topLeft + const Offset(5, 10));
    await tester.pumpAndSettle();
    expect(device.colours[98], 0x0000aa);

    await tester.tap(find.byKey(const ValueKey('dark-mount-colour-add')));
    await tester.pumpAndSettle();
    final hex = find.byKey(const ValueKey('dark-mount-colour-hex'));
    await tester.enterText(hex, '#17A492');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Save').hitTestable());
    await tester.pumpAndSettle();
    expect(settings.darkMountPalette, contains(0x17a492));
    await tester.tap(key);
    await tester.pumpAndSettle();
    expect(device.colours[67], 0x17a492);
    await settings.initialize();
    await tester.pumpAndSettle();
    expect(settings.darkMountColours[67], 0x17a492);
    expect(settings.darkMountLayout, DarkMountLayout.de);
    expect(settings.darkMountPalette, contains(0x17a492));
    await tester.tap(find.byKey(const ValueKey('dark-mount-colour-delete')));
    await tester.pumpAndSettle();
    expect(settings.darkMountPalette, isNot(contains(0x17a492)));
    expect(settings.darkMountColours[67], 0x17a492);

    BoxDecoration previewDot(int id) {
      final dot = tester.widget<DecoratedBox>(
        find.descendant(of: led(id), matching: find.byType(DecoratedBox)),
      );
      return dot.decoration as BoxDecoration;
    }

    void expectPreview(int id) {
      expect(previewDot(id).color, Color(0xff000000 | device.colours[id]!));
    }

    void expectLocked(bool locked) {
      for (final name in ['colour-add', 'colour-delete', 'reset-layout']) {
        final control = find.byKey(ValueKey('dark-mount-$name'));
        expect(tester.widget<IconButton>(control).onPressed == null, locked);
      }
    }

    await tester.tap(find.byKey(const ValueKey('dark-mount-colour-170')));
    await tester.pumpAndSettle();
    expectLocked(false);
    final preview = find.byKey(const ValueKey('lamp-array-preview-danger'));
    final jump = find.byKey(const ValueKey('lamp-array-preview-jump'));
    await tester.tap(jump);
    await tester.pump(const Duration(milliseconds: 100));
    expectPreview(16);
    expectLocked(true);
    await tester.tap(key);
    await tester.tap(edge);
    await tester.pump(const Duration(milliseconds: 100));
    expect(settings.darkMountColours[67], 0x17a492);
    expect(settings.darkMountColours[16], 0x0000aa);
    expectPreview(16);
    expect(device.colours[16], 0);
    expect(device.colours[67], 0x17a492);
    await tester.pump(const Duration(milliseconds: 500));
    expect(device.colours[0], 0x0000ff);
    expect(device.colours[152], 0x0000ff);
    expectPreview(0);
    expectPreview(152);
    await tester.tap(preview);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Stop the preview'), findsOneWidget);
    expect(device.autonomous, isFalse);
    expect(device.colours[16], 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(device.colours[67], 0x17a492);
    expect(device.colours[16], 0xff0000);
    expect(device.colours[152], 0xff0000);
    expectPreview(16);
    expectPreview(152);
    expectLocked(true);
    // Both a normally dark LED and a coloured one keep their outline at
    // the bottom of the pulse. The glow fades on both sides of black.
    final borders = [previewDot(0).border, previewDot(16).border];
    for (final ms in [480, 20, 20]) {
      await tester.pump(Duration(milliseconds: ms));
      expect([previewDot(0).border, previewDot(16).border], borders);
      expect(
        previewDot(16).boxShadow?.firstOrNull?.color.a ?? 0,
        lessThan(.01),
      );
      expectPreview(16);
    }
    await tester.pump(const Duration(milliseconds: 480));
    expect(device.colours[16], 0xff0000);
    await tester.tap(preview);
    await tester.pump(const Duration(milliseconds: 300));
    expectLocked(true);
    expectPreview(16);
    await tester.pump(const Duration(milliseconds: 100));
    expectLocked(false);
    expect(device.colours[16], 0x0000aa);
    await tester.tap(preview);
    await tester.pump(const Duration(milliseconds: 700));

    // A real alarm outlasts the preview.
    danger = true;
    await tester.tap(preview);
    await tester.pump();
    expect(device.colours[16], 0xff0000);
    danger = false;
    await tester.pump(const Duration(milliseconds: 400));
    expect(device.autonomous, isFalse);
    expect(device.colours[67], 0x17a492);
    expect(device.colours[16], 0x0000aa);

    await tester.tap(find.byKey(const ValueKey('dark-mount-reset-layout')));
    await tester.pumpAndSettle();
    expect(device.colours[67], 0xffffff);
    expect(device.colours[16], 0xff0000);
    await tester.tap(preview);
    await tester.pump(const Duration(milliseconds: 700));
    expect(device.colours[0], 0xff0000);
    await tester.tap(find.byKey(const ValueKey('hardware-tab-x52')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(device.colours[0], 0);
    await lights.close();
    expect(device.autonomous, isFalse);
    expect(device.closed, isTrue);
    DeviceLights.lampArray = previous;
    debugDefaultTargetPlatformOverride = null;
  });
}
