import 'dart:convert' show jsonDecode;
import 'dart:io' show File;

import 'package:edna/network/response_cache.dart'
    show ResponseCache, ednaDataFile;
import 'package:edna/system_map/system_body.dart';
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

/// How long the bodies of a system are believed without asking EDSM again.
///
/// The bodies of a system hardly ever change - only when somebody scans one
/// nobody did before - and EDSM asks to be spared needless requests.
const Duration edsmCacheTtl = Duration(days: 7);

/// Where the file of [EdsmCache] is looked for; variable for tests.
File Function() edsmCacheFile = () => ednaDataFile('edsm_cache.db');

/// What EDSM answered, kept between runs in SQLite - see [ResponseCache].
class EdsmCache extends ResponseCache {
  static final EdsmCache _instance = EdsmCache._internal();

  factory EdsmCache() => _instance;

  EdsmCache._internal()
    : super(
        file: () => edsmCacheFile(),
        maxAge: edsmCacheTtl,
        table: 'edsm_response',
      );
}

/// The bodies EDSM knows of one system.
final class EdsmBodies {
  const EdsmBodies(this.status, [this.bodies = const [], this.bodyCount]);

  final EdsmStatus status;
  final List<SystemBody> bodies;
  final int? bodyCount;
}

/// The public EDSM API, <https://www.edsm.net/en/api-system-v1>.
///
/// Bodies are asked for once per system and kept in [EdsmCache]: a fresh
/// cached answer is used without a request, and when EDSM cannot be reached an
/// outdated one is better than none (reported as [EdsmStatus.stale]).
class EdsmApi {
  EdsmApi({final http.Client? client, final ResponseCache? cache})
    : _client = client ?? http.Client(),
      _cache = cache ?? EdsmCache();

  final http.Client _client;
  final ResponseCache _cache;

  static const _host = 'www.edsm.net';

  /// The bodies of the system called [systemName].
  Future<EdsmBodies> bodies(final String systemName) async {
    final key = 'bodies:${systemName.toLowerCase()}';
    final fresh = await _cache.read(key);
    if (fresh != null) {
      return _parse(fresh, EdsmStatus.ok);
    }
    try {
      final response = await _client
          .get(
            Uri.https(_host, '/api-system-v1/bodies', {
              'systemName': systemName,
            }),
            // Generic on purpose: nothing about the player goes to EDSM.
            headers: {'User-Agent': 'E.D.N.A./$ednaVersion'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw http.ClientException('EDSM answered ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      // Unknown systems are answered with `[]` or `{}`; remember that, too.
      final body = decoded is Map<String, Object?>
          ? decoded
          : <String, Object?>{};
      await _cache.write(key, body);
      return _parse(body, EdsmStatus.ok);
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: bodies of $systemName: $error');
      final stale = await _cache.read(key, maxAge: const Duration(days: 3650));
      return stale == null
          ? const EdsmBodies(EdsmStatus.unavailable)
          : _parse(stale, EdsmStatus.stale);
    }
  }

  EdsmBodies _parse(final Map<String, Object?> body, final EdsmStatus status) {
    final list = body['bodies'];
    if (list is! List || body['name'] == null) {
      return const EdsmBodies(EdsmStatus.notKnown);
    }
    return EdsmBodies(status, [
      for (final b in list)
        if (b is Map<String, dynamic>)
          if (SystemBody.fromEdsm(b) case final body?) body,
    ], body['bodyCount'] as int?);
  }

  void close() => _client.close();
}
