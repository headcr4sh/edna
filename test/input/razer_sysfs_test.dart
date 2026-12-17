import 'dart:io';

import 'package:edna/input/device_lights.dart';
import 'package:edna/input/razer_chroma.dart';
import 'package:edna/input/razer_sysfs.dart';
import 'package:flutter_test/flutter_test.dart';

/// Writes recorded as `<file> r,g,b`; files in [refuse] fail with [error].
class _Recording extends RazerSysfs {
  final writes = <String>[];
  final refuse = <String>{};
  int error = 22;

  /// Whether breathing takes one colour only, as some devices do.
  bool oneColour = false;

  @override
  void write(final String file, final List<int> bytes) {
    if (refuse.contains(file) ||
        (oneColour && file.endsWith('breath') && bytes.length != 3)) {
      throw FileSystemException('refused', file, OSError('no', error));
    }
    writes.add('$file ${bytes.join(',')}');
  }
}

const _device = RazerDevice(
  id: 'PM1',
  name: 'Razer Mouse',
  zones: [
    RazerZone('/m/logo_', breathes: true),
    RazerZone('/m/scroll_', breathes: false),
  ],
);

void main() {
  const breath = DeviceLight.breath(0xFF010203, 0xFF040506);

  test('static in every zone, breathing where a zone can', () async {
    final sysfs = _Recording();
    await sysfs.light(_device, const DeviceLight.static(0xFFFF8000));
    await sysfs.light(_device, breath);
    expect(sysfs.writes, [
      '/m/logo_matrix_effect_static 255,128,0',
      '/m/scroll_matrix_effect_static 255,128,0',
      '/m/logo_matrix_effect_breath 1,2,3,4,5,6',
      '/m/scroll_matrix_effect_static 1,2,3',
    ]);
  });

  test('one colour of breathing, or none, where that is all', () async {
    final sysfs = _Recording()..oneColour = true;
    await sysfs.light(_device, breath);
    sysfs.refuse.add('/m/logo_matrix_effect_breath');
    await sysfs.light(_device, breath);
    expect(sysfs.writes, [
      '/m/logo_matrix_effect_breath 1,2,3',
      '/m/scroll_matrix_effect_static 1,2,3',
      '/m/logo_matrix_effect_static 1,2,3',
      '/m/scroll_matrix_effect_static 1,2,3',
    ]);
  });

  test('tells denied access from other failures', () async {
    final sysfs = _Recording()
      ..refuse.add('/m/logo_matrix_effect_static')
      ..error = 13;
    await expectLater(
      sysfs.light(_device, const DeviceLight.static(0)),
      throwsA(
        isA<LightException>().having(
          (e) => e.status,
          'status',
          LightStatus.noAccess,
        ),
      ),
    );
    sysfs.error = 19;
    await expectLater(
      sysfs.light(_device, const DeviceLight.static(0)),
      throwsA(
        isA<LightException>().having(
          (e) => e.status,
          'status',
          LightStatus.failed,
        ),
      ),
    );
  });

  group('devices', () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync('razer'));
    tearDown(() => root.deleteSync(recursive: true));

    void device(
      final String driver,
      final String name,
      final Map<String, String> files,
    ) {
      final dir = Directory('${root.path}/$driver/$name')
        ..createSync(recursive: true);
      for (final MapEntry(:key, :value) in files.entries) {
        File('${dir.path}/$key').writeAsStringSync(value);
      }
    }

    test('are found each once, with their zones', () async {
      expect(await RazerSysfs(root: root.path).devices(), isNull);
      Directory('${root.path}/usbhid').createSync();
      expect(await RazerSysfs(root: root.path).devices(), isNull);
      // Two interfaces of one device, and one without lights.
      for (final hid in ['002D', '002E']) {
        device('razeraccessory', '0003:1532:0F1A.$hid', {
          'device_type': 'Razer Core X Chroma\n',
          'device_serial': 'BY1\n',
          'matrix_effect_static': '',
          'matrix_effect_breath': '',
          'charging_matrix_effect_static': '',
        });
      }
      device('razeraccessory', '0003:1532:0F1A.002F', {'version': ''});
      device('razermouse', '0003:1532:0060.0027', {
        'device_type': 'Razer Lancehead',
        'logo_matrix_effect_static': '',
        'logo_matrix_effect_breath': '',
        'scroll_matrix_effect_static': '',
      });
      device('razermouse', 'module', {});
      final sysfs = RazerSysfs(root: root.path);
      final found = (await sysfs.devices())!;
      expect(found.map((final d) => (d.id, d.name)), [
        ('BY1', 'Razer Core X Chroma'),
        ('1532:0060', 'Razer Lancehead'),
      ]);
      expect(found[0].zones.single.prefix, endsWith('.002D/'));
      expect(found[1].zones.map((final z) => z.file('x').split('/').last), [
        'logo_matrix_effect_x',
        'scroll_matrix_effect_x',
      ]);
      expect(found[1].zones.map((final z) => z.breathes), [true, false]);
      // Written as the driver takes it: three bytes, to a file which, as
      // the driver's, cannot be read.
      final static = found[1].zones.first.file('static');
      await Process.run('chmod', ['220', static]);
      await sysfs.light(found[1], const DeviceLight.static(0xFF010203));
      await Process.run('chmod', ['644', static]);
      expect(File(found[1].zones.first.file('static')).readAsBytesSync(), [
        1,
        2,
        3,
      ]);
    });
  });
}
