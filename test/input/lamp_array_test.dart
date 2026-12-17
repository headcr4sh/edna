import 'dart:io';

import 'package:edna/input/device_lights.dart';
import 'package:edna/input/hid_descriptor.dart';
import 'package:edna/input/lamp_array.dart';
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
    expect((found.single.keys, found.single.edge), (4, 4));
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

  test('in danger, the keys stay and red runs around the edge', () async {
    final lights = backend();
    final device0 = (await lights.devices()).single;
    await lights.light(device0, const DeviceLight.static(0xFFFF8000));
    // The head at the left lamp (place 0).
    await lights.light(device0, const DeviceLight.alarm(0xFFFF8000, 0));
    for (var key = 0; key < 4; key++) {
      expect(device.colours[key], 0xff8000);
    }
    final edge = [for (var i = 4; i < 8; i++) device.colours[i]!];
    expect(edge[0], LampArray.alarmColour(0) & 0xffffff);
    // Red, and the lamps further behind the head darker.
    for (final c in edge) {
      expect(c >> 16, greaterThan(0));
    }
    expect(edge[1] >> 16, lessThanOrEqualTo(edge[0] >> 16));
    // The head moves on, clockwise: to the top.
    await lights.light(device0, const DeviceLight.alarm(0xFFFF8000, .25));
    expect(device.colours[5], LampArray.alarmColour(0) & 0xffffff);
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
    expect(device.autonomous, isTrue);
    expect(device.closed, isTrue);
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
