import 'dart:async';

import 'package:edna/input/x52_display.dart' show X52Status;
import 'package:edna/input/x52_mouse.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

const _x = 0x2a, _y = 0x2b;

class _FakeStick implements X52Ministick {
  final controller = StreamController<X52InputEvent>();
  bool closed = false;

  @override
  Stream<X52InputEvent> get events => controller.stream;

  @override
  int get xAxis => _x;

  @override
  int get yAxis => _y;

  @override
  double get centre => 7.5;

  /// The buttons held down, see [pressed].
  Set<int> held = {};

  @override
  Set<int> pressed() => held;

  @override
  void close() => closed = true;

  void axis(final int code, final int value) =>
      controller.add((type: 0x03, code: code, value: value));

  void key(final int code, final int value) =>
      controller.add((type: 0x01, code: code, value: value));
}

class _FakePointer implements X52Pointer {
  int x = 0, y = 0, wheel = 0;
  final List<(int, bool)> buttons = [];

  @override
  void moveBy(final int dx, final int dy) {
    x += dx;
    y += dy;
  }

  @override
  void button(final int code, {required final bool down}) =>
      buttons.add((code, down));

  @override
  void scroll(final int steps) => wheel += steps;

  @override
  void close() {}
}

void main() {
  late _FakeStick stick;
  late _FakePointer pointer;
  X52Mouse mouse({final bool found = true}) => X52Mouse(
    open: () => found
        ? (stick: stick, status: X52Status.ready, detail: '/dev/input/event9')
        : (stick: null, status: X52Status.notFound, detail: null),
    pointer: () => pointer,
  );

  setUp(() {
    stick = _FakeStick();
    pointer = _FakePointer();
  });

  test('the ministick moves the pointer, the further the faster', () {
    fakeAsync((final async) {
      final m = mouse()..configure(enabled: true);
      async.flushMicrotasks();
      expect(m.status, X52Status.ready);
      // Resting a little off the middle moves nothing.
      stick.axis(_x, 8);
      async
        ..flushMicrotasks()
        ..elapse(const Duration(milliseconds: 200));
      expect((pointer.x, pointer.y), (0, 0));
      stick.axis(_x, 11);
      async
        ..flushMicrotasks()
        ..elapse(const Duration(milliseconds: 200));
      final slow = pointer.x;
      expect(slow, greaterThan(0));
      expect(pointer.y, 0);
      stick.axis(_x, 15);
      async.flushMicrotasks();
      final start = pointer.x;
      async.elapse(const Duration(milliseconds: 200));
      expect(pointer.x - start, greaterThan(slow * 2));
      // Up and to the left.
      stick
        ..axis(_x, 0)
        ..axis(_y, 0);
      async.flushMicrotasks();
      final (x, y) = (pointer.x, pointer.y);
      async.elapse(const Duration(milliseconds: 100));
      expect(pointer.x, lessThan(x));
      expect(pointer.y, lessThan(y));
      // Let go: it stops.
      stick
        ..axis(_x, 7)
        ..axis(_y, 8);
      async.flushMicrotasks();
      final rest = (pointer.x, pointer.y);
      async.elapse(const Duration(milliseconds: 200));
      expect((pointer.x, pointer.y), rest);
      m.configure(enabled: false);
      expect(stick.closed, isTrue);
      expect(m.status, X52Status.off);
    });
  });

  test('its mouse buttons click and its wheel scrolls', () {
    fakeAsync((final async) {
      mouse().configure(enabled: true);
      stick
        ..key(0x12f, 1)
        ..key(0x12f, 2) // repeat
        ..key(0x12f, 0)
        ..key(0x2c2, 1)
        ..key(0x2c2, 0)
        ..key(0x2c1, 1)
        ..key(0x2c1, 0)
        ..key(0x2c0, 1)
        ..key(0x2c0, 1)
        ..key(0x120, 1); // the trigger is no mouse button
      async.flushMicrotasks();
      expect(pointer.buttons, [
        (0x110, true),
        (0x110, false),
        (0x111, true),
        (0x111, false),
      ]);
      expect(pointer.wheel, -1);
    });
  });

  test('looks for the stick again until it is plugged in', () {
    fakeAsync((final async) {
      var found = false;
      final m = X52Mouse(
        open: () => found
            ? (stick: stick, status: X52Status.ready, detail: null)
            : (stick: null, status: X52Status.notFound, detail: null),
        pointer: () => pointer,
        retry: const Duration(seconds: 1),
      )..configure(enabled: true);
      expect(m.status, X52Status.notFound);
      found = true;
      async.elapse(const Duration(seconds: 1));
      expect(m.status, X52Status.ready);
      // Unplugged: the events end.
      unawaited(stick.controller.close());
      async.flushMicrotasks();
      expect(m.status, X52Status.notFound);
      stick = _FakeStick();
      async.elapse(const Duration(seconds: 1));
      expect(m.status, X52Status.ready);
      m.configure(enabled: false);
    });
  });

  test('without a virtual mouse it says so and leaves the stick', () {
    final m = X52Mouse(
      open: () => (stick: stick, status: X52Status.ready, detail: null),
      pointer: () => throw StateError('no /dev/uinput'),
    )..configure(enabled: true);
    expect(m.status, X52Status.noAccess);
    expect(m.detail, contains('uinput'));
    expect(stick.closed, isTrue);
    m.configure(enabled: false);
  });
}
