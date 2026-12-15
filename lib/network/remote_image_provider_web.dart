import 'package:edna/network/remote_image.dart';
import 'package:material_ui/material_ui.dart';

/// [image] from the server the web client was loaded from: same origin, so
/// no website has to allow it, and the browser keeps it as the server says
/// (`Cache-Control`), then asks again with its ETag. [width] is ignored: the
/// browser decodes it.
ImageProvider remoteImageProvider(final RemoteImage image, {final int? width}) {
  final token = remoteImageToken?.call();
  return NetworkImage(
    Uri.base.resolve(image.path).toString(),
    headers: token == null ? null : {'Authorization': 'Bearer $token'},
  );
}
