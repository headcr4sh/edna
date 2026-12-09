import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'browser_fullscreen_stub.dart'
    if (dart.library.js_interop) 'browser_fullscreen_web.dart'
    as browser;

/// F11 switches the desktop window in and out of fullscreen; so does the
/// [FullscreenButton](fullscreen_button.dart), also in browsers.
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

  /// Whether the window can be toggled at all: by the runner on Linux and
  /// Windows, by the Fullscreen API in browsers that allow it.
  static bool get toggleSupported =>
      kIsWeb ? browser.browserFullscreenSupported : supported;

  /// Whether the window is in fullscreen, as far as the app knows: the last
  /// answer of the runner, or the browser's own state.
  static final ValueNotifier<bool> isFullscreen = ValueNotifier(
    kIsWeb && browser.browserIsFullscreen,
  );

  static void Function()? _stopBrowserListening;

  static bool _installed = false;

  /// Listens for F11, once, on Linux and Windows.
  static void install() {
    if (kIsWeb) {
      // Esc and the browser's controls leave fullscreen too: follow them.
      _stopBrowserListening ??= browser.onBrowserFullscreenChange(
        () => isFullscreen.value = browser.browserIsFullscreen,
      );
      return;
    }
    if (_installed || !supported) return;
    HardwareKeyboard.instance.addHandler(handle);
    _installed = true;
  }

  static void uninstall() {
    _stopBrowserListening?.call();
    _stopBrowserListening = null;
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

  /// Asks the runner (or the browser) to toggle; returns whether the window is
  /// now fullscreen, or null where that is not possible.
  static Future<bool?> toggle() async {
    if (kIsWeb) {
      final now = await browser.browserToggleFullscreen();
      if (now != null) isFullscreen.value = now;
      return now;
    }
    try {
      final now = await channel.invokeMethod<bool>('toggleFullscreen');
      if (now != null) isFullscreen.value = now;
      return now;
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Fullscreen: ${e.message}');
      return null;
    }
  }
}
