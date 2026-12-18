import 'dart:io' show HttpRequest, HttpStatus, ContentType;

import 'package:crypto/crypto.dart' show sha256;
import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/inara/inara_commander.dart' show inaraAvatarAt;
import 'package:edna/network/remote_image.dart';
import 'package:edna/network/remote_images.dart';
import 'package:edna/news/news.dart' show galnetImageAt;

/// The image the E.D.N.A. server hands out at [path]: the logo of a rescue
/// group, a Galnet image or the profile picture of a commander at Inara,
/// `null` for anything else.
RemoteImage? remoteImageAt(final String path) =>
    emergencyLogoAt(path) ?? galnetImageAt(path) ?? inaraAvatarAt(path);

/// Hands a paired client the image at the path of [request] from [cache],
/// see [RemoteImage.path]. Clients keep it as long as its
/// [RemoteImage.maxAge] says - for good if it has none - and then ask
/// with its ETag; an unchanged image is answered with 304. [paired] tells
/// whether the request came from a paired client (by its certificate or the
/// token of a browser); anybody else is refused. Returns whether [request]
/// was one for an image.
Future<bool> serveRemoteImage(
  final HttpRequest request, {
  required final bool Function() paired,
  final RemoteImages? cache,
  final RemoteImage? Function(String path) find = remoteImageAt,
}) async {
  final image = find(request.uri.path);
  if (image == null) return false;
  final response = request.response
    ..headers.set('X-Content-Type-Options', 'nosniff');
  if (!paired()) {
    response
      ..statusCode = HttpStatus.forbidden
      ..headers.set('Cache-Control', 'no-store');
    await response.close();
    return true;
  }
  final bytes = await (cache ?? RemoteImages.instance).image(image);
  if (bytes == null) {
    response
      ..statusCode = HttpStatus.badGateway
      ..headers.set('Cache-Control', 'no-store');
    await response.close();
    return true;
  }
  final etag = '"${sha256.convert(bytes).toString().substring(0, 32)}"';
  response.headers
    ..set('ETag', etag)
    ..set('Cache-Control', switch (image.maxAge) {
      final maxAge? => 'private, max-age=${maxAge.inSeconds}',
      null => 'private, max-age=31536000, immutable',
    });
  final asked = request.headers.value('if-none-match');
  if (asked != null && asked.split(',').map((e) => e.trim()).contains(etag)) {
    response.statusCode = HttpStatus.notModified;
    await response.close();
    return true;
  }
  response.headers.contentType = ContentType.parse(
    imageTypeOf(bytes) ?? 'application/octet-stream',
  );
  response.contentLength = bytes.length;
  if (request.method != 'HEAD') response.add(bytes);
  await response.close();
  return true;
}
