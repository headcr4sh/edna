import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Start the write within the user's gesture. The image may still be on
/// its way from the server, so give the browser a promise for the PNG.
Future<void> copyImageToClipboard(final FutureOr<Uint8List> png) async {
  const type = 'image/png';
  final blob = Future.value(png).then(
    (bytes) => web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: type)),
  );
  final item = web.ClipboardItem({type: blob.toJS}.jsify()! as JSObject);
  await web.window.navigator.clipboard.write([item].toJS).toDart;
}
