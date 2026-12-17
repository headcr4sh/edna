import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart';

import 'x52_display.dart' show X52Status;
import 'x52_usb_stub.dart' if (dart.library.ffi) 'x52_usb_native.dart' as usb;

/// An event of the stick, as the kernel reports it (`struct input_event`).
typedef X52InputEvent = ({int type, int code, int value});

/// What mouse mode reads: the events of the X52 Pro, and which of its axes
/// are the ministick.
abstract interface class X52Ministick {
  Stream<X52InputEvent> get events;

  /// The codes of the axes of the ministick (`ABS_*`).
  int get xAxis;
  int get yAxis;

  /// The middle of their range, where the ministick rests.
  double get centre;

  /// The codes of the buttons held down now (`BTN_*`).
  Set<int> pressed();

  void close();
}

/// Where mouse mode moves the pointer: E.D.N.A.'s virtual mouse.
abstract interface class X52Pointer {
  void moveBy(final int dx, final int dy);

  /// Presses ([down]) or releases the mouse button [code] (`BTN_LEFT`,
  /// `BTN_RIGHT`).
  void button(final int code, {required final bool down});

  /// Turns the wheel: up if [steps] is positive.
  void scroll(final int steps);

  void close();
}

typedef X52MinistickOpen =
    ({X52Ministick? stick, X52Status status, String? detail}) Function();

/// The ministick of the X52 Pro as a mouse, as the X52 Pro's driver on
/// Windows and libx52's daemon on Linux make it: it moves the pointer, the
/// faster the further it is pushed; its mouse buttons click, and its wheel
/// scrolls. The game sees the ministick as before.
///
/// On Linux only: the stick is read through evdev (`/dev/input`), and the
/// pointer moved by E.D.N.A.'s virtual mouse (uinput, see `input_linux.dart`).
class X52Mouse extends ChangeNotifier {
  X52Mouse({
    final X52MinistickOpen? open,
    final X52Pointer Function()? pointer,
    this.retry = const Duration(seconds: 5),
    this.tick = const Duration(milliseconds: 10),
  }) : _open = open ?? usb.openX52Ministick,
       _pointer = pointer ?? usb.x52Pointer;

  /// The one which moves the pointer.
  static X52Mouse get instance => _instance;
  static X52Mouse _instance = X52Mouse();

  /// Tests may set another.
  @visibleForTesting
  static set instance(final X52Mouse mouse) => _instance = mouse;

  // The buttons of the X52 Pro which are the mouse's, as the kernel numbers
  // its buttons 15 to 18 in libx52's controller map: BTN_JOYSTICK + 15, then
  // BTN_TRIGGER_HAPPY on.
  static const int _primary = 0x12f, _wheelDown = 0x2c0, _wheelUp = 0x2c1;
  static const int _secondary = 0x2c2;
  static const int _btnLeft = 0x110, _btnRight = 0x111;
  static const int _evKey = 0x01, _evAbs = 0x03;

  /// How far from the [X52Ministick.centre] the ministick may be without
  /// moving the pointer: it does not rest exactly there.
  static const double deadZone = 1;

  /// How many pixels the pointer moves per [tick] at the edge of the range,
  /// growing with the square of the push.
  static const double speed = 6;

  final X52MinistickOpen _open;
  final X52Pointer Function() _pointer;

  /// How long to wait before looking for the stick again.
  final Duration retry;

  /// How often the pointer moves while the ministick is pushed.
  final Duration tick;

  X52Ministick? _stick;
  X52Pointer? _target;
  StreamSubscription<X52InputEvent>? _events;
  Timer? _retryTimer, _moveTimer;
  bool _enabled = false;
  double _x = 0, _y = 0, _restX = 0, _restY = 0;

  X52Status _status = X52Status.off;
  X52Status get status => _status;

  /// The device file, or what went wrong.
  String? get detail => _detail;
  String? _detail;

  /// Moves the pointer with the ministick if [enabled].
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      _connect();
    } else {
      _retryTimer?.cancel();
      _retryTimer = null;
      _disconnect(X52Status.off);
    }
  }

  void _connect() {
    _retryTimer = null;
    if (!_enabled) return;
    final opened = _open();
    final stick = opened.stick;
    if (stick == null) {
      _set(opened.status, opened.detail);
      _retryTimer = Timer(retry, _connect);
      return;
    }
    final X52Pointer target;
    try {
      target = _pointer();
    } on Object catch (error) {
      stick.close();
      // Without uinput there is no pointer to move: no use trying again.
      _set(X52Status.noAccess, '$error');
      return;
    }
    _stick = stick;
    _target = target;
    _x = _y = stick.centre;
    _events = stick.events.listen(
      _handle,
      onError: (_) => _lost(),
      onDone: _lost,
      cancelOnError: true,
    );
    _set(X52Status.ready, opened.detail);
  }

  /// The stick was unplugged: looked for again.
  void _lost() {
    _disconnect(X52Status.notFound);
    if (_enabled) _retryTimer = Timer(retry, _connect);
  }

  void _disconnect(final X52Status status) {
    _moveTimer?.cancel();
    _moveTimer = null;
    unawaited(_events?.cancel());
    _events = null;
    _stick?.close();
    _stick = null;
    _target?.close();
    _target = null;
    _set(status, null);
  }

  void _handle(final X52InputEvent event) {
    final stick = _stick, target = _target;
    if (stick == null || target == null) return;
    if (event.type == _evAbs) {
      if (event.code == stick.xAxis) _x = event.value.toDouble();
      if (event.code == stick.yAxis) _y = event.value.toDouble();
      final moving =
          (_x - stick.centre).abs() > deadZone ||
          (_y - stick.centre).abs() > deadZone;
      if (moving && _moveTimer == null) {
        _moveTimer = Timer.periodic(tick, (_) => _move());
        _move();
      } else if (!moving) {
        _moveTimer?.cancel();
        _moveTimer = null;
        _restX = _restY = 0;
      }
    } else if (event.type == _evKey && event.value != 2) {
      final down = event.value == 1;
      switch (event.code) {
        case _primary:
          target.button(_btnLeft, down: down);
        case _secondary:
          target.button(_btnRight, down: down);
        case _wheelUp when down:
          target.scroll(1);
        case _wheelDown when down:
          target.scroll(-1);
      }
    }
  }

  /// Moves the pointer by one [tick]; what is less than a pixel is kept for
  /// the next.
  void _move() {
    final stick = _stick, target = _target;
    if (stick == null || target == null) return;
    final half = stick.centre - deadZone;
    double step(final double value) {
      final push = value - stick.centre;
      if (push.abs() <= deadZone) return 0;
      final part = ((push.abs() - deadZone) / half).clamp(0.0, 1.0);
      return push.sign * speed * part * part;
    }

    _restX += step(_x);
    _restY += step(_y);
    final dx = _restX.truncate(), dy = _restY.truncate();
    _restX -= dx;
    _restY -= dy;
    try {
      target.moveBy(dx, dy);
    } on Object {
      _lost();
    }
  }

  void _set(final X52Status status, final String? detail) {
    if (status == _status && detail == _detail) return;
    _status = status;
    _detail = detail;
    notifyListeners();
  }
}
