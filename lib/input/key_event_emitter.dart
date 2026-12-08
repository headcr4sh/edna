// Conditional import to avoid compile errors for the web version: the native
// implementations use `dart:io` and `dart:ffi`, which are not available in the
// browser. `input_native.dart` picks the implementation of the current
// platform at runtime, see `input_linux.dart` and `input_windows.dart`.
import './input_unsupported.dart'
    if (dart.library.io) './input_native.dart'
    as impl;

/// Emits key presses at the operating system level, so they are received by
/// whichever application - usually Elite Dangerous - has the input focus.
///
/// On Linux the presses are emitted through the kernel's uinput interface and
/// reach the game even when it runs under Proton/Wine, see `input_linux.dart`.
class KeyEventEmitter {
  const KeyEventEmitter();

  /// Whether key presses can be emitted on the current platform.
  bool get supported => impl.supported;

  /// The reason why key presses cannot be emitted, `null` if they can be.
  ///
  /// On Linux this distinguishes a missing `uinput` kernel module from missing
  /// permissions to write `/dev/uinput`, see `input_linux.dart`.
  String? get availabilityError => impl.availabilityError();

  /// Emits a key press (key down and key up again) of the key called [key].
  ///
  /// Besides numeric key codes, the names of the keys used in Elite Dangerous
  /// bindings files (`Key_A`, `Mouse_1`, ...) are understood, see
  /// `LinuxKeyCodes.resolve`.
  Future<void> pressKey(final String key) => impl.pressKey(key);

  /// Holds the key called [key] down until [keyUp] is called.
  ///
  /// Only supported on Linux at the moment, throws an [UnsupportedError]
  /// elsewhere.
  Future<void> keyDown(final String key) => impl.keyDown(key);

  /// Releases the key called [key] again, see [keyDown].
  Future<void> keyUp(final String key) => impl.keyUp(key);
}
