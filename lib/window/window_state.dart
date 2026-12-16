import 'dart:async' show Timer;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/preferences.dart' show Preferences, preferences;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'fullscreen.dart' show FullscreenKey;

final desktopWindow = DesktopWindow();

/// One local window per desktop instance, independent of the commander.
class DesktopWindow {
  static const preferenceKey = 'window.placement';
  static const channel = MethodChannel('edna/window-state');

  Preferences? _store;
  final _placement = <String, Object>{};
  Map<String, Object>? _restoring;
  Timer? _pending;
  Future<void>? _writing;

  /// Set the placement before the runner shows the first frame.
  Future<void> restore() async {
    if (kIsWeb ||
        (!FullscreenKey.supported &&
            defaultTargetPlatform != TargetPlatform.macOS)) {
      return;
    }

    try {
      _store = await preferences();
      final saved = _store!.getString(preferenceKey);
      if (saved != null) {
        final data = jsonDecode(saved);
        if (data is Map<String, dynamic>) _placement.addAll(_fields(data));
      }
    } on Object catch (error) {
      debugPrint('Reading window placement: $error');
    }

    channel.setMethodCallHandler(_onWindowChange);
    try {
      final fullscreen = await channel.invokeMethod<bool>(
        'restore',
        _placement,
      );
      if (fullscreen != null) FullscreenKey.isFullscreen.value = fullscreen;
    } on MissingPluginException {
      // The runner uses its own defaults.
    } on PlatformException catch (error) {
      debugPrint('Restoring window placement: $error');
    }
  }

  // Only pass valid pairs of native window coordinates and dimensions on to
  // the runner. Monitors to the left of the primary one have negative X.
  static Map<String, Object> _fields(final Map<Object?, Object?> data) {
    final result = <String, Object>{};
    if (data case {
      'x': int x,
      'y': int y,
    } when x.abs() <= 0x7fffffff && y.abs() <= 0x7fffffff) {
      result['x'] = x;
      result['y'] = y;
    }
    if (data case {
      'width': int w,
      'height': int h,
    } when w > 0 && w <= 65535 && h > 0 && h <= 65535) {
      result['width'] = w;
      result['height'] = h;
    }
    for (final key in ['maximized', 'fullscreen']) {
      if (data[key] case final bool value) result[key] = value;
    }
    if (data['fullscreenMonitor'] case final String name
        when name.isNotEmpty && !name.contains('\u0000')) {
      result['fullscreenMonitor'] = name;
    }
    return result;
  }

  Future<void> _onWindowChange(final MethodCall call) async {
    if (call.method != 'changed') throw MissingPluginException(call.method);
    final changes = _fields(call.arguments as Map<Object?, Object?>);
    if (changes['fullscreen'] case final bool value) {
      FullscreenKey.isFullscreen.value = value;
    }
    // GTK can report a normal window with screen-sized bounds between
    // fullscreen and maximized. Only accept the new normal frame if the
    // window actually stays in normal mode through the resize burst.
    final restoring =
        changes['fullscreen'] == false &&
        changes['maximized'] == false &&
        (_placement['fullscreen'] == true || _placement['maximized'] == true);
    if (restoring) {
      _restoring = changes;
    } else {
      _restoring = null;
      if (changes.keys.every((key) => _placement[key] == changes[key])) return;
      // The runner may omit the normal bounds or the position (Wayland).
      _placement.addAll(changes);
    }
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 350), flush);
  }

  /// Coalesce move/resize events into one write, also on immediate exit.
  Future<void> flush() async {
    var changed = _pending != null;
    _pending?.cancel();
    _pending = null;
    if (_restoring != null) _placement.addAll(_restoring!);
    _restoring = null;
    // GTK may still see the previous output during configure. Read it once
    // the window settles and again on exit, since moving between equally
    // sized Wayland displays need not produce a configure event at all.
    if (defaultTargetPlatform == TargetPlatform.linux &&
        _placement['fullscreen'] == true) {
      try {
        final monitor = await channel.invokeMethod<String>('fullscreenMonitor');
        if (monitor != null && monitor != _placement['fullscreenMonitor']) {
          _placement['fullscreenMonitor'] = monitor;
          changed = true;
        }
      } on MissingPluginException {
        // An older runner only knows the fullscreen flag.
      } on PlatformException catch (error) {
        debugPrint('Reading fullscreen monitor: $error');
      }
    }
    if (changed) {
      _writing = _store?.setString(preferenceKey, jsonEncode(_placement));
    }
    await _writing;
  }
}
