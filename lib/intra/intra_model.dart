/// The address of the I.N.T.R.A. API, see <https://iniv.space/intra/api/>.
///
/// I.N.T.R.A. ("Tactical Reconnaissance Analysis") finds places for bounty
/// hunting: a *Shop* - a system whose factions hand out bounty-hunting
/// missions - and an *Arena* - a system with pirates to hunt, ideally at a
/// Compromised Nav Beacon or a Resource Extraction Site. Its data comes from
/// EDDN and from its own EDMC plugin, and changes daily.
const String intraApiUrl = 'https://iniv.space/intra/api/';

/// The page of I.N.T.R.A. for players, credited where its results are shown.
const String intraUrl = 'https://iniv.space/intra/';

/// How far, in light years, the player may move from where a search with
/// the radius [maxLy] was made before it is made again: a quarter of the
/// radius, 50 ly when it has none. The data changes only hourly, and the
/// results of a place close by are much the same.
double intraSearchAgainLy(final double? maxLy) => (maxLy ?? 200) / 4;

/// What to look for at I.N.T.R.A.
enum IntraMode {
  /// Shops together with the Arenas their missions point at.
  shopAndArena,

  /// Shops only: many mission-giving factions, no combat constraints.
  shop,

  /// Arenas only: where to hunt.
  arena,
}

/// A question to I.N.T.R.A., see [toJson] for the request it becomes.
final class IntraQuery {
  const IntraQuery({
    this.mode = IntraMode.shopAndArena,
    this.x,
    this.y,
    this.z,
    this.maxLy,
    this.minFactions,
    this.requireCnb = false,
    this.limit = 25,
  });

  final IntraMode mode;

  /// The place results are near, in light years - usually where the player is.
  final double? x, y, z;

  /// How far from that place results may be, `null` for no limit.
  final double? maxLy;

  /// How many factions offering bounty-hunting missions a Shop has at least.
  final int? minFactions;

  /// Whether an Arena must have a Compromised Nav Beacon (in the game of
  /// today, Elite 4.0).
  final bool requireCnb;

  /// How many results, 1 to 99.
  final int limit;

  bool get hasReference => x != null && y != null && z != null;

  /// The request object of version 1 of the API.
  Map<String, Object?> toJson() => {
    'ver': 1,
    'lim': limit.clamp(1, 99),
    if (hasReference) 'ref': {'x': x, 'y': y, 'z': z, 'max': ?maxLy},
    if (mode != IntraMode.arena)
      'shop': {
        if (minFactions != null) 'fac': {'all': minFactions},
      },
    if (mode != IntraMode.shop) 'arena': {if (requireCnb) 'cnb4': 1},
  };
}

/// What I.N.T.R.A. knows about Resource Extraction Sites of one kind.
final class IntraRes {
  const IntraRes({required this.present, this.distanceLs, this.body});

  /// `true` if there is one, `false` if there is none, `null` if unknown.
  final bool? present;

  /// How far from the arrival star, in light seconds, if known.
  final int? distanceLs;

  /// The body it is at, e.g. `A 4`.
  final String? body;

  static IntraRes fromJson(final Object? json) {
    if (json is! Map) return const IntraRes(present: null);
    final c = json['c'];
    final d = json['d'];
    final b = json['b'];
    return IntraRes(
      present: c is num ? (c < 0 ? null : c > 0) : null,
      distanceLs: d is num && d >= 0 ? d.toInt() : null,
      // A leading `+` marks a site whose place is only known by its ring.
      body: b is String && b.isNotEmpty ? b.replaceFirst('+', '') : null,
    );
  }
}

/// A system as I.N.T.R.A. describes it. Missing values are `null`.
final class IntraSystem {
  const IntraSystem({
    required this.name,
    this.address,
    this.distanceLy,
    this.population,
    this.power,
    this.starportLs,
    this.outpostLs,
    this.factions,
    this.factionsByAllegiance = const {},
    this.compromisedNavBeacon,
    this.ringLs,
    this.ringBody,
    this.res = const {},
    this.factionsUpdated,
  });

  final String name;

  /// The `SystemAddress` of the game.
  final int? address;

  /// How far from the reference of the query, in light years.
  final double? distanceLy;
  final int? population;

  /// The Powerplay power of the system.
  final String? power;

  /// How far the nearest starport and outpost are from the arrival star, in
  /// light seconds.
  final int? starportLs, outpostLs;

  /// How many factions offer bounty-hunting missions (anarchies never do).
  final int? factions;

  /// [factions] by allegiance: `Empire`, `Alliance`, `Federation`,
  /// `Independent`.
  final Map<String, int> factionsByAllegiance;

  /// Whether the Nav Beacon is compromised, `null` if unknown.
  final bool? compromisedNavBeacon;

  /// The nearest planetary ring, in light seconds, and its body.
  final int? ringLs;
  final String? ringBody;

  /// The Resource Extraction Sites by kind: `Hazardous`, `High`, `Medium`,
  /// `Low`.
  final Map<String, IntraRes> res;

  /// When the factions were last reported.
  final DateTime? factionsUpdated;

  static IntraSystem? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    int? n(final Object? v) => v is num && v >= 0 ? v.toInt() : null;
    String? s(final Object? v) => v is String && v.isNotEmpty ? v : null;
    DateTime? t(final Object? v) => v is num && v > 0
        ? DateTime.fromMillisecondsSinceEpoch(v.toInt() * 1000, isUtc: true)
        : null;
    final fac = json['fac'];
    final cnb = json['cnb4'];
    final ref = json['ref_d'];
    return IntraSystem(
      name: json['name'] as String,
      address: n(json['addr']),
      distanceLy: ref is num && ref >= 0 ? ref.toDouble() : null,
      population: n(json['pop']),
      power: s(json['pow']),
      starportLs: n(json['port_d']),
      outpostLs: n(json['post_d']),
      factions: fac is Map ? n(fac['all']) : null,
      factionsByAllegiance: {
        if (fac is Map)
          for (final (key, name) in const [
            ('e', 'Empire'),
            ('a', 'Alliance'),
            ('f', 'Federation'),
            ('i', 'Independent'),
          ])
            if (n(fac[key]) case final count? when count > 0) name: count,
      },
      compromisedNavBeacon: cnb is num ? (cnb < 0 ? null : cnb > 0) : null,
      ringLs: n(json['ring_d']),
      ringBody: s(json['ring_b']),
      res: {
        for (final (key, name) in const [
          ('haz', 'Hazardous'),
          ('hi', 'High'),
          ('med', 'Medium'),
          ('low', 'Low'),
        ])
          name: IntraRes.fromJson(json[key]),
      },
      factionsUpdated: t(json['fac_t']),
    );
  }
}

/// One result: a Shop, an Arena, or a Shop with the Arena its missions point
/// at.
final class IntraResult {
  const IntraResult({this.shop, this.arena});

  final IntraSystem? shop;
  final IntraSystem? arena;

  /// The results of an answer of the API, best first; throws [IntraException]
  /// if I.N.T.R.A. says something went wrong.
  static List<IntraResult> listFromJson(final Object? json) {
    if (json is! Map) throw const IntraException('No answer');
    if (json['ok'] != 1) {
      throw IntraException('${json['msg'] ?? 'Error'}');
    }
    final body = json['body'];
    return [
      if (body is List)
        for (final item in body)
          if (item is Map)
            if (IntraResult(
                  shop: IntraSystem.tryFromJson(item['shop']),
                  arena: IntraSystem.tryFromJson(item['arena']),
                )
                case final result
                when result.shop != null || result.arena != null)
              result,
    ];
  }
}

/// I.N.T.R.A. answered, but not with results.
final class IntraException implements Exception {
  const IntraException(this.message);
  final String message;

  @override
  String toString() => 'I.N.T.R.A.: $message';
}
