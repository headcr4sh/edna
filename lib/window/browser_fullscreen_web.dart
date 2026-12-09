import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Whether the browser lets the page go fullscreen (not, e.g., on iPhones).
bool get browserFullscreenSupported => web.document.fullscreenEnabled;

bool get browserIsFullscreen => web.document.fullscreenElement != null;

/// Puts the page in or out of fullscreen; returns whether it now is, or null
/// when the browser refused.
Future<bool?> browserToggleFullscreen() async {
  try {
    if (browserIsFullscreen) {
      await web.document.exitFullscreen().toDart;
      return false;
    }
    await web.document.documentElement?.requestFullscreen().toDart;
    return browserIsFullscreen;
  } catch (_) {
    return null;
  }
}

/// Calls [onChange] whenever the document enters or leaves fullscreen, also
/// by Esc or the browser's own controls; returns what stops listening.
void Function() onBrowserFullscreenChange(final void Function() onChange) {
  final listener = ((web.Event _) => onChange()).toJS;
  web.document.addEventListener('fullscreenchange', listener);
  return () => web.document.removeEventListener('fullscreenchange', listener);
}
