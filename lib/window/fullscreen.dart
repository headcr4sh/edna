import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// F11 switches the desktop window in and out of fullscreen.
///
/// The Linux and Windows runners answer `toggleFullscreen` on the
/// `edna/window` channel (see `linux/runner/my_application.cc` and
/// `windows/runner/flutter_window.cpp`); no window plugin is needed for one
/// key. Elsewhere the key is left alone.
class FullscreenKey {
  FullscreenKey._();

  static const channel = MethodChannel('edna/window');

  /// Whether this platform's runner knows the channel.
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  static bool _installed = false;

  /// Listens for F11, once, on Linux and Windows.
  static void install() {
    if (_installed || !supported) return;
    HardwareKeyboard.instance.addHandler(handle);
    _installed = true;
  }

  static void uninstall() {
    if (!_installed) return;
    HardwareKeyboard.instance.removeHandler(handle);
    _installed = false;
  }

  /// Toggles fullscreen on F11 going down; other keys pass on.
  @visibleForTesting
  static bool handle(final KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.f11) {
      return false;
    }
    toggle();
    return true;
  }

  /// Asks the runner to toggle; returns whether the window is now fullscreen,
  /// or null where the runner has no such channel.
  static Future<bool?> toggle() async {
    try {
      return await channel.invokeMethod<bool>('toggleFullscreen');
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Fullscreen: ${e.message}');
      return null;
    }
  }
}
