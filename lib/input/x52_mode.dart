import 'dart:async' show StreamController, StreamSubscription, Timer;

import 'package:flutter/foundation.dart';

import 'x52_display.dart' show X52Mode;
import 'x52_mouse.dart' show X52Ministick, X52MinistickOpen;
import 'x52_usb_stub.dart' if (dart.library.ffi) 'x52_usb_native.dart' as usb;

/// The mode selected on the X52, and whether its pinkie switch is held,
/// read from its events like the ministick (see `X52Mouse`): the lights, the
/// display and the ministick follow the mode, each as the player set it up.
/// The pinkie may hold Shift, see `X52Display`. Tells of the other buttons
/// too, see [presses].
class X52ModeSelector extends ChangeNotifier {
  X52ModeSelector({
    final X52MinistickOpen? open,
    this.retry = const Duration(seconds: 5),
  }) : _open = open ?? usb.openX52Ministick;

  /// The one which follows the stick.
  static X52ModeSelector get instance => _instance;
  static X52ModeSelector _instance = X52ModeSelector();

  /// Tests may set another.
  @visibleForTesting
  static set instance(final X52ModeSelector selector) => _instance = selector;

  static const int _evKey = 0x01;

  /// The pinkie switch: button 5 in libx52's controller map,
  /// `BTN_JOYSTICK` + 5.
  static const int pinkieCode = 0x125;

  final X52MinistickOpen _open;

  /// How long to wait before looking for the stick again.
  final Duration retry;

  X52Ministick? _stick;
  StreamSubscription<Object?>? _events;
  Timer? _retryTimer;
  bool _enabled = false;

  /// The mode selected; `null` while not known, e.g. without the stick or
  /// the right to read its events.
  X52Mode? get mode => _mode;
  X52Mode? _mode;

  /// The codes of the buttons as they go down (`BTN_*`), but for the pinkie
  /// switch.
  Stream<int> get presses => _presses.stream;
  final _presses = StreamController<int>.broadcast(sync: true);

  /// Whether the button [code] is held down, as far as its events told.
  bool isHeld(final int code) => _held.contains(code);
  final Set<int> _held = {};

  /// Whether the pinkie switch is held.
  bool get pinkie => _pinkie;
  bool _pinkie = false;

  /// Follows the stick if [enabled].
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      _connect();
    } else {
      _retryTimer?.cancel();
      _retryTimer = null;
      _disconnect();
    }
  }

  void _connect() {
    _retryTimer = null;
    if (!_enabled) return;
    final stick = _open().stick;
    if (stick == null) {
      _retryTimer = Timer(retry, _connect);
      return;
    }
    _stick = stick;
    // The selected mode's button is held down; the kernel knows it once the
    // stick sent a report since it was plugged in, else with the next one.
    final held = stick.pressed();
    _select(X52Mode.values.where((m) => held.contains(m.code)).firstOrNull);
    _hold(held.contains(pinkieCode));
    _events = stick.events.listen(
      (event) {
        if (event.type != _evKey) return;
        if (event.code == pinkieCode) return _hold(event.value != 0);
        if (event.value == 0) _held.remove(event.code);
        if (event.value != 1) return;
        _held.add(event.code);
        for (final mode in X52Mode.values) {
          if (mode.code == event.code) _select(mode);
        }
        _presses.add(event.code);
      },
      // Unplugged: looked for again, a little later.
      onDone: _lost,
      onError: (Object _) => _lost(),
      cancelOnError: true,
    );
  }

  void _lost() {
    _disconnect();
    if (_enabled) _retryTimer = Timer(retry, _connect);
  }

  void _disconnect() {
    _events?.cancel();
    _events = null;
    _stick?.close();
    _stick = null;
    _held.clear();
    _select(null);
    _hold(false);
  }

  void _hold(final bool pinkie) {
    if (pinkie == _pinkie) return;
    _pinkie = pinkie;
    notifyListeners();
  }

  void _select(final X52Mode? mode) {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
  }
}
