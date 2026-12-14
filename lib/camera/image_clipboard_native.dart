import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;

const _channel = MethodChannel('edna/window');

/// Put the PNG on the clipboard of the device displaying the gallery.
Future<void> copyImageToClipboard(final FutureOr<Uint8List> png) async {
  await _channel.invokeMethod<void>('copyImage', await png);
}
