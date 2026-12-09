import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:typed_data' show Uint8List;

import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' show join;

/// The logos of the [emergencyServices], fetched from the groups' websites
/// and kept on disk: a logo is believed for [maxAge] without asking; after
/// that the website is asked whether it changed (`If-None-Match` with the
/// ETag it gave), and only a changed logo is downloaded again.
///
/// A website which does not answer is asked again after [retryAfter] at the
/// earliest; meanwhile the logo kept last is used, however old.
class LogoCache {
  LogoCache({
    required this.directory,
    http.Client? client,
    DateTime Function()? now,
  }) : _client = LoggingClient(client ?? http.Client()),
       _now = now ?? DateTime.now;

  /// The logos of this app, in `logos` next to its other data.
  static final LogoCache instance = LogoCache(
    directory: () => Directory(ednaDataFile('logos').path),
  );

  static const maxAge = Duration(hours: 24);
  static const retryAfter = Duration(minutes: 15);

  /// No logo is that large; anything larger is not one.
  static const _maxBytes = 4 * 1024 * 1024;

  final Directory Function() directory;
  final http.Client _client;
  final DateTime Function() _now;

  final Map<EmergencyServiceId, Future<Uint8List?>> _pending = {};
  final Map<EmergencyServiceId, DateTime> _failed = {};

  /// The logo of [service], `null` if there is none to be had.
  Future<Uint8List?> logo(final EmergencyService service) {
    final pending = _pending[service.id];
    if (pending != null) return pending;
    final future = _load(service);
    _pending[service.id] = future;
    return future.whenComplete(() => _pending.remove(service.id));
  }

  Future<Uint8List?> _load(final EmergencyService service) async {
    final dir = directory();
    final image = File(join(dir.path, '${service.id.name}.img'));
    final meta = File(join(dir.path, '${service.id.name}.json'));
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
      if (!age.isNegative && age < maxAge) return kept;
    }
    if (_failed[service.id] case final failed?
        when now.difference(failed) < retryAfter) {
      return kept;
    }
    try {
      final response = await _client
          .get(
            service.logo,
            headers: {
              'Accept': 'image/*',
              if (kept != null && etag != null) 'If-None-Match': etag,
            },
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 304 && kept != null) {
        await _keepMeta(meta, etag, now);
        _failed.remove(service.id);
        return kept;
      }
      final type = response.headers['content-type'] ?? '';
      final bytes = response.bodyBytes;
      if (response.statusCode != 200 ||
          !type.startsWith('image/') ||
          bytes.isEmpty ||
          bytes.length > _maxBytes) {
        throw http.ClientException(
          'no logo: HTTP ${response.statusCode} $type',
          service.logo,
        );
      }
      try {
        await dir.create(recursive: true);
        final tmp = File('${image.path}.tmp');
        await tmp.writeAsBytes(bytes);
        await tmp.rename(image.path);
        await _keepMeta(meta, response.headers['etag'], now);
      } on Object {
        // Not kept, then: it is fetched again next time.
      }
      _failed.remove(service.id);
      return bytes;
    } on Exception {
      // Offline, timed out, refused: the kept logo, if any.
      _failed[service.id] = now;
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
