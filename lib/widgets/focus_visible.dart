import 'package:flutter/gestures.dart'
    show GestureBinding, PointerDownEvent, PointerEvent;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent;
import 'package:flutter/widgets.dart';

/// Whether what has the focus is shown lit: only while the player moves
/// through the app with the keys. A click or a touch leaves the focus where
/// it took it, on a checkbox or a row for example, but it must not keep that
/// lit once the pointer has moved on - as `:focus-visible` in a browser.
abstract final class FocusVisible {
  static final ValueNotifier<bool> shown = ValueNotifier(false);
  static bool _pointers = false;

  /// Starts telling keys from pointers, see [shown]: by every widget which
  /// shows the focus, as tests clear the handlers of the keyboard.
  static void watch() {
    HardwareKeyboard.instance
      ..removeHandler(_key)
      ..addHandler(_key);
    if (_pointers) return;
    _pointers = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
  }

  static bool _key(final KeyEvent event) {
    if (event is KeyDownEvent) shown.value = true;
    return false;
  }

  static void _pointer(final PointerEvent event) {
    if (event is PointerDownEvent) shown.value = false;
  }

  /// Whether [states] show the focus, see [shown].
  static bool of(final Set<WidgetState> states) =>
      states.contains(WidgetState.focused) && shown.value;
}
