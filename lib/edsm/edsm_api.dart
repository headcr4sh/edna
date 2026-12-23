import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'dart:convert' show jsonDecode;
import 'dart:io' show File;

import 'package:edna/network/response_cache.dart'
    show Refused, ResponseCache, ednaDataFile, failureOf;
import 'package:edna/edsm/edsm_client.dart'
    show EdsmClient, edsmNearbyPath, redactError;
import 'package:edna/edsm/edsm_system_addresses.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/system_map/system_body.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

/// How long the bodies of a system are believed without asking EDSM again.
///
/// The bodies of a system hardly ever change - only when somebody scans one
/// nobody did before - and EDSM asks to be spared needless requests.
const Duration edsmCacheTtl = Duration(days: 7);
const _incompleteBodiesTtl = Duration(minutes: 15);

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
  const EdsmBodies(
    this.status, [
    this.bodies = const [],
    this.bodyCount,
    this.address,
  ]);

  final EdsmStatus status;
  final List<SystemBody> bodies;
  final int? bodyCount;
  final int? address;
}

/// A station of a system, as EDSM lists it.
final class EdsmStation {
  const EdsmStation({required this.name, this.type, this.distanceLs});

  final String name;

  /// E.g. `Coriolis Starport`, `Fleet Carrier`, `Odyssey Settlement`.
  final String? type;

  /// How far from the arrival star, in light seconds.
  final double? distanceLs;
}

/// The public EDSM API, <https://www.edsm.net/en/api-system-v1>.
///
/// Bodies are asked for once per system and kept in [EdsmCache]: a fresh
/// cached answer is used without a request, and when EDSM cannot be reached an
/// outdated one is better than none (reported as [EdsmStatus.stale]).
class EdsmApi {
  EdsmApi({
    final http.Client? client,
    final ResponseCache? cache,
    this._host = 'www.edsm.net',
  }) : _client = client is EdsmClient ? client : EdsmClient(client),
       _cache = cache ?? EdsmCache();

  final http.Client _client;
  final ResponseCache _cache;
  final String _host;

  /// Resolve the game BodyID from the exact entry being removed. A failed
  /// station update leaves the cache entry available for a retry.
  Future<bool> deleteCachedBody(
    String systemName,
    int edsmId, {
    int? address,
    required Future<void> Function(int address, int bodyId) detachStations,
  }) => _cache.edit('bodies:${systemName.toLowerCase()}', (answer) async {
    final system = edsmSystemAddress(answer['id64']) ?? address;
    if (address != null && system != address) return false;
    final bodies = answer['bodies'];
    if (bodies is! List) return false;
    final index = bodies.indexWhere((b) => b is Map && b['id'] == edsmId);
    if (index < 0) return false;
    final body = bodies.removeAt(index) as Map;
    final id = body['bodyId'];
    if (system != null && id is int && id >= 0) {
      await detachStations(system, id);
    }
    return true;
  });

  /// Reread an edited preview without requesting another copy from EDSM.
  Future<EdsmBodies> cachedBodies(String systemName) async {
    final entry = await _cache.readEntry(
      'bodies:${systemName.toLowerCase()}',
      maxAge: const Duration(days: 3650),
    );
    if (entry == null) return const EdsmBodies(EdsmStatus.unavailable);
    final stale = DateTime.now().difference(entry.at) >= edsmCacheTtl;
    return _parse(entry.body, stale ? EdsmStatus.stale : EdsmStatus.ok);
  }

  /// The bodies of the system called [systemName].
  Future<EdsmBodies> bodies(final String systemName) async {
    ExternalAccess.require('EDSM');
    final key = 'bodies:${systemName.toLowerCase()}';
    final fresh = await _cache.readEntry(key);
    if (fresh != null) {
      final cached = _parse(fresh.body, EdsmStatus.ok);
      // An upload may fill a gap much sooner than a complete list changes.
      final listed = cached.bodies.where((final b) => b.countsForDiscovery);
      final incomplete =
          listed.isEmpty || (cached.bodyCount ?? 0) > listed.length;
      if (cached.status != EdsmStatus.unavailable &&
          (!incomplete ||
              DateTime.now().difference(fresh.at) <= _incompleteBodiesTtl)) {
        return cached;
      }
    }
    try {
      final decoded = await _fetch(
        key,
        edsmCacheTtl,
        Uri.https(_host, '/api-system-v1/bodies', {'systemName': systemName}),
        const Duration(seconds: 20),
      );
      // Unknown systems are answered with `[]` or `{}`; remember that, too.
      final body = switch (decoded) {
        final Map<String, Object?> map => map,
        final List<Object?> list when list.isEmpty => <String, Object?>{},
        _ => throw const FormatException('Unexpected EDSM bodies response'),
      };
      final answer = _parse(body, EdsmStatus.ok);
      if (answer.status == EdsmStatus.unavailable) {
        throw const FormatException('Unexpected EDSM bodies response');
      }
      await _cache.write(key, body);
      return answer;
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: bodies of $systemName: ${redactError(error)}');
      final stale = await _cache.read(key, maxAge: const Duration(days: 3650));
      return stale == null
          ? const EdsmBodies(EdsmStatus.unavailable)
          : _parse(stale, EdsmStatus.stale);
    }
  }

  /// The [limit] systems nearest to the system called [systemName] which EDSM
  /// knows within [radius] light years (at most 100) of it, nearest first;
  /// kept in [EdsmCache] like the bodies. Empty if EDSM does not know the system or cannot be reached.
  Future<List<GalaxySystem>> nearby(
    final String systemName, {
    final int radius = 100,
    final int limit = 400,
  }) async {
    ExternalAccess.require('EDSM');
    final oldKey = 'sphere:${systemName.toLowerCase()}:$radius';
    final coordinatesKey = '$oldKey:id64';
    final key = '$coordinatesKey:primaryStar';
    // EDSM sorts the systems of a sphere by their x coordinate, not by their
    // distance: the first few hundred are not the nearest but a slice at one
    // side of the sphere. Thousands of systems lie within 100 ly.
    List<Map<String, dynamic>> nearest(final Object? list) {
      final systems = [
        if (list is List)
          for (final s in list)
            if (s is Map<String, dynamic> &&
                s['distance'] is num &&
                !edsmExcludedSystemAddresses.contains(
                  edsmSystemAddress(s['id64']),
                ))
              s,
      ]..sort((a, b) => (a['distance'] as num).compareTo(b['distance'] as num));
      return systems.take(limit).toList();
    }

    List<GalaxySystem> parse(final Map<String, Object?> body) => [
      for (final s in nearest(body['systems'])) ?GalaxySystem.fromEdsm(s),
    ];

    final fresh = await _cache.read(key);
    if (fresh != null) return parse(fresh);
    try {
      final decoded = await _fetch(
        key,
        edsmCacheTtl,
        Uri.https(_host, edsmNearbyPath, {
          'systemName': systemName,
          'radius': '$radius',
          'showCoordinates': '1',
          'showId': '1',
          'showPrimaryStar': '1',
        }),
        const Duration(seconds: 30),
      );
      // The answer is a list, and `{}` for unknown systems; the cache keeps
      // objects - and only the systems which are shown.
      final body = <String, Object?>{'systems': nearest(decoded)};
      await _cache.write(key, body);
      return parse(body);
    } on Object catch (error) {
      debugPrint(
        'E.D.N.A. EDSM: systems near $systemName: ${redactError(error)}',
      );
      const staleAge = Duration(days: 3650);
      final stale =
          await _cache.read(key, maxAge: staleAge) ??
          await _cache.read(coordinatesKey, maxAge: staleAge) ??
          await _cache.read(oldKey, maxAge: staleAge);
      return stale == null ? const [] : parse(stale);
    }
  }

  /// The stations of the system called [systemName] which have a market, as
  /// EDSM lists them (`api-system-v1/stations`); kept for a day. Empty if EDSM
  /// knows none, `null` if it cannot be reached.
  Future<List<EdsmStation>?> marketStations(final String systemName) async {
    final body = await _cached(
      'stations:${systemName.toLowerCase()}',
      const Duration(days: 1),
      Uri.https(_host, '/api-system-v1/stations', {'systemName': systemName}),
      (final decoded) => decoded is Map<String, Object?> ? decoded : null,
    );
    if (body == null) return null;
    final list = body['stations'];
    return [
      if (list is List)
        for (final s in list)
          if (s is Map<String, dynamic> &&
              s['haveMarket'] == true &&
              s['name'] is String)
            EdsmStation(
              name: s['name'] as String,
              type: s['type'] is String ? s['type'] as String : null,
              distanceLs: s['distanceToArrival'] is num
                  ? (s['distanceToArrival'] as num).toDouble()
                  : null,
            ),
    ];
  }

  /// What the market of [stationName] in [systemName] trades, as EDSM last
  /// heard (`api-system-v1/stations/market`); kept for an hour - prices
  /// change. `null` if EDSM knows nothing or cannot be reached.
  Future<List<Map<String, dynamic>>?> market(
    final String systemName,
    final String stationName,
  ) async {
    final body = await _cached(
      'market:${systemName.toLowerCase()}:${stationName.toLowerCase()}',
      const Duration(hours: 1),
      Uri.https(_host, '/api-system-v1/stations/market', {
        'systemName': systemName,
        'stationName': stationName,
      }),
      (final decoded) => decoded is Map<String, Object?> ? decoded : null,
    );
    final list = body?['commodities'];
    if (list is! List) return null;
    return [
      for (final c in list)
        if (c is Map<String, dynamic>) c,
    ];
  }

  /// The answer of [uri], kept under [key] for [maxAge]; an outdated answer
  /// when EDSM cannot be reached, `null` without any. [accept] turns the
  /// decoded answer into what is kept, `null` for answers not worth keeping.
  Future<Map<String, Object?>?> _cached(
    final String key,
    final Duration maxAge,
    final Uri uri,
    final Map<String, Object?>? Function(Object? decoded) accept,
  ) async {
    ExternalAccess.require('EDSM');
    final fresh = await _cache.read(key, maxAge: maxAge);
    if (fresh != null) return fresh;
    try {
      final decoded = await _fetch(
        key,
        maxAge,
        uri,
        const Duration(seconds: 20),
      );
      final body = accept(decoded) ?? <String, Object?>{};
      await _cache.write(key, body);
      return body;
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: ${uri.path} $key: ${redactError(error)}');
      return _cache.read(key, maxAge: const Duration(days: 3650));
    }
  }

  /// The decoded answer of [uri], asked for [key]. A refusal of EDSM is kept
  /// like an answer, for [maxAge], and EDSM not asked again meanwhile: it
  /// throws [Refused] without a request.
  Future<Object?> _fetch(
    final String key,
    final Duration maxAge,
    final Uri uri,
    final Duration timeout,
  ) async {
    if (await _cache.refusal(key, maxAge: maxAge) case final status?) {
      throw Refused(status, 'EDSM refused it before ($status)');
    }
    final response = await _client
        // Generic on purpose: nothing about the player goes to EDSM.
        .get(uri, headers: {'User-Agent': ednaUserAgent})
        .timeout(timeout);
    if (response.statusCode != 200) {
      final failure = failureOf(
        uri,
        response.statusCode,
        'EDSM answered ${response.statusCode}',
      );
      if (failure is Refused) await _cache.refuse(key, failure.status);
      throw failure;
    }
    return jsonDecode(response.body);
  }

  EdsmBodies _parse(final Map<String, Object?> body, final EdsmStatus status) {
    if (body.isEmpty) {
      return EdsmBodies(
        status == EdsmStatus.ok ? EdsmStatus.notKnown : EdsmStatus.unavailable,
      );
    }
    final list = body['bodies'];
    if (list is! List || body['name'] is! String) {
      return const EdsmBodies(EdsmStatus.unavailable);
    }
    final count = body['bodyCount'];
    return EdsmBodies(
      status,
      [
        for (final b in list)
          if (b is Map<String, dynamic>) ?SystemBody.fromEdsm(b),
      ],
      count is int && count > 0 ? count : null,
      edsmSystemAddress(body['id64']),
    );
  }

  void close() => _client.close();
}
