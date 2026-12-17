import 'package:edna/input/device_lights.dart';
import 'package:edna/input/razer_chroma.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Devices as given; lights recorded as `<id> <colour>`, `~` for breathing.
class _FakeBackend implements LightBackend<RazerDevice> {
  _FakeBackend(this.found, {this.breathes = true});

  List<RazerDevice>? found;
  final lit = <String>[];
  final refuse = <String, LightException>{};
  var closed = 0;
  LightException? scanRefused;

  @override
  final bool breathes;

  @override
  bool get restoresOnClose => !breathes;

  @override
  Future<List<RazerDevice>?> devices() async {
    if (scanRefused case final e?) throw e;
    return found;
  }

  @override
  Future<void> light(final RazerDevice device, final DeviceLight light) async {
    if (refuse[device.id] case final e?) throw e;
    lit.add(
      light.phase != null
          ? '${device.id} ${_hex(light.colour)}@${light.phase}'
          : light.breathes
          ? '${device.id} ~${_hex(light.colour)}~${_hex(light.second!)}'
          : '${device.id} ${_hex(light.colour)}',
    );
  }

  @override
  Future<void> release(final RazerDevice device) async =>
      lit.add('${device.id} released');

  @override
  Future<void> close() async => closed++;
}

String _hex(final int c) => (c & 0xffffff).toRadixString(16).padLeft(6, '0');

const _mouse = RazerDevice(id: 'PM1', name: 'Razer Mouse');
const _dock = RazerDevice(id: 'DK1', name: 'Razer Dock');

void main() {
  late _FakeBackend backend;
  late bool danger, jumping;
  late Set<String> off;
  late ChangeNotifier changes;

  DeviceLights<RazerDevice> chroma() => DeviceLights(
    backend: backend,
    accent: () => 0xFFFF8000,
    danger: () => danger,
    jumping: () => jumping,
    off: () => off,
    changes: changes,
  );

  setUp(() {
    backend = _FakeBackend([_dock, _mouse]);
    danger = jumping = false;
    off = {};
    changes = ChangeNotifier();
  });

  // Not on Linux or Windows, the controller only says so.
  setUpAll(() => debugDefaultTargetPlatformOverride = TargetPlatform.linux);
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  final (a, b) = DeviceLights.jumpColours;

  test('lights every device in the HUD colour, once', () {
    fakeAsync((final async) {
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      expect(c.status, LightStatus.ready);
      expect(backend.lit, ['DK1 ff8000', 'PM1 ff8000']);
      backend.lit.clear();
      changes.notifyListeners();
      async.elapse(const Duration(seconds: 5));
      expect(backend.lit, isEmpty);
      c.configure(enabled: false);
    });
  });

  test('breathes in hyperspace where the devices can', () {
    fakeAsync((final async) {
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      backend.lit.clear();
      jumping = true;
      changes.notifyListeners();
      async.flushMicrotasks();
      expect(backend.lit, [
        'DK1 ~${_hex(a)}~${_hex(b)}',
        'PM1 ~${_hex(a)}~${_hex(b)}',
      ]);
      c.configure(enabled: false);
      async.flushMicrotasks();
      // Their own lighting cannot come back: the HUD colour stays.
      expect(backend.lit.skip(2), ['DK1 ff8000', 'PM1 ff8000']);
      expect(backend.closed, 1);
    });
  });

  test('lets them breathe where they cannot by themselves', () {
    fakeAsync((final async) {
      backend = _FakeBackend([_dock], breathes: false);
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      backend.lit.clear();
      jumping = true;
      changes.notifyListeners();
      async.elapse(const Duration(seconds: 8));
      final colours = backend.lit.map((final l) => l.split(' ').last).toSet();
      // In and out of both colours, dark in between.
      expect(colours, containsAll(['000000', _hex(a), _hex(b)]));
      expect(backend.lit.length, inInclusiveRange(30, 81));
      backend.lit.clear();
      jumping = false;
      changes.notifyListeners();
      async.elapse(const Duration(seconds: 1));
      expect(backend.lit, ['DK1 ff8000']);
      // Synapse lights them as before: nothing written on the way out.
      backend.lit.clear();
      c.configure(enabled: false);
      async.flushMicrotasks();
      expect(backend.lit, isEmpty);
      expect(backend.closed, 1);
    });
  });

  test('flashes red in danger, then calms down', () {
    fakeAsync((final async) {
      backend.found = [_dock];
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      backend.lit.clear();
      danger = true;
      changes.notifyListeners();
      async.elapse(const Duration(milliseconds: 1100));
      expect(backend.lit, ['DK1 ff0000', 'DK1 000000', 'DK1 ff0000']);
      backend.lit.clear();
      danger = false;
      async.elapse(const Duration(milliseconds: 500));
      expect(backend.lit, ['DK1 ff8000']);
      c.configure(enabled: false);
    });
  });

  test('with an edge, the light runs around it in danger instead', () {
    fakeAsync((final async) {
      backend.found = [_dock];
      final c = DeviceLights(
        backend: backend,
        accent: () => 0xFFFF8000,
        danger: () => danger,
        jumping: () => jumping,
        changes: changes,
        alarm: true,
        alarmFrame: const Duration(milliseconds: 250),
        alarmLap: const Duration(seconds: 1),
      )..configure(enabled: true);
      async.flushMicrotasks();
      backend.lit.clear();
      danger = true;
      changes.notifyListeners();
      async.elapse(const Duration(milliseconds: 1100));
      // The keys keep the HUD colour; once around, then again.
      expect(backend.lit, [
        'DK1 ff8000@0.0',
        'DK1 ff8000@0.25',
        'DK1 ff8000@0.5',
        'DK1 ff8000@0.75',
        'DK1 ff8000@0.0',
      ]);
      backend.lit.clear();
      danger = false;
      async.elapse(const Duration(milliseconds: 300));
      expect(backend.lit, ['DK1 ff8000']);
      c.configure(enabled: false);
    });
  });

  test('leaves devices turned off alone', () {
    fakeAsync((final async) {
      off = {'PM1'};
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      expect(backend.lit, ['DK1 ff8000']);
      expect(c.devices.map((final d) => d.id), ['DK1', 'PM1']);
      off = {};
      changes.notifyListeners();
      async.flushMicrotasks();
      expect(backend.lit.last, 'PM1 ff8000');
      c.configure(enabled: false);
    });
  });

  test('gives a device turned off its own lighting back', () {
    fakeAsync((final async) {
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      off = {'PM1'};
      changes.notifyListeners();
      async.flushMicrotasks();
      expect(backend.lit.last, 'PM1 released');
      backend.lit.clear();
      changes.notifyListeners();
      async.flushMicrotasks();
      expect(backend.lit, isEmpty);
      c.configure(enabled: false);
    });
  });

  test('tells why the devices cannot be asked, until they can', () {
    fakeAsync((final async) {
      backend.scanRefused = const LightException(
        LightStatus.noAccess,
        '5436:6060',
      );
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      expect(c.status, LightStatus.noAccess);
      expect(c.detail, '5436:6060');
      expect(c.devices, isEmpty);
      backend.scanRefused = null;
      async.elapse(const Duration(seconds: 5));
      expect(c.status, LightStatus.ready);
      expect(backend.lit, ['DK1 ff8000', 'PM1 ff8000']);
      c.configure(enabled: false);
    });
  });

  test('tells of missing access, of no driver and of no devices', () {
    fakeAsync((final async) {
      backend.refuse['DK1'] = const LightException(LightStatus.noAccess);
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      expect(c.status, LightStatus.noAccess);
      backend.found = const [];
      async.elapse(const Duration(seconds: 5));
      expect(c.status, LightStatus.notFound);
      backend.found = null;
      async.elapse(const Duration(seconds: 5));
      expect(c.status, LightStatus.noDriver);
      c.configure(enabled: false);
      expect(c.status, LightStatus.off);
    });
  });

  test('a device plugged in is lit as the others', () {
    fakeAsync((final async) {
      backend.found = [_dock];
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      jumping = true;
      changes.notifyListeners();
      async.flushMicrotasks();
      backend.found = [_dock, _mouse];
      backend.lit.clear();
      async.elapse(const Duration(seconds: 5));
      expect(backend.lit, ['PM1 ~${_hex(a)}~${_hex(b)}']);
      c.configure(enabled: false);
    });
  });

  test('kinds of devices are named in the preferences', () {
    expect(RazerDevice.ofKind(RazerKind.mousepad).label, 'Mouse mats');
    expect(RazerDevice.ofKind(RazerKind.mousepad).id, 'mousepad');
    expect(_mouse.label, 'Razer Mouse');
  });
}
