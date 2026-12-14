import 'x52_display.dart';

/// No USB where there is no `dart:ffi` (the web).
const bool x52Supported = false;

({X52Device? device, X52Status status, String? detail}) openX52() =>
    (device: null, status: X52Status.unsupported, detail: null);
