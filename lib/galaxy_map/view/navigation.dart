import 'dart:math' as math;

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// edmap binds physical keys, including on keyboards with a non-US layout.
final _movementKeys = {
  PhysicalKeyboardKey.keyW,
  PhysicalKeyboardKey.keyA,
  PhysicalKeyboardKey.keyS,
  PhysicalKeyboardKey.keyD,
  PhysicalKeyboardKey.keyR,
  PhysicalKeyboardKey.keyF,
  PhysicalKeyboardKey.keyQ,
  PhysicalKeyboardKey.keyE,
  PhysicalKeyboardKey.keyT,
  PhysicalKeyboardKey.keyG,
  PhysicalKeyboardKey.keyZ,
  PhysicalKeyboardKey.keyX,
};

const _turnPerPixel = 0.007;
const _clickRadius = 5.0;

class _Pointer {
  _Pointer(final PointerDownEvent event, this.canSelect)
    : start = event.localPosition,
      position = event.localPosition,
      buttons = event.buttons;

  final Offset start;
  final int buttons;
  Offset position;
  bool canSelect;
}

/// Maps logical pixels to the same camera gestures on the GPU and WebGL views.
class GalaxyNavigation extends StatefulWidget {
  const GalaxyNavigation({
    super.key,
    required this.camera,
    required this.onChanged,
    required this.onHover,
    required this.onSelect,
    required this.onClear,
    this.onHome,
    this.rotateOnTouch = false,
    required this.child,
    this.overStar = false,
  });

  final OrbitCamera camera;
  final VoidCallback onChanged;
  final ValueChanged<Offset?> onHover;
  final void Function(Offset point, bool center, bool nearest) onSelect;
  final VoidCallback onClear;
  final VoidCallback? onHome;
  final bool rotateOnTouch;
  final Widget child;
  final bool overStar;

  @override
  State<GalaxyNavigation> createState() => _GalaxyNavigationState();
}

class _GalaxyNavigationState extends State<GalaxyNavigation>
    with SingleTickerProviderStateMixin {
  final _focus = FocusNode();
  final _keys = <PhysicalKeyboardKey>{};
  final _pointers = <int, _Pointer>{};
  late final AppLifecycleListener _lifecycle;
  late final Ticker _ticker;
  Duration? _previous;
  PointerUpEvent? _lastTap;
  bool _dragging = false;
  bool _restoreMenu = false;
  double _trackpadScale = 1;

  OrbitCamera get _camera => widget.camera;
  Size get _size => context.size!;

  @override
  void initState() {
    super.initState();
    // The navigation button can still own keyboard focus when the map opens.
    _focus.requestFocus();
    _lifecycle = AppLifecycleListener(onInactive: _release);
    _ticker = createTicker(_tick);
    _camera.addListener(_changed);
    _updateTicker();
  }

  @override
  void didUpdateWidget(final GalaxyNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.camera != _camera) {
      oldWidget.camera.removeListener(_changed);
      _camera.addListener(_changed);
      _updateTicker();
    }
  }

  @override
  void dispose() {
    _camera.removeListener(_changed);
    _lifecycle.dispose();
    _ticker.dispose();
    _focus.dispose();
    _enableMenu();
    super.dispose();
  }

  void _changed() {
    _updateTicker();
    widget.onChanged();
  }

  void _updateTicker() {
    if (_keys.isEmpty && !_camera.animating) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _previous = null;
      _ticker.start();
    }
  }

  void _tick(final Duration elapsed) {
    final delta = elapsed - (_previous ?? Duration.zero);
    final seconds = delta.inMicroseconds / Duration.microsecondsPerSecond;
    if (_keys.isNotEmpty) {
      _advanceKeys(_previous == null ? 1 / 60 : math.min(0.045, seconds));
    }
    _previous = elapsed;
    _camera.advanceFocus(seconds);
  }

  void _advanceKeys(final double seconds) {
    int axis(
      final PhysicalKeyboardKey positive,
      final PhysicalKeyboardKey negative,
    ) =>
        (_keys.contains(positive) ? 1 : 0) - (_keys.contains(negative) ? 1 : 0);

    final speed = _camera.distance * seconds * 0.8;
    final right = axis(PhysicalKeyboardKey.keyD, PhysicalKeyboardKey.keyA);
    final forward = axis(PhysicalKeyboardKey.keyW, PhysicalKeyboardKey.keyS);
    final up = axis(PhysicalKeyboardKey.keyR, PhysicalKeyboardKey.keyF);
    final yaw = axis(PhysicalKeyboardKey.keyQ, PhysicalKeyboardKey.keyE);
    final pitch = axis(PhysicalKeyboardKey.keyT, PhysicalKeyboardKey.keyG);
    final zoom = axis(PhysicalKeyboardKey.keyX, PhysicalKeyboardKey.keyZ);
    if (right != 0 || forward != 0 || up != 0) {
      _camera.move(right * speed, forward * speed, up * speed);
    }
    if (yaw != 0 || pitch != 0) {
      final angle = seconds * galaxyKeyboardTurnRate;
      _camera.rotate(yaw * angle, pitch * angle);
    }
    if (zoom != 0) _camera.zoom(math.exp(zoom * seconds * 1.65), _size);
  }

  KeyEventResult _key(final FocusNode node, final KeyEvent event) {
    final key = event.physicalKey;
    if (event is KeyUpEvent) {
      if (!_keys.remove(key)) return KeyEventResult.ignored;
      _updateTicker();
      return KeyEventResult.handled;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (key == PhysicalKeyboardKey.home) {
      if (widget.onHome case final home?) {
        home();
      } else {
        _camera.overview(_size);
      }
    } else if (key == PhysicalKeyboardKey.escape) {
      widget.onClear();
    } else if (_movementKeys.contains(key)) {
      _keys.add(key);
      _updateTicker();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _release() {
    _keys.clear();
    _pointers.clear();
    _lastTap = null;
    _updateTicker();
    _drag(false);
    widget.onHover(null);
  }

  void _drag(final bool active) {
    if (active == _dragging) return;
    setState(() => _dragging = active);
    if (active) {
      _lastTap = null;
      widget.onHover(null);
    }
  }

  void _down(final PointerDownEvent event) {
    if (event.buttons &
            (kPrimaryButton | kSecondaryButton | kMiddleMouseButton) ==
        0) {
      return;
    }
    _focus.requestFocus();
    for (final pointer in _pointers.values) {
      pointer.canSelect = false;
    }
    final select = event.buttons == kPrimaryButton && _pointers.isEmpty;
    _pointers[event.pointer] = _Pointer(event, select);
    if (!select) _drag(true);
  }

  void _move(final PointerMoveEvent event) {
    final pointer = _pointers[event.pointer];
    if (pointer == null) return;
    final position = event.localPosition;
    final touch = event.kind == PointerDeviceKind.touch;
    final delta =
        position - (pointer.canSelect ? pointer.start : pointer.position);
    if (pointer.canSelect && delta.distance <= _clickRadius) {
      pointer.position = position;
      widget.onHover(touch ? null : position);
      return;
    }
    pointer.canSelect = false;
    _drag(true);
    if (_pointers.length > 1) {
      final other = _pointers.values.firstWhere((p) => p != pointer).position;
      final before = (pointer.position - other).distance;
      final after = (position - other).distance;
      if (before > 0 && after > 0) _camera.zoom(before / after, _size);
    } else if ((!touch || widget.rotateOnTouch) &&
        pointer.buttons == kPrimaryButton) {
      _camera.rotate(-delta.dx * _turnPerPixel, delta.dy * _turnPerPixel);
    } else {
      final units = 2 * _camera.distance / (_camera.focalLength * _size.height);
      if (touch) {
        final pitch = math.max(0.3, math.sin(_camera.elevation).abs());
        _camera.move(-delta.dx * units, delta.dy * units / pitch, 0);
      } else {
        if (pointer.buttons == kSecondaryButton) {
          _camera.rotate(-delta.dx * _turnPerPixel, 0);
        }
        _camera.move(0, 0, delta.dy * units);
      }
    }
    pointer.position = position;
  }

  void _up(final PointerUpEvent event) {
    final pointer = _pointers.remove(event.pointer);
    if (pointer == null) return;
    final point = event.localPosition;
    if (pointer.canSelect && (point - pointer.start).distance <= _clickRadius) {
      // Select on the first release. A second click centres the same way as
      // edmap's dblclick, without adding a delay to single taps.
      final last = _lastTap;
      final center =
          last != null &&
          event.kind == last.kind &&
          event.timeStamp - last.timeStamp <= kDoubleTapTimeout &&
          (point - last.localPosition).distance <= _clickRadius;
      _lastTap = center ? null : event;
      widget.onSelect(point, center, HardwareKeyboard.instance.isShiftPressed);
    }
    if (_pointers.isEmpty) {
      _drag(false);
      final hover =
          event.kind != PointerDeviceKind.touch && _size.contains(point);
      widget.onHover(hover ? point : null);
    }
  }

  void _wheel(final PointerSignalEvent event) {
    if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        _camera.zoom(
          math.exp(event.scrollDelta.dy * 0.0014),
          _size,
          animate: MediaQuery.maybeDisableAnimationsOf(context) != true,
        );
      });
    } else if (event is PointerScaleEvent && event.scale > 0) {
      _camera.zoom(1 / event.scale, _size);
    }
  }

  void _enableMenu() {
    if (_restoreMenu) {
      _restoreMenu = false;
      BrowserContextMenu.enableContextMenu();
    }
  }

  @override
  Widget build(final BuildContext context) {
    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      onFocusChange: (focused) {
        if (!focused) _release();
      },
      child: MouseRegion(
        cursor: _dragging
            ? SystemMouseCursors.grabbing
            : widget.overStar
            ? SystemMouseCursors.click
            : SystemMouseCursors.grab,
        onEnter: (_) {
          if (kIsWeb && BrowserContextMenu.enabled) {
            _restoreMenu = true;
            BrowserContextMenu.disableContextMenu();
          }
        },
        onExit: (_) {
          _enableMenu();
          widget.onHover(null);
        },
        onHover: (event) => widget.onHover(event.localPosition),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (event) {
            _pointers.remove(event.pointer);
            if (_pointers.isEmpty) _drag(false);
          },
          onPointerSignal: _wheel,
          onPointerPanZoomStart: (_) => _trackpadScale = 1,
          onPointerPanZoomUpdate: (event) {
            if (event.scale <= 0) return;
            if (event.scale != _trackpadScale) {
              _camera.zoom(_trackpadScale / event.scale, _size);
            } else if (event.scale == 1 && event.panDelta.dy != 0) {
              _camera.zoom(math.exp(-event.panDelta.dy * 0.0014), _size);
            }
            _trackpadScale = event.scale;
          },
          child: widget.child,
        ),
      ),
    );
  }
}
