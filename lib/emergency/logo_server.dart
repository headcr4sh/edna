import 'dart:io' show HttpRequest, HttpStatus, ContentType;

import 'package:crypto/crypto.dart' show sha256;
import 'package:edna/emergency/emergency_logo_web.dart' show emergencyLogoPath;
import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/emergency/logo_cache.dart';

/// Hands a paired client the logo of an emergency service from [cache]:
/// `GET /emergency/logos/<id>`. Clients keep it for a day and then ask
/// with its ETag; an unchanged logo is answered with 304. [paired] tells
/// whether the request came from a paired client (by its certificate or the
/// token of a browser); anybody else is refused. Returns whether [request]
/// was one for a logo.
Future<bool> serveEmergencyLogo(
  final HttpRequest request, {
  required final bool Function() paired,
  final LogoCache? cache,
}) async {
  final path = request.uri.path;
  if (!path.startsWith(emergencyLogoPath)) return false;
  final id = path.substring(emergencyLogoPath.length);
  final response = request.response
    ..headers.set('X-Content-Type-Options', 'nosniff');
  if (!paired()) {
    response
      ..statusCode = HttpStatus.forbidden
      ..headers.set('Cache-Control', 'no-store');
    await response.close();
    return true;
  }
  final service = emergencyServices.where((s) => s.id.name == id).firstOrNull;
  if (service == null) {
    response.statusCode = HttpStatus.notFound;
    await response.close();
    return true;
  }
  final bytes = await (cache ?? LogoCache.instance).logo(service);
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
    ..set('Cache-Control', 'private, max-age=86400');
  final asked = request.headers.value('if-none-match');
  if (asked != null && asked.split(',').map((e) => e.trim()).contains(etag)) {
    response.statusCode = HttpStatus.notModified;
    await response.close();
    return true;
  }
  response.headers.contentType = _typeOf(bytes);
  response.contentLength = bytes.length;
  if (request.method != 'HEAD') response.add(bytes);
  await response.close();
  return true;
}

/// The type of an image by its first bytes.
ContentType _typeOf(final List<int> b) {
  bool starts(final List<int> m) =>
      b.length >= m.length &&
      [for (var i = 0; i < m.length; i++) b[i]].join(',') == m.join(',');
  if (starts([0x89, 0x50, 0x4E, 0x47])) return ContentType('image', 'png');
  if (starts([0xFF, 0xD8, 0xFF])) return ContentType('image', 'jpeg');
  if (starts([0x52, 0x49, 0x46, 0x46]) && b.length > 12 && b[8] == 0x57) {
    return ContentType('image', 'webp');
  }
  if (starts([0x47, 0x49, 0x46])) return ContentType('image', 'gif');
  return ContentType('application', 'octet-stream');
}
