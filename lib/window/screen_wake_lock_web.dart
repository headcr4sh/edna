import 'dart:async' show unawaited;
import 'dart:js_interop';
import 'dart:js_interop_unsafe' show JSObjectUnsafeUtilExtension;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:web/web.dart' as web;

/// Keeps the screen on while E.D.N.A. is open in the browser: it sits next to
/// the game and is read at a glance, so it must not go dark. The apps do the
/// same: `FLAG_KEEP_SCREEN_ON` in `MainActivity.kt` on Android,
/// `isIdleTimerDisabled` in `AppDelegate.swift` on iOS.
///
/// Uses the Screen Wake Lock API. The browser releases the lock whenever the
/// page is hidden (another tab, another app, the screen locked by hand), so it
/// is asked for again each time the page is visible. Browsers without the API,
/// or which refuse the lock (e.g. on low battery), leave the screen to the
/// settings of the device.
void keepScreenOn() {
  final navigator = web.window.navigator;
  if (!navigator.has('wakeLock')) {
    debugPrint('Screen Wake Lock: not supported by this browser.');
    return;
  }
  web.WakeLockSentinel? lock;
  var requesting = false;
  var toldRefusal = false;

  Future<void> request() async {
    if (requesting || web.document.visibilityState != 'visible') return;
    if (lock != null && !lock!.released) return;
    requesting = true;
    try {
      lock = await navigator.wakeLock.request('screen').toDart;
    } catch (error) {
      // Asked again when the page is shown the next time.
      if (!toldRefusal) {
        toldRefusal = true;
        debugPrint('Screen Wake Lock: refused by the browser ($error).');
      }
    } finally {
      requesting = false;
    }
  }

  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) => unawaited(request())).toJS,
  );
  unawaited(request());
}
