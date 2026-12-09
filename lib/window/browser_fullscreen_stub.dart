/// Outside the browser there is no document to put in fullscreen.
bool get browserFullscreenSupported => false;

bool get browserIsFullscreen => false;

Future<bool?> browserToggleFullscreen() async => null;

/// Calls [onChange] whenever the document enters or leaves fullscreen;
/// returns what stops listening.
void Function() onBrowserFullscreenChange(final void Function() onChange) =>
    () {};
