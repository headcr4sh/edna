import 'dart:async';
import 'dart:io';

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/dark_mount.dart';
import 'package:edna/input/dark_mount_layout.dart';
import 'package:edna/input/display_keys.dart';
import 'package:edna/input/device_lights.dart'
    show DeviceLights, LightException, LightStatus;
import 'package:edna/input/hid_worker.dart';
import 'package:edna/input/hidraw.dart' show HidPort;
import 'package:edna/input/input_bindings.dart';
import 'package:edna/input/lamp_array.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';
import 'lamp_array_fake.dart';

/// A Dark Mount as the community describes its answers, see
/// doc/bequiet-dark-mount.md.
class _FakeKeyboard implements HidPort {
  _FakeKeyboard({this.active = true});

  final bool active;
  List<int> layout = [0, 0];
  final _partial = <int>[];
  final _out = <List<int>>[];

  /// What each display key does, by its number.
  final bindings = <int, List<int>>{
    for (var i = 0; i < 8; i++) 0x6d + i: [0x6d + i, 0, 7, i],
  };
  final storedReplies = <int, List<int>>{};
  final writes = <List<int>>[];
  bool customBindings = true;
  int? rejectBindingOnce;

  final images = <int, List<int>>{};
  final uploads = <int>[];
  final reads = <(int, int, int)>[];
  final chunks = <(int, int)>[];
  final commands = <(int, int)>[];
  int? rejectImage, shortRead, failReadOnce, rejectChunkOnce;
  int heartbeats = 0;
  bool sessionClosed = false;

  var closed = false;

  void _send(
    final int request,
    final int feature,
    final int command,
    final List<int> data,
  ) => _out.addAll(QLink.frames(9, [0, request, feature, command, ...data]));

  @override
  void write(final List<int> frame) {
    expect(frame, hasLength(64));
    expect(QLink.crc(frame.sublist(0, 62)), frame[62] | frame[63] << 8);
    _partial.addAll(frame.sublist(3, frame[0] + 1));
    if (frame[1] & 0x80 != 0) return;
    final m = [..._partial];
    _partial.clear();
    final (request, feature, command, data) = (m[1], m[2], m[3], m.sublist(4));
    commands.add((feature, command));
    void answer([final List<int> data = const []]) =>
        _send(request, feature, command, data);
    switch ((feature, command)) {
      case (0x01, 0x01):
        sessionClosed = false;
        expect(frame[2], 0);
        answer([0x34, 0x12, 0, 0, 9, active ? 1 : 0, 2]);
      case (0x01, 0x02):
        sessionClosed = true;
        answer();
      case (0x01, 0x03):
        heartbeats++;
        answer();
      case (0x07, 0x01):
        expect(data, isEmpty);
        answer(layout);
      case (0x11, 0x04):
        answer([customBindings ? 1 : 0]);
      case (0x11, 0x05):
        expect(data, [1]);
        customBindings = true;
        answer();

      case (0x11, 0x06):
        if (failReadOnce == data.first) {
          failReadOnce = null;
          throw const LightException(LightStatus.failed, 'errno 22');
        }
        final value = storedReplies[data.first] ?? bindings[data.first];
        if (value == null) {
          _out.addAll(QLink.frames(9, [5, request, feature, command]));
        } else {
          answer(value);
        }
      case (0x11, 0x02):
        writes.add(data);
        if (rejectBindingOnce == data.first) {
          rejectBindingOnce = null;
          _out.addAll(QLink.frames(9, [5, request, feature, command]));
          return;
        }
        bindings[data[0]] = data;
        answer();

      case (0x20, 0x03):
        final payload = ByteData.sublistView(Uint8List.fromList(data));
        final key = payload.getUint16(0, Endian.little);
        final offset = payload.getUint32(2, Endian.little);
        final size = payload.getUint32(6, Endian.little);
        reads.add((key, offset, size));
        expect((offset, size), anyOf((0, 9), (9, 20)));
        final stored = images[key] ?? List.filled(9, 0);
        answer(
          stored.skip(offset).take(key == shortRead ? size - 1 : size).toList(),
        );
      case (0x20, 0x02):
        final key = data[0];
        final offset = data[2] | data[3] << 8 | data[4] << 16 | data[5] << 24;
        if (offset == 0) {
          uploads.add(key);
          expect(data.length - 6, 9);
        }
        if (rejectImage == key || (rejectChunkOnce == key && offset > 9)) {
          rejectChunkOnce = null;
          _out.addAll(QLink.frames(9, [1, request, feature, command]));
          return;
        }
        if (offset == 0) images[key] = [];
        final image = images[key]!;
        chunks.add((offset, data.length - 6));
        expect(offset, image.length);
        expect(data.length - 6, lessThanOrEqualTo(QLink.imageChunk));
        image.addAll(data.sublist(6));
        answer([key, 0]);
      default:
        fail('Unexpected QLink command $feature/$command');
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
  late InputBindings bindings;
  late List<DisplayKeyFunction> rendered;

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
    final file = File('${root.path}/Custom.4.2.binds');
    file.writeAsStringSync('''
      <Root PresetName="Custom" MajorVersion="4" MinorVersion="2">
        <LandingGearToggle><Primary Device="Keyboard" Key="Key_G"/></LandingGearToggle>
        <ToggleCargoScoop><Primary Device="Keyboard" Key="Key_C"/></ToggleCargoScoop>
        <DeployHardpointToggle><Primary Device="Keyboard" Key="Key_U"/></DeployHardpointToggle>
        <ToggleFlightAssist><Primary Device="Keyboard" Key="Key_Z"/></ToggleFlightAssist>
        <ShipSpotLightToggle><Primary Device="Keyboard" Key="Key_L"/></ShipSpotLightToggle>
        <NightVisionToggle><Primary Device="Keyboard" Key="Key_N"/></NightVisionToggle>
        <Supercruise><Primary Device="Keyboard" Key="Key_J"/></Supercruise>
        <OrbitLinesToggle><Primary Device="Keyboard" Key="Key_O"/></OrbitLinesToggle>
        <ExplorationFSSEnter><Primary Device="Keyboard" Key="Key_F"/></ExplorationFSSEnter>
      </Root>
    ''');
    bindings = InputBindings(file: file);
    await bindings.reload();
    rendered = [];
  });
  tearDown(() {
    bindings.dispose();
    root.deleteSync(recursive: true);
  });

  DarkMountKeys keys({
    Completer<void>? waitForRender,
    Duration rescan = const Duration(seconds: 5),
  }) => DarkMountKeys(
    rescan: rescan,
    keepAlive: const Duration(milliseconds: 15),
    root: root.path,
    open: (_) {
      keyboard.closed = false;
      return keyboard;
    },
    render: (final face) async {
      rendered.add(face);
      if (waitForRender != null) await waitForRender.future;
      return Uint8List.fromList([
        0xff,
        0xd8,
        ...List.filled(2296, face.index),
        0xff,
        0xd9,
      ]);
    },
  );

  Future<void> until(final bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(done(), isTrue);
  }

  DeviceLights<LampArrayDevice> connectLights() {
    final dir = Directory('${root.path}/hidraw6/device')
      ..createSync(recursive: true);
    File(
      '${dir.path}/uevent',
    ).writeAsStringSync('HID_ID=0003:0000373F:00000001\n');
    File(
      '${dir.path}/report_descriptor',
    ).writeAsBytesSync(lampArrayDescriptor());
    final device = FakeLampArray(List.filled(201, (x: 0, y: 0, purposes: 2)));
    final lights = DeviceLights(
      backend: LampArray(root: root.path, open: (_) => device),
      accent: () => 0xff112233,
      danger: () => false,
      jumping: () => false,
      changes: EdnaAppSettings(),
    )..configure(enabled: true);
    addTearDown(lights.close);
    return lights;
  }

  test('detects the ISO layout without accessing any display key', () async {
    final lights = connectLights();
    keyboard.layout = [1, 1];
    final dark = keys()..configure(enabled: false, lights: lights);
    addTearDown(dark.close);
    await until(() => dark.layout != null);
    expect(dark.status, DarkMountStatus.off);
    expect(dark.layout, DarkMountLayout.de);
    expect(keyboard.closed, isTrue);
    dark.configure(enabled: false, lights: lights);
    EdnaAppSettings().setDarkMountColour(71, 0x224466);
    await dark.close();
    expect(keyboard.commands.where((c) => c != (QLink.root, QLink.keepAlive)), [
      (QLink.root, QLink.openSession),
      (QLink.keyboard, QLink.getLayout),
      (QLink.root, QLink.closeSession),
    ]);
  });

  test(
    'layout detection releases its session and survives disabling assignments',
    () async {
      final dark = keys()..configure(enabled: true, bindings: bindings);
      addTearDown(dark.close);
      await until(() => dark.status == DarkMountStatus.ready);
      final lights = connectLights();
      dark.configure(enabled: true, lights: lights, bindings: bindings);
      await until(() => dark.layout != null);
      expect(dark.layout, DarkMountLayout.us);
      expect(keyboard.sessionClosed, isTrue);
      dark.configure(enabled: false, lights: lights);
      await until(() => keyboard.closed);
      expect(dark.layout, DarkMountLayout.us);
      expect(keyboard.commands.where((c) => c == (1, 1)), hasLength(2));
      expect(keyboard.commands.where((c) => c == (7, 1)), hasLength(1));
    },
  );

  test(
    'an unavailable layout does not claim another session or touch keys',
    () async {
      keyboard = _FakeKeyboard(active: false);
      final lights = connectLights();
      final dark = keys()..configure(enabled: false, lights: lights);
      addTearDown(dark.close);
      await until(() => keyboard.closed);
      expect(dark.layout, isNull);
      expect(keyboard.commands.every((c) => c.$1 == QLink.root), isTrue);
    },
  );

  test(
    'layout reports distinguish the four variants and reject short replies',
    () {
      expect(DarkMountLayout.fromReport([0, 0]), DarkMountLayout.us);
      expect(DarkMountLayout.fromReport([1, 1]), DarkMountLayout.de);
      expect(DarkMountLayout.fromReport([1, 2]), DarkMountLayout.uk);
      expect(DarkMountLayout.fromReport([1, 3]), DarkMountLayout.fr);
      expect(DarkMountLayout.fromReport([1, 0]), DarkMountLayout.uk);
      expect(DarkMountLayout.fromReport([1, 99]), isNull);
      expect(DarkMountLayout.fromReport([2, 0]), isNull);
      expect(DarkMountLayout.fromReport([0]), isNull);
      expect(DarkMountLayout.fromReport([]), isNull);
      expect(DarkMountLayout.uk.lamps[151]!.legend, r'\');
      expect(DarkMountLayout.fr.lamps[66]!.legend, 'A');
      expect(DarkMountLayout.fr.lamps[102]!.legend, 'W');
    },
  );

  test('frames carry long messages in pieces, each with its CRC', () {
    // CRC-16/MODBUS of "123456789".
    expect(QLink.crc('123456789'.codeUnits), 0x4b37);
    final message = List.generate(130, (i) => i);
    final frames = QLink.frames(9, message);
    expect(frames.map((f) => f[1]), [0x80, 0x81, 0x02]);
    final link = QLink(keyboard, answer: Duration.zero);
    expect(link.take(frames[0]), isNull);
    expect(link.take(frames[1]), isNull);
    expect(link.take(frames[2]), message);
    // A broken report is dropped.
    expect(link.take([...frames[2]]..[10] ^= 1), isNull);
    // A lost middle fragment must never turn into a shorter valid table.
    expect(link.take(frames[0]), isNull);
    expect(link.take(frames[2]), isNull);
  });

  test(
    'programs icons and physical keys without recording or forwarding',
    () async {
      final dark = keys()..configure(enabled: true, bindings: bindings);
      await until(
        () =>
            dark.status == DarkMountStatus.ready && keyboard.images.length == 8,
      );
      expect(keyboard.bindings[0x6d], [0x6d, 0, 1, 0, 10]); // G
      expect(keyboard.bindings[0x74], [0x74, 0, 0]); // Nothing
      expect(keyboard.commands.where((c) => c.$1 == 0x12), isEmpty);
      expect(keyboard.commands, isNot(contains((0x11, 5))));

      // Each picture: its size, 120 by 120, JPEG, then the picture.
      final image = keyboard.images[0x6d]!;
      expect(image.sublist(0, 9), [
        9 + 2300 + 18 & 0xff,
        (9 + 2300 + 18) >> 8,
        0,
        0,
        120,
        0,
        120,
        0,
        3,
      ]);
      expect(image, hasLength(2327));
      // Same marker and big-endian CRC32 as Dark Mount Setup (zlib).
      expect(image.sublist(9, 29), [
        0xff,
        0xd8,
        0xff,
        0xfe,
        0,
        16,
        ...'darkmount'.codeUnits,
        1,
        0x9f,
        0x21,
        0xc2,
        0x76,
      ]);
      expect(keyboard.chunks.take(4), [
        (0, 9),
        (9, 1024),
        (1033, 1024),
        (2057, 270),
      ]);
      expect(keyboard.reads, [
        for (var i = 0; i < 8; i++) (displayKeyId(i), 0, 9),
      ]);
      expect(rendered, DisplayKeyFunction.defaults);

      keyboard.writes.clear();

      // Unrelated changes and reselecting the same action never redraw the keys.
      rendered.clear();
      keyboard.uploads.clear();
      final settings = EdnaAppSettings();
      settings.setDarkMountColour(7, 0x112233);
      settings.setDarkMountKey(0, DisplayKeyFunction.landingGear);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(rendered, isEmpty);
      expect(keyboard.uploads, isEmpty);

      settings.setDarkMountKey(0, DisplayKeyFunction.nightVision);
      await until(() => keyboard.writes.isNotEmpty);
      expect(keyboard.uploads, [0x6d]);
      expect(rendered, [DisplayKeyFunction.nightVision]);
      expect(keyboard.writes, [
        [0x6d, 0, 1, 0, 17],
      ]);

      await dark.close();
      expect(keyboard.closed, isTrue);
      expect(keyboard.sessionClosed, isTrue);
      expect(keyboard.bindings[0x6d], [0x6d, 0, 1, 0, 17]);
      expect(keyboard.commands.where((c) => c.$1 == 0x12), isEmpty);
    },
  );

  test(
    'releases the keyboard after programming and leaves it alone when off',
    () async {
      final dark = keys()..configure(enabled: false);
      final settings = EdnaAppSettings();
      settings.setDarkMountColour(67, 0x112233);
      await dark.close();
      expect(keyboard.commands, isEmpty);

      dark.configure(enabled: true, bindings: bindings);
      await until(() => dark.status == DarkMountStatus.ready);
      await until(() => keyboard.closed);
      expect(keyboard.sessionClosed, isTrue);
      keyboard.commands.clear();
      dark.configure(enabled: false);
      settings.setDarkMountKey(0, DisplayKeyFunction.shipLights);
      await dark.close();
      expect(keyboard.commands, isEmpty);
      expect(keyboard.bindings[0x6d], [0x6d, 0, 1, 0, 10]);

      keyboard.uploads.clear();
      dark.configure(enabled: true, bindings: bindings);
      await until(() => dark.status == DarkMountStatus.ready);
      expect(keyboard.uploads, [0x6d]);
      await dark.close();
      expect(keyboard.bindings[0x6d], [0x6d, 0, 1, 0, 15]);
    },
  );

  test('disabling during rendering skips pending icon transfers', () async {
    final pending = Completer<void>();
    final dark = keys(waitForRender: pending)
      ..configure(enabled: true, bindings: bindings);
    await until(() => rendered.isNotEmpty);
    dark.configure(enabled: false);
    pending.complete();
    await dark.close();
    expect(keyboard.reads, isEmpty);
    expect(keyboard.uploads, isEmpty);
  });

  test('reconnecting only writes assignments changed while away', () async {
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.ready);
    await dark.close();

    keyboard.uploads.clear();
    keyboard.reads.clear();
    keyboard.writes.clear();
    final reopened = keys()..configure(enabled: true, bindings: bindings);
    await until(() => reopened.status == DarkMountStatus.ready);
    expect(keyboard.uploads, isEmpty);
    expect(keyboard.reads, [
      for (var i = 0; i < 8; i++) ...[
        (displayKeyId(i), 0, 9),
        (displayKeyId(i), 9, 20),
      ],
    ]);
    await reopened.close();
    expect(keyboard.writes, isEmpty);

    EdnaAppSettings().setDarkMountKey(4, DisplayKeyFunction.none);
    final changed = keys()..configure(enabled: true, bindings: bindings);
    await until(() => changed.status == DarkMountStatus.ready);
    expect(keyboard.uploads, [displayKeyId(4)]);
    await changed.close();
    expect(keyboard.writes, [
      [displayKeyId(4), 0, 0],
    ]);
  });

  test('rechecks the device even if preferences have not changed', () async {
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.ready);
    await dark.close();
    keyboard.images[0x71]![28] ^= 1; // Same size, different CRC.
    keyboard.images[0x73]![11] = 0xe0; // JPEG without our comment.
    keyboard.uploads.clear();
    final again = keys()..configure(enabled: true, bindings: bindings);
    await until(() => again.status == DarkMountStatus.ready);
    expect(keyboard.uploads, [0x71, 0x73]);
    await again.close();
  });

  test('B3 and B4 are written whenever stored bytes differ', () async {
    final settings = EdnaAppSettings();
    settings.setDarkMountKey(2, DisplayKeyFunction.nightVision);
    settings.setDarkMountKey(3, DisplayKeyFunction.orbitLines);
    // Addresses and lengths from the log, simulated payloads.
    keyboard.storedReplies[111] = [106, 0, 1, 0, 33];
    keyboard.storedReplies[112] = [110, 0, 7, 2];
    keyboard.customBindings = false;
    final dark = keys()..configure(enabled: true, bindings: bindings);
    addTearDown(dark.close);
    await until(() => dark.status == DarkMountStatus.ready);
    expect(keyboard.bindings[111], [111, 0, 1, 0, 17]); // N
    expect(keyboard.bindings[112], [112, 0, 1, 0, 18]); // O
    expect(keyboard.bindings[106], isNull);
    expect(keyboard.bindings[110], [110, 0, 1, 0, 6]); // C
    expect(keyboard.writes.map((w) => w.first), List.generate(8, displayKeyId));
    expect(keyboard.customBindings, isTrue);
    expect(keyboard.commands.where((c) => c == (0x11, 5)), hasLength(1));
    expect(keyboard.commands.where((c) => c == (0x11, 6)), hasLength(8));
    expect(keyboard.commands, isNot(contains((0x11, 1))));
  });

  test('waits for the game preset before changing the keyboard', () async {
    final dark = keys()..configure(enabled: true, bindings: null);
    addTearDown(dark.close);
    await until(() => dark.status == DarkMountStatus.waitingForBindings);
    expect(keyboard.commands, isEmpty);
    dark.configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.ready);
    expect(keyboard.bindings[0x6d], [0x6d, 0, 1, 0, 10]);
  });

  test(
    'game rebinds change only the key code and never upload the icon',
    () async {
      final dark = keys()..configure(enabled: true, bindings: bindings);
      addTearDown(dark.close);
      await until(() => dark.status == DarkMountStatus.ready);
      keyboard.writes.clear();
      keyboard.uploads.clear();
      keyboard.reads.clear();
      final file = bindings.file;
      final xml = file.readAsStringSync();
      file.writeAsStringSync(xml.replaceFirst('Key_G', 'Key_B'));
      await bindings.reload();
      await until(() => keyboard.writes.isNotEmpty);
      expect(keyboard.writes, [
        [109, 0, 1, 0, 5],
      ]);
      file.writeAsStringSync(
        xml.replaceFirst(
          'Device="Keyboard" Key="Key_G"',
          'Device="Mouse" Key="Mouse_2"',
        ),
      );
      await bindings.reload();
      await until(() => keyboard.writes.length == 2);
      expect(keyboard.writes.last, [109, 0, 0]);
      expect(keyboard.uploads, isEmpty);
      expect(keyboard.reads, isEmpty);
    },
  );

  test(
    'modifier-only edits program the shortcut without touching icons',
    () async {
      final dark = keys()..configure(enabled: true, bindings: bindings);
      addTearDown(dark.close);
      await until(() => dark.status == DarkMountStatus.ready);
      expect(keyboard.bindings[115], [115, 0, 1, 0, 13]); // J
      keyboard.writes.clear();
      keyboard.uploads.clear();
      keyboard.reads.clear();
      final file = bindings.file;
      final xml = file.readAsStringSync();
      Future<void> change(List<String> modifiers) async {
        final count = keyboard.writes.length;
        final held = [
          for (final name in modifiers)
            '<Modifier Device="Keyboard" Key="Key_$name"/>',
        ].join();
        file.writeAsStringSync(
          xml.replaceFirst('Key="Key_J"/>', 'Key="Key_J">$held</Primary>'),
        );
        await bindings.reload();
        await until(() => keyboard.writes.length > count && keyboard.closed);
      }

      await change(['LeftShift']);
      await change(['LeftControl', 'RightShift']);
      await change([]);
      expect(keyboard.writes, [
        [115, 0, 1, 0x02, 13],
        [115, 0, 1, 0x21, 13],
        [115, 0, 1, 0, 13],
      ]);
      expect(keyboard.uploads, isEmpty);
      expect(keyboard.reads, isEmpty);
      expect(keyboard.commands.where((c) => c.$1 == 0x12), isEmpty);
    },
  );

  test(
    'a rejected write retries only that key and reports the failure',
    () async {
      keyboard.rejectBindingOnce = 111;
      final dark = keys(rescan: const Duration(milliseconds: 80))
        ..configure(enabled: true, bindings: bindings);
      addTearDown(dark.close);
      await until(() => dark.status == DarkMountStatus.failed);
      expect(dark.detail, 'B3 · status 5 for 17/2');
      expect(keyboard.bindings[112], [112, 0, 1, 0, 29]);
      await until(() => dark.status == DarkMountStatus.ready);
      expect(keyboard.bindings[111], [111, 0, 1, 0, 24]);
      expect(keyboard.writes.map((w) => w.first), [
        ...List.generate(8, displayKeyId),
        111,
      ]);
      expect(keyboard.uploads, hasLength(8));
    },
  );

  test('an I/O failure reconnects without losing later edits', () async {
    keyboard.failReadOnce = 0x6f;
    final dark = keys(rescan: const Duration(milliseconds: 80))
      ..configure(enabled: true, bindings: bindings);
    addTearDown(dark.close);
    await until(() => dark.status == DarkMountStatus.failed);
    expect(dark.detail, 'B3 · errno 22');
    EdnaAppSettings().setDarkMountKey(0, DisplayKeyFunction.fss);
    await until(() => dark.status == DarkMountStatus.ready);
    expect(keyboard.commands.where((c) => c == (1, 1)), hasLength(2));
    expect(keyboard.uploads, [109, 110, 111, 109, 112, 113, 114, 115, 116]);
    expect(keyboard.bindings[0x6d], [109, 0, 1, 0, 9]);
  });

  test(
    'retries an interrupted upload even when the JPEG marker already matches',
    () async {
      keyboard.rejectChunkOnce = 0x6d;
      final dark = keys(rescan: const Duration(milliseconds: 80))
        ..configure(enabled: true, bindings: bindings);
      addTearDown(dark.close);
      await until(() => dark.status == DarkMountStatus.failed);
      expect(keyboard.images[0x6d], hasLength(1033));
      await until(() => dark.status == DarkMountStatus.ready);
      expect(keyboard.images[0x6d], hasLength(2327));
      expect(keyboard.uploads, [
        for (var i = 0; i < 8; i++) displayKeyId(i),
        0x6d,
      ]);
    },
  );

  test('a truncated read never authorises a flash write', () async {
    keyboard.shortRead = displayKeyId(0);
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.failed);
    expect(keyboard.uploads, isNot(contains(displayKeyId(0))));
    expect(keyboard.uploads, hasLength(7));
    await dark.close();
  });

  test(
    'keeps the session alive while a picture is still being prepared',
    () async {
      final pending = Completer<void>();
      final dark = keys(waitForRender: pending)
        ..configure(enabled: true, bindings: bindings);
      await until(() => rendered.isNotEmpty);
      final before = keyboard.heartbeats;
      await until(() => keyboard.heartbeats >= before + 2);
      expect(keyboard.uploads, isEmpty);
      pending.complete();
      await until(() => dark.status == DarkMountStatus.ready);
      await dark.close();
    },
  );

  test('missing or malformed bindings do not block assignment', () async {
    keyboard.bindings.remove(0x6d);
    keyboard.storedReplies[0x6e] = [0x6e, 0];
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.ready);
    await dark.close();
    expect(keyboard.bindings[0x6d], [0x6d, 0, 1, 0, 10]);
    expect(keyboard.bindings[0x6e], [0x6e, 0, 1, 0, 6]);
  });

  test('only acknowledged icons survive an interrupted setup', () async {
    keyboard.rejectImage = displayKeyId(6);
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.failed);
    await dark.close();

    keyboard.uploads.clear();
    keyboard.rejectImage = null;
    final retry = keys()..configure(enabled: true, bindings: bindings);
    await until(() => retry.status == DarkMountStatus.ready);
    expect(keyboard.uploads, [displayKeyId(6)]);
    await retry.close();
  });

  test('waits while another program has the keyboard', () async {
    keyboard = _FakeKeyboard(active: false);
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.otherApp);
    expect(keyboard.bindings[0x6d], [0x6d, 0, 7, 0]);
    expect(keyboard.images, isEmpty);
    dark.configure(enabled: false);
  });

  test('HID worker keeps backend state and forwards errors', () async {
    final worker = HidWorker<List<int>>(() => <int>[]);
    addTearDown(() => worker.close((_) async {}));
    await worker.run<void>((state) async => state.add(42));
    expect(await worker.run((state) async => state.single), 42);
    await expectLater(
      worker.run<void>((_) async {
        throw const LightException(LightStatus.noAccess);
      }),
      throwsA(
        isA<LightException>().having(
          (e) => e.status,
          'status',
          LightStatus.noAccess,
        ),
      ),
    );
  });

  test('real worker sends the handshake off the UI isolate', () async {
    // A regular file accepts the first report but has no keyboard to answer.
    // Both the device list and the node are confined to the test directory.
    final node = File('${root.path}/stub/hidraw5')..createSync(recursive: true);
    final dark = DarkMountKeys(root: root.path, dev: node.parent.path)
      ..configure(enabled: true, bindings: bindings);
    addTearDown(dark.close);
    await until(() => dark.status == DarkMountStatus.failed);
    expect(dark.detail, 'HID device disconnected');
    final report = node.readAsBytesSync();
    expect(report, hasLength(65));
    expect(report.sublist(6, 8), [QLink.root, QLink.openSession]);
  }, skip: !Platform.isLinux);

  test('says when there is no keyboard', () async {
    File(
      '${root.path}/hidraw5/device/uevent',
    ).writeAsStringSync('HID_ID=0003:0000046D:0000C52B\n');
    final dark = keys()..configure(enabled: true, bindings: bindings);
    await until(() => dark.status == DarkMountStatus.notFound);
    dark.configure(enabled: false);
  });
}
