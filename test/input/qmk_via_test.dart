import 'dart:io';

import 'package:edna/input/device_lights.dart';
import 'package:edna/input/hidraw.dart' show HidPort;
import 'package:edna/input/qmk_via.dart';
import 'package:flutter_test/flutter_test.dart';

/// A keyboard with VIA as QMK answers: the light groups on its [channels],
/// by value (1 brightness, 2 effect, 4 hue and saturation); 0xFF for what
/// it does not know.
class _FakeKeyboard implements HidPort {
  _FakeKeyboard({this.version = 12, this.answers = true});

  final int version;
  final bool answers;
  final channels = <int, Map<int, List<int>>>{
    1: {
      1: [0],
      2: [0],
    },
    2: {
      1: [255],
      2: [3],
      4: [0x55, 0xff],
    },
  };

  /// The values set, as `channel value bytes`.
  final set = <String>[];
  final _replies = <List<int>>[];
  var closed = false;

  @override
  void write(final List<int> report) {
    if (closed) throw const LightException(LightStatus.failed, 'closed');
    if (!answers) return;
    final reply = [...report, ...List.filled(viaReportSize - report.length, 0)];
    switch (report) {
      case [0x01]:
        reply
          ..[1] = version >> 8
          ..[2] = version & 0xff;
      case [0x08, final channel, final value]:
        final values = channels[channel]?[value];
        if (values == null) {
          reply[0] = 0xff;
        } else {
          reply.setRange(3, 3 + values.length, values);
        }
      case [0x07, final channel, final value, ...final bytes]:
        set.add('$channel $value ${bytes.join(' ')}');
        channels[channel]![value] = bytes;
      default:
        reply[0] = 0xff;
    }
    _replies.add(reply);
  }

  @override
  List<int>? read() => _replies.isEmpty ? null : _replies.removeAt(0);

  @override
  void setFeature(final List<int> report) => throw UnimplementedError();

  @override
  List<int> getFeature(final int id, final int length) =>
      throw UnimplementedError();

  @override
  void close() => closed = true;
}

void main() {
  late Directory root;
  late Map<String, _FakeKeyboard> keyboards;
  late Set<String> denied;

  /// Usage page 0xFF60, usage 0x61, as QMK's raw HID descriptor starts.
  const viaDescriptor = [0x06, 0x60, 0xff, 0x09, 0x61, 0xa1, 0x01, 0xc0];
  const keyboardDescriptor = [0x05, 0x01, 0x09, 0x06, 0xa1, 0x01, 0xc0];

  void hidraw(
    final String node,
    final List<int> descriptor, {
    final String id = '0003:00005436:00006060',
    final String name = 'Tokyo Keyboard Tokyo60',
  }) {
    final device = Directory('${root.path}/$node/device')
      ..createSync(recursive: true);
    File('${device.path}/uevent').writeAsStringSync(
      'DRIVER=hid-generic\nHID_ID=$id\nHID_NAME=$name\nHID_UNIQ=\n',
    );
    File('${device.path}/report_descriptor').writeAsBytesSync(descriptor);
  }

  QmkVia via() => QmkVia(
    root: root.path,
    open: (final node) {
      if (denied.contains(node)) {
        throw const LightException(LightStatus.noAccess, 'errno 13');
      }
      return keyboards[node]!;
    },
    answer: const Duration(milliseconds: 20),
  );

  setUp(() {
    root = Directory.systemTemp.createTempSync('edna_hidraw');
    keyboards = {'/dev/hidraw8': _FakeKeyboard()};
    denied = {};
    hidraw('hidraw7', keyboardDescriptor);
    hidraw('hidraw8', viaDescriptor);
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('finds the light groups the keyboard answers for', () async {
    final found = await via().devices();
    expect(found.map((final l) => l.id), [
      '5436:6060/backlight',
      '5436:6060/underglow',
    ]);
    expect(found.first.name, 'Tokyo Keyboard Tokyo60');
    expect(found.first.keyboard, '5436:6060');
    expect(found.last.label, 'Underglow');
    expect(found.last.node, '/dev/hidraw8');
    expect(keyboards['/dev/hidraw8']!.set, isEmpty);
  });

  test(
    'lights in HSV, only what changed, the colour kept in the dark',
    () async {
      final v = via();
      final [backlight, underglow] = await v.devices();
      final keyboard = keyboards['/dev/hidraw8']!;
      await v.light(underglow, const DeviceLight.static(0xFFFF0000));
      expect(keyboard.set, ['2 2 1', '2 4 0 255', '2 1 255']);
      keyboard.set.clear();
      await v.light(underglow, const DeviceLight.static(0xFF000000));
      await v.light(underglow, const DeviceLight.static(0xFFFF0000));
      expect(keyboard.set, ['2 1 0', '2 1 255']);
      keyboard.set.clear();
      // Brightness only, without breathing.
      await v.light(backlight, const DeviceLight.static(0xFF800000));
      expect(keyboard.set, ['1 2 0', '1 1 128']);
    },
  );

  test('gives each group its own lighting back, and nothing else', () async {
    final v = via();
    final [backlight, underglow] = await v.devices();
    final keyboard = keyboards['/dev/hidraw8']!;
    await v.release(backlight);
    expect(keyboard.set, isEmpty);
    await v.light(underglow, const DeviceLight.static(0xFFFF8000));
    keyboard.set.clear();
    await v.release(underglow);
    expect(keyboard.set, ['2 4 85 255', '2 1 255', '2 2 3']);
    // Lit again after the release: what it was before, not E.D.N.A.'s.
    await v.light(underglow, const DeviceLight.static(0xFFFF8000));
    keyboard.set.clear();
    await v.close();
    expect(keyboard.set, ['2 4 85 255', '2 1 255', '2 2 3']);
    expect(keyboard.closed, isTrue);
  });

  test('a keyboard unplugged is forgotten, and found again', () async {
    final v = via();
    final [_, underglow] = await v.devices();
    Directory('${root.path}/hidraw8').deleteSync(recursive: true);
    expect(await v.devices(), isEmpty);
    expect(keyboards['/dev/hidraw8']!.closed, isTrue);
    await expectLater(
      v.light(underglow, const DeviceLight.static(0xFFFF0000)),
      throwsA(isA<LightException>()),
    );
    keyboards['/dev/hidraw8'] = _FakeKeyboard();
    hidraw('hidraw8', viaDescriptor);
    expect(await v.devices(), hasLength(2));
  });

  test('without VIA, or an older one, there is nothing to light', () async {
    keyboards['/dev/hidraw8'] = _FakeKeyboard(version: 11);
    expect(await via().devices(), isEmpty);
    keyboards['/dev/hidraw8'] = _FakeKeyboard(answers: false);
    expect(await via().devices(), isEmpty);
    expect(keyboards['/dev/hidraw8']!.closed, isTrue);
  });

  test('tells which keyboard may not be opened', () async {
    denied = {'/dev/hidraw8'};
    await expectLater(
      via().devices(),
      throwsA(
        isA<LightException>()
            .having((final e) => e.status, 'status', LightStatus.noAccess)
            .having((final e) => e.detail, 'detail', '5436:6060'),
      ),
    );
  });

  test('two keyboards of a kind are told apart', () async {
    keyboards['/dev/hidraw9'] = _FakeKeyboard();
    hidraw('hidraw9', viaDescriptor);
    final found = await via().devices();
    expect(found.map((final l) => l.keyboard).toSet(), {
      '5436:6060',
      '5436:6060#2',
    });
  });
}
