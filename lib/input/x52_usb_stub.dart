import 'x52_display.dart';
import 'x52_mouse.dart';

/// No USB where there is no `dart:ffi` (the web).
const bool x52Supported = false;

({X52Device? device, X52Status status, String? detail}) openX52() =>
    (device: null, status: X52Status.unsupported, detail: null);

/// No ministick to read where there is no `dart:ffi` (the web).
({X52Ministick? stick, X52Status status, String? detail}) openX52Ministick() =>
    (stick: null, status: X52Status.unsupported, detail: null);

/// No keyboard to hold Shift on there.
void x52ShiftKey(final bool down) {}

/// No pointer to move there either.
X52Pointer x52Pointer() => throw UnsupportedError('no virtual mouse');
