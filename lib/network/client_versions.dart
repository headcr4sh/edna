import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show File;

import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:edna/version.dart' show ednaUserAgent, ednaVersion;
import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:pub_semver/pub_semver.dart' show Version;

/// The kill switch: which versions of E.D.N.A. may run at all - and which is
/// the latest stable one, see [newer].
///
/// The developers publish the lowest version allowed (`minimum`, compared by
/// [Semantic Versioning](https://semver.org)) and versions switched off
/// (`disabled`) at [ExternalAccess.killSwitchUrl]. A version which misbehaves - which
/// asks a service too often, say - can so be switched off in every
/// installation. A switched off version starts nothing and sends nothing
/// (see [ExternalAccess.disabled]); it only asks again whether it is still
/// switched off.
///
/// The answer is kept on disk ([file]) and asked again once it is older than
/// [maxAge]: at startup, then every hour while running. If it cannot be
/// fetched, the last answer stands; without any, E.D.N.A. runs.
class ClientVersions {
  ClientVersions({
    final http.Client? client,
    final File Function()? file,
    final DateTime Function()? clock,
    this.version = ednaVersion,
  }) : _client = LoggingClient(client ?? http.Client()),
       _file = file ?? (() => ednaDataFile('client-versions.json')),
       _now = clock ?? DateTime.now;

  static final ClientVersions instance = ClientVersions();

  /// How long an answer is believed.
  static const Duration maxAge = Duration(hours: 12);

  final http.Client _client;
  final File Function() _file;
  final DateTime Function() _now;

  /// The version of this E.D.N.A.
  final String version;

  /// Whether this version is switched off.
  final ValueNotifier<bool> blocked = ValueNotifier(false);

  /// The latest stable version (`latest`), if it is newer than this one;
  /// `null` otherwise, see `UpdateBanner`.
  final ValueNotifier<String?> newer = ValueNotifier(null);

  /// The newer version whose banner the player dismissed while E.D.N.A.
  /// runs: not kept, so that the next start tells again and no update is
  /// missed.
  final ValueNotifier<String?> dismissed = ValueNotifier(null);

  Timer? _timer;

  /// Reads the answer kept on disk, fetches a new one if it is older than
  /// [maxAge], and switches E.D.N.A. off if it says so.
  Future<void> check() async {
    var kept = _read();
    final fetchedAt = DateTime.tryParse('${kept?['fetched']}');
    if (fetchedAt == null || _now().difference(fetchedAt) >= maxAge) {
      kept = await _fetch() ?? kept;
    }
    if (kept != null) newer.value = newerThan(kept, version);
    if (kept != null && isBlocked(kept, version) && !blocked.value) {
      app.log(
        'E.D.N.A. $version is switched off by its developers.',
        name: 'client-versions',
      );
      ExternalAccess.disabled = true;
      blocked.value = true;
    }
  }

  /// Checks again every hour, see [check].
  void watch() {
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(hours: 1),
      (_) => unawaited(check()),
    );
  }

  Map<String, dynamic>? _read() {
    try {
      final decoded = jsonDecode(_file().readAsStringSync());
      return decoded is Map<String, dynamic> ? decoded : null;
    } on Object {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetch() async {
    try {
      final response = await _client
          .get(
            ExternalAccess.killSwitchUrl,
            headers: {'User-Agent': ednaUserAgent},
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      final kept = {...decoded, 'fetched': _now().toUtc().toIso8601String()};
      final file = _file();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode(kept));
      return kept;
    } on Object catch (error) {
      app.log(
        'Which versions may run is not known: $error',
        name: 'client-versions',
      );
      return null;
    }
  }

  /// Whether [answer] switches [version] off: lower than its `minimum`, or
  /// one of its `disabled`. A version which is no Semantic Version - one
  /// built without a version - is never switched off, nor by entries which
  /// are none.
  @visibleForTesting
  static bool isBlocked(
    final Map<String, dynamic> answer,
    final String version,
  ) {
    final current = _parse(version);
    if (current == null) return false;
    final minimum = _parse(answer['minimum']);
    if (minimum != null && current < minimum) return true;
    final disabled = answer['disabled'];
    return disabled is List && disabled.any((final v) => _parse(v) == current);
  }

  /// The `latest` version of [answer], if it is newer than [version] by
  /// Semantic Versioning; `null` otherwise, and for a [version] which is
  /// none (a build without a version).
  @visibleForTesting
  static String? newerThan(
    final Map<String, dynamic> answer,
    final String version,
  ) {
    final current = _parse(version);
    final latest = _parse(answer['latest']);
    return current != null && latest != null && latest > current
        ? '$latest'
        : null;
  }

  static Version? _parse(final Object? value) {
    if (value is! String) return null;
    try {
      return Version.parse(value.trim());
    } on FormatException {
      return null;
    }
  }
}
