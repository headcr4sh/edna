import 'dart:io';

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/dark_mount.dart';
import 'package:edna/input/display_keys.dart';
import 'package:edna/input/game_action.dart';
import 'package:edna/input/hidraw.dart' show HidPort;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';

/// A Dark Mount as the community describes its answers, see
/// doc/bequiet-dark-mount.md.
class _FakeKeyboard implements HidPort {
  _FakeKeyboard({this.active = true});

  final bool active;
  final _partial = <int>[];
  final _out = <List<int>>[];

  /// What each display key does, by its number.
  final bindings = <int, List<int>>{
    for (var i = 0; i < 8; i++) 0x6d + i: [0x6d + i, 0, 7, i],
  };
  final images = <int, List<int>>{};
  var recording = false;
  var closed = false;

  void _send(
    final int request,
    final int feature,
    final int command,
    final List<int> data,
  ) => _out.addAll(QLink.frames(9, [0, request, feature, command, ...data]));

  /// The display key [key] pressed.
  void press(final int key) => _send(0, 0x11, 0x02, [key, 0, 1, 0]);

  @override
  void write(final List<int> frame) {
    expect(frame, hasLength(64));
    expect(QLink.crc(frame.sublist(0, 62)), frame[62] | frame[63] << 8);
    _partial.addAll(frame.sublist(3, frame[0] + 1));
    if (frame[1] & 0x80 != 0) return;
    final m = [..._partial];
    _partial.clear();
    final (request, feature, command, data) = (m[1], m[2], m[3], m.sublist(4));
    void answer([final List<int> data = const []]) =>
        _send(request, feature, command, data);
    switch ((feature, command)) {
      case (0x01, 0x01):
        expect(frame[2], 0);
        answer([0x34, 0x12, 0, 0, 9, active ? 1 : 0, 2]);
      case (0x01, 0x06):
        answer([active ? 9 : 3, 2, 1]);
      case (0x20, 0x01):
        answer([1, 2]);
      case (0x11, 0x06):
        answer(bindings[data[0]]!);
      case (0x11, 0x02):
        bindings[data[0]] = data;
        answer();
      case (0x12, 0x09):
        recording = true;
        answer();
      case (0x12, 0x0a):
        recording = false;
        answer();
      case (0x20, 0x02):
        final key = data[0];
        final offset = data[2] | data[3] << 8 | data[4] << 16 | data[5] << 24;
        final image = images[key] ??= [];
        expect(offset, image.length);
        expect(data.length - 6, lessThanOrEqualTo(QLink.imageChunk));
        image.addAll(data.sublist(6));
        answer([key, 0]);
      default:
        answer();
    }
  }

  @override
  List<int>? read() => _out.isEmpty ? null : _out.removeAt(0);

  @override
  void setFeature(final List<int> report) {}

  @override
  List<int> getFeature(final int id, final int length) => const [];

  @override
  void close() => closed = true;
}

void main() {
  late Directory root;
  late _FakeKeyboard keyboard;
  late List<GameAction> triggered;
  late ChangeNotifier changes;
  late List<DisplayKeyFace> rendered;

  setUp(() async {
    mockPreferences({'app.locale': 'en'});
    await EdnaAppSettings().initialize();
    root = Directory.systemTemp.createTempSync('darkmount');
    final dir = Directory('${root.path}/hidraw5/device')
      ..createSync(recursive: true);
    File('${dir.path}/uevent').writeAsStringSync(
      'HID_ID=0003:0000373F:00000001\nHID_NAME=be quiet! Dark Mount\n',
    );
    File('${dir.path}/report_descriptor').writeAsBytesSync(const [
      0x06, 0x00, 0xff, 0x09, 0x01, 0xa1, 0x01, 0xc0, //
    ]);
    keyboard = _FakeKeyboard();
    triggered = [];
    changes = ChangeNotifier();
    rendered = [];
  });
  tearDown(() => root.deleteSync(recursive: true));

  DarkMountKeys keys({final bool landingGearDown = true}) => DarkMountKeys(
    root: root.path,
    open: (_) => keyboard,
    render: (final face) async {
      rendered.add(face);
      // A picture of a little more than one piece.
      return Uint8List.fromList(List.filled(300, face.function.index));
    },
    status: () => Status.fromJson({
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'event': 'Status',
      'Flags': landingGearDown ? 4 : 0,
    }),
    accent: () => 0xFFFF8000,
    danger: () => 0xFFFF0000,
    trigger: triggered.add,
    changes: changes,
    pollEvery: const Duration(milliseconds: 1),
    settle: const Duration(milliseconds: 1),
  );

  Future<void> until(final bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(done(), isTrue);
  }

  test('frames carry long messages in pieces, each with its CRC', () {
    // CRC-16/MODBUS of "123456789".
    expect(QLink.crc('123456789'.codeUnits), 0x4b37);
    final message = List.generate(130, (i) => i);
    final frames = QLink.frames(9, message);
    expect(frames.map((f) => f[1]), [0x80, 0x81, 0x02]);
    final link = QLink(keyboard, answer: Duration.zero, onNotice: (_, _, _) {});
    expect(link.take(frames[0]), isNull);
    expect(link.take(frames[1]), isNull);
    expect(link.take(frames[2]), message);
    // A broken report is dropped.
    expect(link.take([...frames[2]]..[10] ^= 1), isNull);
  });

  test('takes the keys, shows the ship and triggers what is pressed', () async {
    final dark = keys()..configure(enabled: true);
    await until(
      () => dark.status == DarkMountStatus.ready && keyboard.images.length == 8,
    );
    // The bindings before are kept, the keys disabled.
    expect(EdnaAppSettings().darkMountBindings['109'], [0x6d, 0, 7, 0]);
    expect(keyboard.bindings[0x6d], [0x6d, 0, 0, 0]);
    expect(keyboard.recording, isTrue);
    // Each picture: its size, 120 by 120, JPEG, then the picture.
    final image = keyboard.images[0x6d]!;
    expect(image.sublist(0, 9), [
      9 + 300 & 0xff,
      (9 + 300) >> 8,
      0,
      0,
      120,
      0,
      120,
      0,
      3,
    ]);
    expect(image, hasLength(309));
    expect(rendered.first.function, DisplayKeyFunction.landingGear);
    expect(rendered.first.state, isTrue);

    // The first key: the landing gear.
    keyboard.press(0x6d);
    await until(() => triggered.isNotEmpty);
    expect(triggered, [GameAction.landingGear]);
    // Mass lock (the eighth) has no action.
    keyboard.press(0x74);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(triggered, [GameAction.landingGear]);

    // Nothing changed: no picture sent again.
    rendered.clear();
    changes.notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(rendered, isEmpty);

    dark.configure(enabled: false);
    await until(() => keyboard.closed);
    expect(keyboard.bindings[0x6d], [0x6d, 0, 7, 0]);
    expect(keyboard.recording, isFalse);
    expect(EdnaAppSettings().darkMountBindings, isEmpty);
  });

  test('waits while another program has the keyboard', () async {
    keyboard = _FakeKeyboard(active: false);
    final dark = keys()..configure(enabled: true);
    await until(() => dark.status == DarkMountStatus.otherApp);
    expect(keyboard.bindings[0x6d], [0x6d, 0, 7, 0]);
    expect(keyboard.images, isEmpty);
    dark.configure(enabled: false);
  });

  test('says when there is no keyboard', () async {
    File(
      '${root.path}/hidraw5/device/uevent',
    ).writeAsStringSync('HID_ID=0003:0000046D:0000C52B\n');
    final dark = keys()..configure(enabled: true);
    await until(() => dark.status == DarkMountStatus.notFound);
    dark.configure(enabled: false);
  });
}
