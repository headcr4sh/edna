import 'dart:async';

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/x52_display.dart' show X52Mode, X52Status;
import 'package:edna/input/x52_mode.dart';
import 'package:edna/input/x52_mouse.dart';
import 'package:edna/input/x52_wheels.dart';
import 'package:edna/pilot_activity.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';

class _FakeStick implements X52Ministick {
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
  Set<int> pressed() => {X52Mode.two.code};

  @override
  void close() {}
}

void main() {
  final settings = EdnaAppSettings();

  setUp(() async {
    mockPreferences({'window.gameOverlay': true});
    await settings.initialize();
    settings
      ..setX52ActivityWheel(X52Mode.two, true)
      ..setX52OverlayWheel(X52Mode.two, true)
      ..gameOverlay = true
      ..previewOverlayAppearance(backgroundOpacity: 75);
  });

  /// Runs [body] with [press], which presses and releases a button, and the
  /// notices shown.
  void run(
    final void Function(
      FakeAsync async,
      void Function(int code) press,
      List<List<String>> notices,
    )
    body,
  ) => fakeAsync((final async) {
    final stick = _FakeStick();
    final selector = X52ModeSelector(
      open: () => (stick: stick, status: X52Status.ready, detail: null),
    )..configure(enabled: true);
    final notices = <List<String>>[];
    final wheels = X52Wheels(
      selector: selector,
      notice: (final lines, {time = const Duration(seconds: 3)}) {
        notices.add([...lines, '${time.inSeconds} s']);
      },
    )..configure(enabled: true);
    body(async, (final code) {
      for (final value in [1, 0]) {
        stick.controller.add((type: 0x01, code: code, value: value));
      }
      async.flushMicrotasks();
    }, notices);
    wheels.configure(enabled: false);
    selector.configure(enabled: false);
    expect(async.pendingTimers, isEmpty);
  });

  int opacity() => settings.overlayAppearance.value.backgroundOpacity;

  test('quick notches are counted, and switch the activity once', () {
    run((final async, final press, final notices) {
      final seen = <PilotActivity>{settings.pilotActivity};
      void note() => seen.add(settings.pilotActivity);
      settings.addListener(note);
      for (var i = 0; i < 3; i++) {
        press(X52Wheels.leftDown);
        async.elapse(const Duration(milliseconds: 400));
      }
      expect(settings.pilotActivity, PilotActivity.cruising);
      expect(notices, isEmpty);
      async.elapse(const Duration(milliseconds: 100));
      settings.removeListener(note);
      expect(settings.pilotActivity, PilotActivity.colonisation);
      expect(seen, {PilotActivity.cruising, PilotActivity.colonisation});
      expect(notices, [
        ['ACTIVITY', '> COLONISATION', '', '3 s'],
      ]);

      // Counted anew, and round after the last.
      for (var i = 0; i < 5; i++) {
        press(X52Wheels.leftDown);
      }
      async.elapse(const Duration(seconds: 1));
      expect(settings.pilotActivity, PilotActivity.trading);

      // Back, and round before the first; one too many is taken back.
      for (var i = 0; i < 3; i++) {
        press(X52Wheels.leftUp);
      }
      press(X52Wheels.leftDown);
      async.elapse(const Duration(seconds: 1));
      expect(settings.pilotActivity, PilotActivity.powerplay);

      // The click is the stick's own: Function.
      press(0x2cf);
      async.elapse(const Duration(seconds: 1));
      expect(settings.pilotActivity, PilotActivity.powerplay);
      expect(notices, hasLength(3));
    });
  });

  test(
    'the opacity of the overlay stays in bounds, the click is its debug view',
    () {
      run((final async, final press, final notices) {
        for (var i = 0; i < 6; i++) {
          press(X52Wheels.rightUp);
        }
        expect(opacity(), 100);
        expect(notices.first, ['HUD OPACITY', '> INCREASED', '> 80%', '2 s']);
        expect(notices.last, ['HUD OPACITY', '> AT MAXIMUM', '> 100%', '2 s']);
        press(X52Wheels.rightDown);
        expect(opacity(), 95);
        expect(notices.last, ['HUD OPACITY', '> DECREASED', '> 95%', '2 s']);
        for (var i = 0; i < 20; i++) {
          press(X52Wheels.rightDown);
        }
        expect(opacity(), 30);
        expect(notices.last, ['HUD OPACITY', '> AT MINIMUM', '> 30%', '2 s']);
        async.elapse(const Duration(seconds: 1));

        // The slider stops anywhere, the wheel at the very end all the same.
        settings.previewOverlayAppearance(backgroundOpacity: 98);
        press(X52Wheels.rightUp);
        expect(opacity(), 100);

        expect(settings.gameOverlayDebug, isFalse);
        press(X52Wheels.rightClick);
        expect(settings.gameOverlayDebug, isTrue);
        press(X52Wheels.rightClick);
        expect(settings.gameOverlayDebug, isFalse);
        expect(settings.gameOverlay, isTrue);

        // Without the overlay, the wheel does nothing.
        settings.gameOverlay = false;
        async.flushMicrotasks();
        notices.clear();
        press(X52Wheels.rightDown);
        expect(opacity(), 100, reason: 'nobody sees it');
        expect(notices, isEmpty);
        press(X52Wheels.rightClick);
        expect(settings.gameOverlayDebug, isFalse);
        expect(settings.gameOverlay, isFalse);
      });
    },
  );

  test('turning the wheel while pressing it changes nothing', () {
    fakeAsync((final async) {
      final stick = _FakeStick();
      final selector = X52ModeSelector(
        open: () => (stick: stick, status: X52Status.ready, detail: null),
      )..configure(enabled: true);
      final wheels = X52Wheels(
        selector: selector,
        notice: (_, {time = Duration.zero}) {},
      )..configure(enabled: true);
      void key(final int code, final int value) {
        stick.controller.add((type: 0x01, code: code, value: value));
        async.flushMicrotasks();
      }

      key(X52Wheels.rightClick, 1);
      key(X52Wheels.rightDown, 1);
      key(X52Wheels.rightDown, 0);
      expect(opacity(), 75);
      key(X52Wheels.rightClick, 0);
      key(X52Wheels.rightDown, 1);
      expect(opacity(), 70);
      wheels.configure(enabled: false);
      selector.configure(enabled: false);
    });
  });

  test('the opacity is kept once the wheel rests', () async {
    run((final async, final press, _) {
      press(X52Wheels.rightDown);
      async.elapse(const Duration(seconds: 1));
    });
    settings.previewOverlayAppearance(backgroundOpacity: 40);
    await settings.initialize();
    expect(opacity(), 70);
  });

  test('nothing where the player did not turn it on', () {
    settings
      ..setX52ActivityWheel(X52Mode.two, false)
      ..setX52OverlayWheel(X52Mode.two, false)
      ..setX52ActivityWheel(X52Mode.one, true)
      ..setX52OverlayWheel(X52Mode.one, true);
    run((final async, final press, final notices) {
      press(X52Wheels.leftDown);
      press(X52Wheels.rightDown);
      press(X52Wheels.rightClick);
      async.elapse(const Duration(seconds: 1));
      expect(settings.pilotActivity, PilotActivity.cruising);
      expect(settings.gameOverlayDebug, isFalse);
      expect(opacity(), 75);
      expect(notices, isEmpty);
    });
  });
}
