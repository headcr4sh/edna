import 'qmk_via.dart' show HidPort;

/// No hidraw where there is no `dart:ffi` (the web).
const bool hidrawSupported = false;

HidPort openHidraw(final String node) =>
    throw UnsupportedError('no hidraw here');
