import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/l10n/tr.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' show sha256;
import 'package:edna/network/protocol.dart' show Protocol;

/// The fingerprint a browser is known by on the server, see
/// [Protocol.webFingerprintPrefix].
String webTokenFingerprint(final String token) =>
    '${Protocol.webFingerprintPrefix}${sha256.convert(utf8.encode(token))}';

/// Whether [fingerprint] belongs to a browser and not to a certificate.
bool isWebFingerprint(final String fingerprint) =>
    fingerprint.startsWith(Protocol.webFingerprintPrefix);

/// A new secret for a browser which was paired: 256 random bits. Only its hash
/// is stored on the server, see [webTokenFingerprint].
String generateWebToken([final Random? random]) {
  final source = random ?? Random.secure();
  return base64Url
      .encode([for (var i = 0; i < 32; i++) source.nextInt(256)])
      .replaceAll('=', '');
}

/// Whether [request] was made by a page this server delivered, rather than by
/// a page of some other site the browser of the player has open: its `Origin`
/// has to name the address the request was sent to. Requests without an
/// `Origin` (not made by a browser page) do not qualify.
bool isSameOrigin(final HttpRequest request) {
  final origin = request.headers.value('origin');
  final host = request.headers.value('host');
  if (origin == null || host == null) return false;
  final uri = Uri.tryParse(origin);
  if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) return false;
  return uri.authority.toLowerCase() == host.toLowerCase();
}

/// The files of the web client - the Flutter web build of this app - which a
/// server delivers to browsers.
///
/// They are not part of the executable: they live in a directory next to it,
/// see [locate]. Without them the server still works for apps, and tells
/// browsers how to get the web client.
class WebClientAssets {
  WebClientAssets(this.root);

  final Directory root;

  /// The directory with the web build: `EDNA_WEB_DIR`, or `webclient` next to
  /// the executable (also `data/webclient`, `lib/webclient`), or `build/web`
  /// of the working directory - the last one is for development.
  static WebClientAssets? locate() {
    for (final path in places()) {
      final dir = Directory(path);
      if (File('${dir.path}/index.html').existsSync()) {
        return WebClientAssets(dir.absolute);
      }
    }
    return null;
  }

  /// Where [locate] looks, first come first served; the tests look nowhere.
  static List<String> Function() places = () => [
    ?HostEnvironment.variables()['EDNA_WEB_DIR'],
    ..._besideExecutable(),
    'build/webclient',
    'build/web',
  ];

  static List<String> _besideExecutable() {
    try {
      final exe = File(Platform.resolvedExecutable).parent.path;
      return ['$exe/webclient', '$exe/data/webclient', '$exe/lib/webclient'];
    } on Object {
      return const [];
    }
  }

  /// The file [urlPath] names inside of [root], `null` if there is none or
  /// the path tries to leave [root] (or names hidden files).
  File? resolve(final String urlPath) {
    final segments = <String>[];
    for (final segment in Uri(path: urlPath).pathSegments) {
      if (segment.isEmpty) continue;
      if (segment == '.' ||
          segment == '..' ||
          segment.startsWith('.') ||
          segment.contains('/') ||
          segment.contains('\\') ||
          segment.contains('\u0000')) {
        return null;
      }
      segments.add(segment);
    }
    final file = File(
      '${root.path}/${segments.isEmpty ? 'index.html' : segments.join('/')}',
    );
    try {
      if (!file.existsSync()) return null;
      // A symbolic link must not lead out of the directory either.
      final real = file.resolveSymbolicLinksSync();
      final base = root.resolveSymbolicLinksSync();
      return real.startsWith('$base${Platform.pathSeparator}') ? file : null;
    } on FileSystemException {
      return null;
    }
  }

  static ContentType contentTypeOf(final String path) {
    final extension = path.contains('.')
        ? path.substring(path.lastIndexOf('.') + 1).toLowerCase()
        : '';
    return switch (extension) {
      'html' => ContentType.html,
      'js' || 'mjs' => ContentType('text', 'javascript', charset: 'utf-8'),
      'json' || 'map' => ContentType.json,
      'css' => ContentType('text', 'css', charset: 'utf-8'),
      'wasm' => ContentType('application', 'wasm'),
      'png' => ContentType('image', 'png'),
      'ico' => ContentType('image', 'x-icon'),
      'svg' => ContentType('image', 'svg+xml'),
      'otf' => ContentType('font', 'otf'),
      'ttf' => ContentType('font', 'ttf'),
      'woff' => ContentType('font', 'woff'),
      'woff2' => ContentType('font', 'woff2'),
      'txt' => ContentType.text,
      _ => ContentType.binary,
    };
  }

  /// Sends [file] as the response to [request].
  Future<void> serve(final HttpRequest request, final File file) async {
    final response = request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = contentTypeOf(file.path)
      ..contentLength = await file.length();
    applyWebSecurityHeaders(response);
    if (request.method == 'HEAD') {
      await response.close();
      return;
    }
    await response.addStream(file.openRead());
    await response.close();
  }
}

/// Headers of every response which carries the web client: the page can press
/// keys in the game, so nobody gets to frame it, and nothing is cached - the
/// client has to match the version of the server.
void applyWebSecurityHeaders(final HttpResponse response) {
  response.headers
    ..set('Cache-Control', 'no-store')
    ..set('X-Content-Type-Options', 'nosniff')
    ..set('X-Frame-Options', 'DENY')
    ..set('Referrer-Policy', 'no-referrer')
    ..set('Content-Security-Policy', "frame-ancestors 'none'");
}

/// What a browser gets while the server has no web client to offer.
String get webClientMissingPage =>
    '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>E.D.N.A.</title>
<meta name="viewport" content="width=device-width, initial-scale=1"></head>
<body style="background:#000;color:#ff7100;font-family:sans-serif;padding:2em">
<h1>${tr('E.D.N.A. server')}</h1>
<p>${tr('This server is running, but it has no web client to deliver.')}</p>
<p>${tr('Build it with {make} and put the result in the {dir} directory next to the E.D.N.A. executable (or point {env} to it).', {'make': '<code>make webclient</code>', 'dir': '<code>webclient</code>', 'env': '<code>EDNA_WEB_DIR</code>'})}</p></body></html>''';
