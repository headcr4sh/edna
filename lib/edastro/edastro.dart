import 'dart:math' as math;

import 'package:edna/codex/canonn_catalogue.dart' show CanonnEntry, canonnCodex;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/exploration/bio_catalogue.dart' show bioSpecies, bioSymbol;
import 'package:edna/galaxy_map/system_address.dart' show systemAddressJson;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/network/rate_limiter.dart' show RateLimiter;

/// EDAstro - Elite Dangerous Astrometrics, by CMDR Orvidius:
/// <https://edastro.com>. See `doc/edastro.md`.
const edastroSite = 'https://edastro.com';

/// Where its API answers: the same host as the website.
const edastroHost = 'edastro.com';

/// Keeps every request of E.D.N.A. to EDAstro - lookups and uploads - within
/// its limit of 100 requests in 15 minutes: two seconds apart, spread out
/// further as its `RateLimit-Remaining` runs low, see [RateLimiter].
final RateLimiter edastroLimiter = RateLimiter(
  'EDAstro',
  minGap: const Duration(seconds: 2),
);

/// The fields of a Galactic Exploration Catalog entry E.D.N.A. shows - and
/// keeps.
const edastroPoiFields = [
  'id',
  'name',
  'type',
  'summary',
  'poiUrl',
  'galMapSearch',
  'coordinates',
  'rating',
];

/// An entry of EDAstro's Galactic Exploration Catalog.
final class EdastroPoi {
  const EdastroPoi({
    required this.name,
    required this.url,
    this.type,
    this.summary,
    this.system,
    this.position,
    this.rating,
  });

  final String name;

  /// Its page at EDAstro.
  final Uri url;
  final String? type;
  final String? summary;

  /// The system it is in.
  final String? system;
  final ({double x, double y, double z})? position;

  /// The explorer rating the GEC gives it, 0 to 10.
  final double? rating;

  static EdastroPoi? tryFromJson(final Object? j) {
    if (j is! Map || j['name'] is! String) return null;
    final id = j['id'];
    final url =
        Uri.tryParse('${j['poiUrl'] ?? ''}') ??
        (id is num ? Uri.parse('$edastroSite/gec/view/$id') : null);
    if (url == null || !url.hasScheme) return null;
    final c = j['coordinates'];
    return EdastroPoi(
      name: j['name'] as String,
      url: url,
      type: j['type'] as String?,
      summary: j['summary'] as String?,
      system: j['galMapSearch'] as String?,
      position: c is List && c.length == 3 && c.every((v) => v is num)
          ? (
              x: (c[0] as num).toDouble(),
              y: (c[1] as num).toDouble(),
              z: (c[2] as num).toDouble(),
            )
          : null,
      rating: (j['rating'] as num?)?.toDouble(),
    );
  }

  /// The distance from ([x], [y], [z]) in light years, if its place is known.
  double? distanceFrom(final double x, final double y, final double z) {
    final p = position;
    if (p == null) return null;
    return math.sqrt(
      math.pow(p.x - x, 2) + math.pow(p.y - y, 2) + math.pow(p.z - z, 2),
    );
  }
}

/// A codex entry commanders reported to EDAstro in a system.
typedef EdastroCodexFind = ({String name, DateTime? reported});

/// An organism commanders reported to EDAstro on a body.
typedef EdastroOrganic = ({String species, DateTime? lastSeen});

final Map<String, CanonnEntry> _codexBySymbol = {
  for (final entry in canonnCodex.values) bioSymbol(entry.symbol): entry,
};

/// What EDAstro knows about one system: its entry in the Galactic Exploration
/// Catalog - or the nearest entry -, the codex entries and the organisms
/// commanders reported there.
final class EdastroSystem {
  const EdastroSystem({
    this.poi,
    this.nearest,
    this.codex = const [],
    this.organics = const {},
  });

  final EdastroPoi? poi;

  /// The nearest catalogued destination, when the system is not one.
  final EdastroPoi? nearest;

  final List<EdastroCodexFind> codex;

  /// Organisms by the name of their body.
  final Map<String, List<EdastroOrganic>> organics;

  bool get isEmpty =>
      poi == null && nearest == null && codex.isEmpty && organics.isEmpty;

  /// From the answer of the server, see `DirectFetchers`.
  factory EdastroSystem.fromJson(final Object? j) {
    if (j is! Map) return const EdastroSystem();
    final codex = <String, EdastroCodexFind>{};
    for (final c in j['codex'] is List ? j['codex'] as List : const []) {
      if (c is! Map || c['codexname'] is! String) continue;
      final symbol = bioSymbol('\$${c['codexname']}_Name;');
      final name =
          _codexBySymbol[symbol]?.name ??
          (c['codexname_local'] as String?) ??
          symbol;
      codex.putIfAbsent(
        name,
        () => (name: name, reported: DateTime.tryParse('${c['reportedOn']}')),
      );
    }
    final organics = <String, List<EdastroOrganic>>{};
    for (final p in j['planets'] is List ? j['planets'] as List : const []) {
      if (p is! Map || p['name'] is! String || p['organic'] is! List) continue;
      final found = [
        for (final o in p['organic'] as List)
          if (o is Map && (o['species'] ?? o['species_local']) != null)
            (
              species:
                  bioSpecies(o['species'] as String?)?.name ??
                  '${o['species_local'] ?? o['species']}',
              lastSeen: DateTime.tryParse('${o['lastSeen']}'),
            ),
      ];
      if (found.isNotEmpty) organics[p['name'] as String] = found;
    }
    return EdastroSystem(
      poi: EdastroPoi.tryFromJson(j['poi']),
      nearest: EdastroPoi.tryFromJson(j['nearest']),
      codex: codex.values.toList(),
      organics: organics,
    );
  }
}

/// What EDAstro knows about the system [systemAddress] at ([x], [y], [z]).
/// Servers ask EDAstro - unless the player switched it off - and clients
/// their server; both keep the answer for a while, see [RemoteData].
Future<EdastroSystem> fetchEdastroSystem(
  final int systemAddress, {
  final ({double x, double y, double z})? position,
  final RemoteData? data,
}) async {
  final answer = await (data ?? RemoteData.instance).get(
    DataKind.edastroSystem,
    {
      'systemAddress': systemAddressJson(systemAddress),
      if (position case final p?) ...{
        // A tenth of a light year is as exact as the game's own coordinates
        // are written, and keeps the cache key stable.
        'x': (p.x * 10).round() / 10,
        'y': (p.y * 10).round() / 10,
        'z': (p.z * 10).round() / 10,
      },
    },
  );
  return EdastroSystem.fromJson(answer);
}
