import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:typed_data' show Uint8List;

import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/pairing.dart' show PinnedClient;
import 'package:edna/network/remote_image.dart';
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/network/response_cache.dart' show ednaCacheDirectory;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' show IOClient;
import 'package:path/path.dart' show joinAll;

/// The [RemoteImage]s, fetched where they are and kept on disk: one with a
/// [RemoteImage.maxAge] is believed for that long without asking; after
/// that the website is asked whether it changed (`If-None-Match` with the
/// ETag it gave), and only a changed image is downloaded again. One without
/// is kept for good and never asked for again.
///
/// A website which does not answer is asked again after [retryAfter] at the
/// earliest; meanwhile the image kept last is used, however old.
///
/// Only an instance which may talk to the internet ([ExternalAccess]) asks
/// the websites. A client instance asks its E.D.N.A. server instead, see
/// [useServer], the same way and as rarely; without a server it has only the
/// images it kept.
class RemoteImages {
  RemoteImages({
    required this.directory,
    http.Client? client,
    DateTime Function()? now,
  }) : _client = LoggingClient(client ?? http.Client()),
       _now = now ?? DateTime.now;

  /// The images of this app, in `images` of its cache directory.
  static final RemoteImages instance = RemoteImages(
    directory: () => ednaCacheDirectory('images'),
  );

  static const retryAfter = Duration(minutes: 15);

  /// No image shown is that large; anything larger is not one.
  static const _maxBytes = 4 * 1024 * 1024;

  final Directory Function() directory;
  final http.Client _client;
  final DateTime Function() _now;

  final Map<String, Future<Uint8List?>> _pending = {};
  final Map<String, DateTime> _failed = {};

  /// The E.D.N.A. server the images come from, `null` for the websites.
  ({Uri origin, http.Client client})? _server;

  /// Gets the images from the E.D.N.A. server at [origin]
  /// (`https://host:port`) by [client], which has to prove that this
  /// instance is paired with it; `null` for the websites again.
  void useServer(final Uri? origin, [final http.Client? client]) {
    _server?.client.close();
    _server = origin == null
        ? null
        : (
            origin: origin,
            client: LoggingClient(client ?? http.Client(), ownServer: true),
          );
    _failed.clear();
  }

  /// Gets the images from the paired server at [host]:[port], which has to
  /// present the certificate [fingerprint]; this instance presents its own,
  /// as on the WebSocket connection.
  void followServer(
    final String host,
    final int port,
    final String fingerprint,
  ) => useServer(
    Uri(scheme: 'https', host: host, port: port),
    IOClient(
      PinnedClient(EdnaTrust().identity, pinnedFingerprint: fingerprint).client,
    ),
  );

  /// The bytes of [image], `null` if there are none to be had.
  Future<Uint8List?> image(final RemoteImage image) {
    final pending = _pending[image.path];
    if (pending != null) return pending;
    final future = _load(image);
    _pending[image.path] = future;
    return future.whenComplete(() => _pending.remove(image.path));
  }

  Future<Uint8List?> _load(final RemoteImage remote) async {
    final dir = directory();
    final base = joinAll([
      dir.path,
      ...remote.path.split('/').where((s) => s.isNotEmpty),
    ]);
    final image = File('$base.img');
    final meta = File('$base.json');
    Uint8List? kept;
    String? etag;
    DateTime? checked;
    try {
      if (image.existsSync() && meta.existsSync()) {
        kept = await image.readAsBytes();
        final json = jsonDecode(await meta.readAsString());
        if (json is Map) {
          etag = json['etag'] is String ? json['etag'] as String : null;
          checked = DateTime.tryParse('${json['checked']}');
        }
      }
    } on Object {
      kept = null;
    }
    final now = _now();
    if (kept != null && checked != null) {
      final age = now.difference(checked);
      final maxAge = remote.maxAge;
      if (maxAge == null || (!age.isNegative && age < maxAge)) return kept;
    }
    if (_failed[remote.path] case final failed?
        when now.difference(failed) < retryAfter) {
      return kept;
    }
    final server = _server;
    if (server == null && !ExternalAccess.allowed) return kept;
    final url = server?.origin.resolve(remote.path) ?? remote.source;
    try {
      final response = await (server?.client ?? _client)
          .get(
            url,
            headers: {
              'Accept': 'image/*',
              'User-Agent': ednaUserAgent,
              if (kept != null && etag != null) 'If-None-Match': etag,
            },
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 304 && kept != null) {
        await _keepMeta(meta, etag, now);
        _failed.remove(remote.path);
        return kept;
      }
      final bytes = response.bodyBytes;
      // By its first bytes: Frontier hands out its images as
      // `binary/octet-stream`.
      if (response.statusCode != 200 ||
          imageTypeOf(bytes) == null ||
          bytes.length > _maxBytes) {
        throw http.ClientException(
          'no image: HTTP ${response.statusCode} '
          '${response.headers['content-type']}',
          url,
        );
      }
      try {
        await image.parent.create(recursive: true);
        final tmp = File('${image.path}.tmp');
        await tmp.writeAsBytes(bytes);
        await tmp.rename(image.path);
        await _keepMeta(meta, response.headers['etag'], now);
      } on Object {
        // Not kept, then: it is fetched again next time.
      }
      _failed.remove(remote.path);
      return bytes;
    } on Exception {
      // Offline, timed out, refused: the kept image, if any.
      _failed[remote.path] = now;
      return kept;
    }
  }

  Future<void> _keepMeta(
    final File meta,
    final String? etag,
    final DateTime checked,
  ) async {
    try {
      await meta.parent.create(recursive: true);
      await meta.writeAsString(
        jsonEncode({
          'etag': ?etag,
          'checked': checked.toUtc().toIso8601String(),
        }),
      );
    } on Object {
      // Asked again next time.
    }
  }
}

/// The MIME type of an image by its first bytes (PNG, JPEG, WebP, GIF);
/// `null` for anything else.
String? imageTypeOf(final List<int> b) {
  bool starts(final List<int> m) {
    if (b.length < m.length) return false;
    for (var i = 0; i < m.length; i++) {
      if (b[i] != m[i]) return false;
    }
    return true;
  }

  if (starts([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (starts([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (starts([0x52, 0x49, 0x46, 0x46]) && b.length > 12 && b[8] == 0x57) {
    return 'image/webp';
  }
  if (starts([0x47, 0x49, 0x46])) return 'image/gif';
  return null;
}
