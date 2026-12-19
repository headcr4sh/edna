import 'dart:async' show unawaited;

import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'fullscreen.dart' show FullscreenKey;

/// The local desktop HUD, drawn by the runner over the game window.
class GameOverlay {
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  bool _enabled = false;

  /// Enables the overlay with the app's build version as its caption.
  void configure({required final bool enabled}) {
    if (!supported || enabled == _enabled) return;
    _enabled = enabled;
    unawaited(_configure(enabled));
  }

  Future<void> _configure(final bool enabled) async {
    try {
      await FullscreenKey.channel.invokeMethod<void>(
        'setGameOverlay',
        enabled
            ? tr('E.D.N.A v{version} - OVERLAY TEST', {'version': ednaVersion})
            : null,
      );
    } on MissingPluginException {
      // Only the desktop runners provide the overlay.
    } on PlatformException catch (error) {
      debugPrint('Configuring game overlay: $error');
    }
  }
}
