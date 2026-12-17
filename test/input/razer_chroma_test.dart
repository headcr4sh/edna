import 'package:edna/input/razer_chroma.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Devices as given; lights recorded as `<id> <colour>`, `~` for breathing.
class _FakeBackend implements RazerBackend {
  _FakeBackend(this.found, {this.breathes = true});

  List<RazerDevice>? found;
  final lit = <String>[];
  final refuse = <String, RazerException>{};
  var closed = 0;

  @override
  final bool breathes;

  @override
  bool get restoresOnClose => !breathes;

  @override
  Future<List<RazerDevice>?> devices() async => found;

  @override
  Future<void> light(final RazerDevice device, final RazerLight light) async {
    if (refuse[device.id] case final e?) throw e;
    lit.add(
      light.breathes
          ? '${device.id} ~${_hex(light.colour)}~${_hex(light.second!)}'
          : '${device.id} ${_hex(light.colour)}',
    );
  }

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

  RazerChroma chroma() => RazerChroma(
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

  final (a, b) = RazerChroma.jumpColours;

  test('lights every device in the HUD colour, once', () {
    fakeAsync((final async) {
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      expect(c.status, RazerStatus.ready);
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

  test('tells of missing access, of no driver and of no devices', () {
    fakeAsync((final async) {
      backend.refuse['DK1'] = const RazerException(RazerStatus.noAccess);
      final c = chroma()..configure(enabled: true);
      async.flushMicrotasks();
      expect(c.status, RazerStatus.noAccess);
      backend.found = const [];
      async.elapse(const Duration(seconds: 5));
      expect(c.status, RazerStatus.notFound);
      backend.found = null;
      async.elapse(const Duration(seconds: 5));
      expect(c.status, RazerStatus.noDriver);
      c.configure(enabled: false);
      expect(c.status, RazerStatus.off);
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
