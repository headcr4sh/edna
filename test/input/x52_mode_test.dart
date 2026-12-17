import 'dart:async';

import 'package:edna/input/x52_display.dart' show X52Mode, X52Status;
import 'package:edna/input/x52_mode.dart';
import 'package:edna/input/x52_mouse.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStick implements X52Ministick {
  _FakeStick(this.held);

  final Set<int> held;
  final controller = StreamController<X52InputEvent>();

  @override
  Stream<X52InputEvent> get events => controller.stream;

  @override
  int get xAxis => 0x2a;

  @override
  int get yAxis => 0x2b;

  @override
  double get centre => 7.5;

  @override
  Set<int> pressed() => held;

  @override
  void close() {}

  void key(final int code, final int value) =>
      controller.add((type: 0x01, code: code, value: value));
}

void main() {
  test('follows the mode selector, from the mode held at the start', () {
    fakeAsync((final async) {
      final sticks = [
        _FakeStick({0x120, X52Mode.two.code}),
        _FakeStick({X52Mode.one.code}),
      ];
      final selector = X52ModeSelector(
        open: () => (
          stick: sticks.isEmpty ? null : sticks.removeAt(0),
          status: X52Status.ready,
          detail: null,
        ),
        retry: const Duration(seconds: 1),
      )..configure(enabled: true);
      expect(selector.mode, X52Mode.two);
      // Let go: not known; the next stick is held in mode 1.
      selector.configure(enabled: false);
      expect(selector.mode, isNull);
      selector.configure(enabled: true);
      expect(selector.mode, X52Mode.one);
      selector.configure(enabled: false);
    });
  });

  test('a mode is selected when its button goes down', () {
    fakeAsync((final async) {
      final stick = _FakeStick({X52Mode.one.code});
      var opens = 0;
      final selector = X52ModeSelector(
        open: () {
          opens++;
          return (
            stick: opens == 1 ? stick : null,
            status: X52Status.ready,
            detail: null,
          );
        },
        retry: const Duration(seconds: 1),
      )..configure(enabled: true);
      stick
        ..key(X52Mode.one.code, 0)
        ..key(X52Mode.three.code, 1)
        ..key(0x121, 1);
      async.flushMicrotasks();
      expect(selector.mode, X52Mode.three);
      // Unplugged: not known, and looked for again.
      unawaited(stick.controller.close());
      async.flushMicrotasks();
      expect(selector.mode, isNull);
      async.elapse(const Duration(seconds: 1));
      expect(opens, 2);
      selector.configure(enabled: false);
    });
  });

  test('tells whether the pinkie switch is held', () {
    fakeAsync((final async) {
      final stick = _FakeStick({X52ModeSelector.pinkieCode});
      final selector = X52ModeSelector(
        open: () => (stick: stick, status: X52Status.ready, detail: null),
      )..configure(enabled: true);
      expect(selector.pinkie, isTrue, reason: 'held at the start');
      stick.key(X52ModeSelector.pinkieCode, 0);
      async.flushMicrotasks();
      expect(selector.pinkie, isFalse);
      stick.key(X52ModeSelector.pinkieCode, 1);
      async.flushMicrotasks();
      expect(selector.pinkie, isTrue);
      selector.configure(enabled: false);
      expect(selector.pinkie, isFalse, reason: 'let go');
    });
  });

  test('follows the wheel as an X52 Pro reports it, bounce and all', () {
    fakeAsync((final async) {
      final stick = _FakeStick({});
      final selector = X52ModeSelector(
        open: () => (stick: stick, status: X52Status.ready, detail: null),
      )..configure(enabled: true);
      expect(selector.mode, isNull, reason: 'no report since plugged in');
      final seen = <X52Mode?>[];
      selector.addListener(() => seen.add(selector.mode));
      // Recorded on an X52 Pro: 3 to 2, 2 to 1, 1 to 2 (bouncing), 2 to 3.
      for (final (code, value) in [
        (0x2cd, 0), (0x2cc, 1), //
        (0x2cc, 0), (0x2cb, 1), //
        (0x2cb, 0), (0x2cc, 1), (0x2cc, 0), (0x2cc, 1), //
        (0x2cc, 0), (0x2cd, 1),
      ]) {
        stick.key(code, value);
      }
      async.flushMicrotasks();
      expect(seen, [X52Mode.two, X52Mode.one, X52Mode.two, X52Mode.three]);
      selector.configure(enabled: false);
    });
  });
}
