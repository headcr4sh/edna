import 'package:edna/l10n/tr.dart';

// Fallback implementation of the `input` library for platforms which cannot
// emit key presses, see `key_event_emitter.dart`.

/// `false` on platforms where key presses cannot be emitted.
const supported = false;

String? availabilityError() =>
    tr('Key presses cannot be emitted on this platform');

Future<void> pressKey(final String key) async =>
    throw UnsupportedError('Pressing keys is not supported on this platform');

Future<void> keyDown(final String key) async => throw UnsupportedError(
  'Holding keys down is only supported on Linux at the moment',
);

Future<void> keyUp(final String key) async => throw UnsupportedError(
  'Releasing keys is only supported on Linux at the moment',
);
