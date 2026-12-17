import 'dart:io';

import 'package:archive/archive.dart' show getCrc32;
import 'package:edna/input/dark_mount_colours.dart';
import 'package:edna/input/device_lights.dart';
import 'package:edna/input/dark_mount_layout.dart';
import 'package:edna/input/hid_descriptor.dart';
import 'package:edna/input/lamp_array.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_test/flutter_test.dart';

import 'lamp_array_fake.dart';

void main() {
  late Directory root;
  late FakeLampArray device;

  /// Four keys in the middle, four lamps around them: left, top, right,
  /// bottom.
  final lamps = <FakeLamp>[
    for (var i = 0; i < 4; i++) (x: 40 + 10 * i, y: 50, purposes: 1),
    (x: 0, y: 50, purposes: 2),
    (x: 50, y: 0, purposes: 2),
    (x: 100, y: 50, purposes: 2),
    (x: 50, y: 100, purposes: 2),
  ];

  setUp(() {
    root = Directory.systemTemp.createTempSync('lamparray');
    final dir = Directory('${root.path}/hidraw3/device')
      ..createSync(recursive: true);
    File('${dir.path}/uevent').writeAsStringSync(
      'HID_ID=0003:0000373F:00000001\nHID_NAME=be quiet! Dark Mount\n',
    );
    File(
      '${dir.path}/report_descriptor',
    ).writeAsBytesSync(lampArrayDescriptor());
    device = FakeLampArray(lamps);
  });
  tearDown(() => root.deleteSync(recursive: true));

  LampArray backend() =>
      LampArray(root: root.path, dev: '/dev', open: (_) => device);

  test('the descriptor gives the fields of each report', () {
    final fields = parseHidDescriptor(lampArrayDescriptor());
    final multi = fields.where((f) => f.reportId == 4).toList();
    expect(multi.where((f) => f.usage == 0x590021), hasLength(8));
    expect(multi.where((f) => f.usage == 0x590051), hasLength(8));
    final attributes = fields.where((f) => f.reportId == 1);
    expect(attributes.map((f) => f.usage), contains(0x590003));
    expect(fields.every((f) => f.application == 0x590001), isTrue);
  });

  test('finds the device, its keys and its edge', () async {
    final found = await backend().devices();
    expect(found, hasLength(1));
    expect(found.single.name, 'be quiet! Dark Mount');
    expect(found.single.id, '373f:0001');
    expect(
      (found.single.keyCount(DarkMountLayout.us), found.single.edge),
      (4, 4),
    );
    expect(found.single.lamps[1], (id: 1, x: 50, y: 50, edge: false));
    expect(found.single.lamps[5], (id: 5, x: 50, y: 0, edge: true));
  });

  test('lights all lamps in one colour with one report', () async {
    final lights = backend();
    final found = await lights.devices();
    device.updates.clear();
    await lights.light(found.single, const DeviceLight.static(0xFFFF8000));
    expect(device.autonomous, isFalse);
    expect(device.updates, [6, 5]);
    expect(device.colours.values.toSet(), {0xff8000});
    // Nothing changed: nothing sent.
    device.updates.clear();
    await lights.light(found.single, const DeviceLight.static(0xFFFF8000));
    expect(device.updates, isEmpty);
  });

  test(
    '201 accent reports support ANSI and ISO keys and both frames',
    () async {
      device = FakeLampArray(List.filled(201, (x: 0, y: 0, purposes: 2)));
      final lights = backend();
      final found = (await lights.devices()).single;
      expect((found.keyCount(DarkMountLayout.us), found.edge), (104, 96));
      expect(found.keyCount(DarkMountLayout.de), 105);
      final keys = {
        for (final (first, last) in [
          (26, 41),
          (46, 62),
          (65, 81),
          (86, 98),
          (101, 113),
          (116, 126),
          (151, 151),
          (166, 169),
          (172, 175),
          (178, 180),
          (185, 187),
          (190, 192),
        ])
          for (var id = first; id <= last; id++) id,
      };
      expect(found.lamps.where((l) => !l.edge).map((l) => l.id).toSet(), keys);
      await lights.light(
        found,
        const DeviceLight.static(
          0xff112233,
          edge: (colour: 0xff0000, strength: 1.0),
        ),
      );
      for (final lamp in found.lamps.where((lamp) => lamp.edge)) {
        expect(device.colours[lamp.id], 0xff0000, reason: 'edge ${lamp.id}');
      }
      for (final id in keys) {
        expect(device.colours[id], 0x112233, reason: 'key $id');
      }
      await lights.close();
    },
  );

  test('both edge pulses fade through black and leave key colours intact', () {
    fakeAsync((clock) {
      final colours = {
        for (var i = 0; i < lamps.length; i++) i: 0x224466 + 2 * i,
      };
      final changes = ChangeNotifier();
      var danger = false, jumping = false;
      final lights = DeviceLights(
        backend: backend(),
        changes: changes,
        lampColours: () => colours,
        danger: () => danger,
        jumping: () => jumping,
        accent: () => 0xffff8000,
      )..configure(enabled: true);
      clock.flushMicrotasks();
      expect(device.colours, colours);
      device.updates.clear();
      void check(int ms, int rgb) {
        clock.elapse(Duration(milliseconds: ms));
        for (var key = 0; key < 4; key++) {
          expect(device.colours[key], colours[key]);
        }
        for (var edge = 4; edge < 8; edge++) {
          expect(device.colours[edge], rgb);
        }
      }

      jumping = true;
      changes.notifyListeners();
      clock.elapse(const Duration(milliseconds: 100));
      expect(device.colours[4], 0x112237);
      expect(device.colours[5], 0x112238);
      check(100, 0);
      check(500, 0x0000ff);
      check(500, 0);
      check(500, 0x0000ff);
      danger = true;
      changes.notifyListeners();
      check(100, 0x00007f);
      check(100, 0);
      check(500, 0xff0000);
      check(500, 0);
      check(500, 0xff0000);

      // Real danger has priority over the blue preview.
      lights.preview(LightPreview.jump);
      check(200, 0xa70000);
      danger = false;
      check(120, 0);
      check(500, 0x0000ff);
      lights.preview(null);
      jumping = false;
      changes.notifyListeners();
      check(200, 0);
      clock.elapse(const Duration(milliseconds: 100));
      expect(device.colours[4], 0x112237);
      clock.elapse(const Duration(milliseconds: 100));
      expect(device.colours, colours);
      expect(device.updates.toSet(), {4});
      device.updates.clear();
      clock.elapse(const Duration(seconds: 6));
      expect(device.updates, isEmpty);
      lights.configure(enabled: false);
      clock.flushMicrotasks();
    });
  });

  test('lets the device light itself again', () async {
    final lights = backend();
    final found = (await lights.devices()).single;
    await lights.light(found, const DeviceLight.static(0xFFFF8000));
    await lights.release(found);
    expect(device.autonomous, isTrue);
    await lights.light(found, const DeviceLight.static(0xFFFF8000));
    expect(device.autonomous, isFalse);
    await lights.close();
    expect(device.autonomous, isFalse);
    expect(device.closed, isTrue);
  });

  test('default layout matches all 201 RGB triples from Dark Mount Setup', () {
    expect(darkMountDefaultColours, hasLength(201));
    final bytes = [
      for (var i = 0; i < 201; i++)
        for (final shift in [16, 8, 0])
          darkMountDefaultColours[i]! >> shift & 255,
    ];
    expect(getCrc32(bytes), 0x2835b6b2);
  });

  test('closing mid-effect fades back to the saved layout', () {
    fakeAsync((clock) {
      final colours = {for (var i = 0; i < lamps.length; i++) i: 0x112233 + i};
      final lights = DeviceLights(
        backend: backend(),
        changes: ChangeNotifier(),
        lampColours: () => colours,
        danger: () => false,
        jumping: () => true,
        accent: () => 0xffff8000,
      )..configure(enabled: true);
      clock.elapse(const Duration(milliseconds: 700));
      expect(device.colours[4], 0x0000ff);
      lights.configure(enabled: false);
      // Rapid toggling must not start a second handoff mid-fade.
      lights.configure(enabled: true);
      lights.configure(enabled: false);
      clock.elapse(const Duration(milliseconds: 200));
      expect(device.colours[4], 0);
      expect(device.colours[3], colours[3]);
      clock.elapse(const Duration(milliseconds: 200));
      expect(device.colours, colours);
      expect(device.autonomous, isFalse);
      expect(device.closed, isTrue);
    });
  });

  test('ignores a LampArray from another model before opening it', () async {
    File(
      '${root.path}/hidraw3/device/uevent',
    ).writeAsStringSync('HID_ID=0003:0000373F:00000002\n');
    final lights = LampArray(
      root: root.path,
      open: (_) => fail('unexpected USB access'),
    );
    expect(await lights.devices(), isEmpty);
  });

  test('other devices are not lit', () async {
    File(
      '${root.path}/hidraw3/device/report_descriptor',
    ).writeAsBytesSync(const [0x05, 0x01, 0x09, 0x06, 0xa1, 0x01, 0xc0]);
    expect(await backend().devices(), isEmpty);
  });

  test('tells which device it may not open', () async {
    final lights = LampArray(
      root: root.path,
      open: (_) => throw const LightException(LightStatus.noAccess),
    );
    await expectLater(
      lights.devices(),
      throwsA(
        isA<LightException>()
            .having((e) => e.status, 'status', LightStatus.noAccess)
            .having((e) => e.detail, 'detail', '373f:0001'),
      ),
    );
  });
}
