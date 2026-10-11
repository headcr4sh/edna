// Implementation of the `input` library for platforms which have `dart:io`,
// selecting the back end of the current platform at runtime.
//
// Conditional imports are resolved at compile time and cannot depend on
// `Platform.isLinux` & friends, so `key_event_emitter.dart` imports this file
// wherever `dart:io` is available and the back ends are picked here. Back ends
// which do not support an operation delegate to `input_unsupported.dart`.

import 'dart:io' show Platform;

import './input_linux.dart' as linux;
import './input_unsupported.dart' as unsupported;
import './input_windows.dart' as windows;

/// Whether key presses can be emitted on the current platform.
bool get supported => Platform.isLinux || Platform.isWindows;

/// The reason why key presses cannot be emitted, `null` if they can be.
String? availabilityError() {
  if (Platform.isLinux) {
    return linux.availabilityError();
  }
  if (Platform.isWindows) {
    // Sending messages to the focused window always works.
    return null;
  }
  return unsupported.availabilityError();
}

Future<void> pressKey(final String key) {
  if (Platform.isLinux) {
    return linux.pressKey(key);
  }
  if (Platform.isWindows) {
    return windows.pressKey(key);
  }
  return unsupported.pressKey(key);
}

Future<void> keyDown(final String key) {
  if (Platform.isLinux) {
    return linux.keyDown(key);
  }
  // The Windows back end only sends key presses, not separate key down and
  // key up events.
  return unsupported.keyDown(key);
}

Future<void> keyUp(final String key) {
  if (Platform.isLinux) {
    return linux.keyUp(key);
  }
  return unsupported.keyUp(key);
}
