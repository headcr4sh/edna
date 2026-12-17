import 'dart:convert';
import 'dart:math' as math;

/// Estimated probabilities of at least one match anywhere in the system.
/// These categories can overlap, so their probabilities do not sum to one.
class HonkPrediction {
  /// At least one Earthlike body.
  final double elw;

  /// At least one planet with TerraformState equal to Terraformable.
  final double terraformable;

  /// At least one Water world, including terraformable water worlds.
  final double water;

  /// At least one Ammonia world. Absent only on messages from older clients.
  final double? ammonia;

  /// An Earth-like body with rings of its own, when eligible for prediction.
  final double? ringedElw;

  /// An Earth-like body orbiting a planet, when eligible for prediction.
  final double? elwMoon;

  const HonkPrediction._(
    this.elw,
    this.terraformable,
    this.water,
    this.ammonia,
    this.ringedElw,
    this.elwMoon,
  );

  /// Encodes the scores for paired clients and persisted visit state.
  Map<String, double> toJson() => {
    'elw': elw,
    'terraformable': terraformable,
    'water': water,
    if (ammonia case final double value) 'ammonia': value,
    if (ringedElw case final double value) 'ringedElw': value,
    if (elwMoon case final double value) 'elwMoon': value,
  };

  /// Older peers can omit newer scores. Neither subtype can exceed the
  /// probability of an Earth-like world anywhere in the system.
  static HonkPrediction? tryFromJson(Object? json) {
    if (json is! Map) return null;
    double? score(String key) {
      final value = json[key];
      return value is num && value >= 0 && value <= 1 ? value.toDouble() : null;
    }

    final elw = score('elw'),
        terra = score('terraformable'),
        water = score('water'),
        ammonia = score('ammonia'),
        ringed = score('ringedElw'),
        moon = score('elwMoon');
    if (elw == null || terra == null || water == null) return null;
    if (json.containsKey('ammonia') && ammonia == null) return null;
    if (json.containsKey('ringedElw') && (ringed == null || ringed > elw)) {
      return null;
    }
    if (json.containsKey('elwMoon') && (moon == null || moon > elw)) {
      return null;
    }
    return HonkPrediction._(elw, terra, water, ammonia, ringed, moon);
  }
}

/// Offline inference from decoded journal events. Load once and reuse.
class HonkModel {
  final List<dynamic> _elw;
  final List<dynamic> _terraformable;
  final List<dynamic> _water;
  final List<dynamic> _ammonia;
  final List<dynamic> _ringedElwConditional;
  final List<dynamic> _ringedElwDirect;
  final List<dynamic> _elwMoonConditional;

  HonkModel._(
    this._elw,
    this._terraformable,
    this._water,
    this._ammonia,
    this._ringedElwConditional,
    this._ringedElwDirect,
    this._elwMoonConditional,
  );

  /// Decodes the text from the bundled honk-model.json asset.
  factory HonkModel.fromJson(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    if (data['format'] != 'edmap-honk-v3' ||
        data['features'] != honkFeatureCount) {
      throw const FormatException('Incompatible honk model');
    }

    List<dynamic> forest(String key) {
      final trees = data[key];
      if (trees is! List || trees.isEmpty) {
        throw FormatException('Missing forest for $key');
      }
      return trees;
    }

    return HonkModel._(
      forest('elw'),
      forest('terraformable'),
      forest('water'),
      forest('ammonia'),
      forest('ringedElwConditional'),
      forest('ringedElwDirect'),
      forest('elwMoonConditional'),
    );
  }

  /// Scores one FSSDiscoveryScan and the surrounding journal events in arrival
  /// order. Returns null when there is no eligible star scan yet.
  /// Pass the [planetsBeforeHonk] IDs in addition to the scan timestamps,
  /// since the game can emit several events within the same second.
  /// Throws FormatException for a malformed honk or required numeric input.
  HonkPrediction? predict({
    required Map<String, dynamic> honk,
    required Iterable<Map<String, dynamic>> scans,
    Set<int> planetsBeforeHonk = const {},
  }) {
    final inputs = _honkInputs(honk, scans, planetsBeforeHonk);
    if (inputs == null) return null;
    return _score(inputs.row, predictSubtypes: inputs.predictSubtypes);
  }

  HonkPrediction _score(List<double> row, {required bool predictSubtypes}) {
    final elw = _probability(_elw, row);
    double? ringed, moon;
    if (predictSubtypes) {
      // Conditional forests were trained on systems containing an Earth-like.
      // For rings, validation favoured blending with a direct estimate trained
      // on all eligible systems. Cap that estimate before averaging.
      final conditional = elw * _probability(_ringedElwConditional, row);
      final direct = math.min(elw, _probability(_ringedElwDirect, row));
      ringed = (conditional + direct) / 2;
      moon = elw * _probability(_elwMoonConditional, row);
    }
    return HonkPrediction._(
      elw,
      _probability(_terraformable, row),
      _probability(_water, row),
      _probability(_ammonia, row),
      ringed,
      moon,
    );
  }

  /// A split stores [feature, threshold, missingGoesLeft, left, right].
  /// Each numeric leaf adds to log odds. The initial bias is already included.
  static double _probability(List<dynamic> trees, List<double> row) {
    var sum = 0.0;
    for (final tree in trees) {
      dynamic node = tree;
      while (node is List) {
        final value = row[node[0] as int];
        final left = value.isNaN ? node[2] as bool : value <= (node[1] as num);
        node = node[left ? 3 : 4];
      }
      sum += node as num;
    }
    return 1 / (1 + math.exp(-sum));
  }
}

/// The training exporter and the app share this exact feature implementation.
const honkFeatureCount = 32 + 5 * _starWidth + 36 + 4 * _orbitWidth + 4;

/// Companions and their orbital parents can follow the honk in the journal.
const honkScanDelay = Duration(seconds: 5);

const _starWidth = 44;
const _orbitWidth = 10;
const _au = 149597870700.0;
typedef _Event = Map<String, dynamic>;

/// Distant companions often arrive as Detailed immediately after discovery.
bool isHonkStar(Map<String, dynamic> event) =>
    const {'AutoScan', 'Detailed', 'Basic'}.contains(event['ScanType']) &&
    event['StarType'] is String &&
    (event['StarType'] as String).isNotEmpty;

/// Accept stellar measurements and nearby objects scanned automatically.
/// Manual planet scans belong to the subsequent FSS survey.
bool isHonkScan(Map<String, dynamic> event) {
  final id = event['BodyID'];
  if (id is! int || id < 0) return false;
  if (event['event'] == 'ScanBaryCentre') return true;
  if (event['event'] != 'Scan') return false;
  if (isHonkStar(event)) return true;
  if (event['ScanType'] != 'AutoScan') return false;
  final planet = event['PlanetClass'];
  final name = event['BodyName'];
  return (planet is String && planet.isNotEmpty) ||
      (name is String && name.contains('Belt Cluster'));
}

/// Use a single visit's journal records in arrival order. Repeated scans of
/// a body retain the first measurement inside the discovery window.
List<double>? honkFeatures({
  required Map<String, dynamic> honk,
  required Iterable<Map<String, dynamic>> scans,
  Set<int> planetsBeforeHonk = const {},
}) => _honkInputs(honk, scans, planetsBeforeHonk)?.row;

/// Determine eligibility from the same deduplicated scans as the features.
({List<double> row, bool predictSubtypes})? _honkInputs(
  _Event honk,
  Iterable<_Event> scans,
  Set<int> planetsBeforeHonk,
) {
  final time = DateTime.tryParse('${honk['timestamp']}');
  final id = honk['SystemAddress'];
  final bodies = honk['BodyCount'];
  if (honk['event'] != 'FSSDiscoveryScan' ||
      time == null ||
      id == null ||
      bodies is! int ||
      bodies < 1) {
    throw const FormatException('Invalid discovery scan');
  }
  final end = time.add(honkScanDelay);
  final seen = <int>{};
  final stars = <_Event>[], planets = <_Event>[], orbits = <_Event>[];
  var clusters = 0;
  for (final scan in scans) {
    if (scan['SystemAddress'] != id || !isHonkScan(scan)) continue;
    final at = DateTime.tryParse('${scan['timestamp']}');
    if (at == null || at.isAfter(end) || !seen.add(scan['BodyID'] as int)) {
      continue;
    }
    if (scan['event'] == 'ScanBaryCentre') {
      orbits.add(scan);
    } else if (isHonkStar(scan)) {
      stars.add(scan);
    } else if (scan['PlanetClass'] != null) {
      planets.add(scan);
    } else {
      clusters++;
    }
  }
  final row = _features(
    bodies,
    _optional(honk, 'NonBodyCount'),
    stars,
    planets,
    clusters,
    _optional(honk, 'Progress'),
    planetsBeforeHonk,
    orbits,
  );
  if (row == null) return null;
  return (
    row: row,
    predictSubtypes:
        bodies > stars.length + planets.length &&
        !planets.any((p) => p['PlanetClass'] == 'Earthlike body'),
  );
}

double _required(_Event event, String field) {
  final value = event[field];
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('Expected a finite $field');
}

double _optional(_Event event, String field) =>
    event[field] == null ? double.nan : _required(event, field);

/// Return NaN for an absent measurement. A true zero is useful information.
double _sum(Iterable<double> xs) => xs.fold(0.0, (a, b) => a + b);
double _min(Iterable<double> xs) =>
    xs.isEmpty ? double.nan : xs.reduce(math.min);
double _max(Iterable<double> xs) =>
    xs.isEmpty ? double.nan : xs.reduce(math.max);
double _mean(Iterable<double> xs) =>
    xs.isEmpty ? double.nan : _sum(xs) / xs.length;

/// Indices inside each 44-value stellar block, shared with the aggregate
/// measurements. Changing this order requires new weights.
extension _StellarMeasurements on List<double> {
  double get mass => this[0];
  double get temperature => this[2];
  double get distance => this[5];
  double get axis => this[6];
  double get reference => this[10];
  double get beltCount => this[12];
  double get beltMass => this[13];
  double get bodyId => this[35];
  double get depth => this[36];
  double get orbitsStar => this[37];
  double get automatic => this[38];
  double get outerBelts => this[40];
  double get barycenters => this[43];
}

/// A fixed-width representation of a variable number of components. The
/// four most massive stars have individual rows. Each measurement from any
/// additional stars contributes to a fifth, pooled row and to system totals.
List<double>? _features(
  int bodies,
  double other,
  List<_Event> stars,
  List<_Event> planets,
  int clusters,
  double progress,
  Set<int> before,
  List<_Event> orbits,
) {
  if (stars.isEmpty) return null;
  final rows = stars.map(_star).toList()
    ..sort((a, b) {
      final mass = b.mass.compareTo(a.mass);
      return mass != 0 ? mass : a.bodyId.compareTo(b.bodyId);
    });
  final count = rows.length.toDouble();
  final n = planets.length.toDouble();
  final masses = rows.map((r) => r.mass);
  final mass = _sum(masses);
  // Squared Earth-equivalent distances add like luminosities.
  final light = _sum(rows.map((r) => r.reference * r.reference));
  final totalBeltMass = _sum(rows.map((r) => r.beltMass));
  final axes = rows.map((r) => r.axis).where((x) => x.isFinite);
  final centers = <int>{};
  for (final s in stars) {
    for (final parent in _parents(s)) {
      if (parent['Null'] is int) centers.add(parent['Null'] as int);
    }
  }
  final known = count + n;
  // Global counts, orbital hierarchy, combined light and belt geometry.
  final row = <double>[
    count,
    mass,
    bodies.toDouble(),
    other,
    bodies - count,
    clusters.toDouble(),
    other - clusters,
    known / bodies,
    bodies - known,
    n,
    centers.length.toDouble(),
    _max(rows.map((r) => r.depth)),
    _sum(rows.map((r) => r.orbitsStar)),
    _min(masses),
    mass - rows.first.mass,
    mass > 0 ? rows.first.mass / mass : double.nan,
    light,
    math.sqrt(light),
    _max(rows.map((r) => r.reference)),
    _min(axes),
    _max(axes),
    _max(rows.map((r) => r.distance).where((x) => x.isFinite)),
    _sum(rows.map((r) => r.beltCount)),
    totalBeltMass,
    mass > 0 ? totalBeltMass / mass : double.nan,
    _max(rows.map((r) => r.bodyId)),
    _max(rows.map((r) => r.bodyId)) - count + 1,
    _sum(rows.map((r) => r.barycenters)),
    _sum(rows.map((r) => r.automatic)),
    _min(rows.map((r) => r.temperature)),
    _max(rows.map((r) => r.temperature)),
    _sum(rows.map((r) => r.outerBelts)),
  ];
  row.addAll(_blocks(rows, 4, _starWidth));
  row.addAll(_planets(planets, math.sqrt(light)));
  row.addAll(_stellarOrbits(stars, orbits));
  row.addAll(_progressFeatures(bodies, stars, planets, progress, before));
  if (row.length != honkFeatureCount) {
    throw StateError('Inconsistent predictor layout');
  }
  return row;
}

/// Orbit of a group of stars around its parent. A planet pair may have its
/// own barycentre as well. Only a star's parent chain can select an orbit.
List<double> _stellarOrbits(List<_Event> stars, List<_Event> orbits) {
  final rows = <List<double>>[];
  for (final orbit in orbits) {
    final id = orbit['BodyID'];
    final members = stars
        .where((star) => _parents(star).any((parent) => parent['Null'] == id))
        .toList();
    if (members.isEmpty) continue;
    final axis = _optional(orbit, 'SemiMajorAxis');
    final ecc = _optional(orbit, 'Eccentricity');
    final mass = _sum(members.map((s) => _required(s, 'StellarMass')));
    final light = _sum(
      members.map((s) {
        final t = _required(s, 'SurfaceTemperature') / 5772;
        final r = _required(s, 'Radius') / 695500000;
        return r * r * t * t * t * t;
      }),
    );
    rows.add([
      axis,
      ecc,
      _optional(orbit, 'OrbitalInclination'),
      _optional(orbit, 'Periapsis'),
      _optional(orbit, 'OrbitalPeriod'),
      _optional(orbit, 'AscendingNode'),
      _optional(orbit, 'MeanAnomaly'),
      members.length.toDouble(),
      mass,
      light > 0 ? axis * (1 - ecc) / _au / math.sqrt(light) : double.nan,
      _required(orbit, 'BodyID'),
    ]);
  }
  rows.sort((a, b) {
    final byAxis = b.first.compareTo(a.first);
    return byAxis != 0 ? byAxis : a.last.compareTo(b.last);
  });
  // Keep the three widest orbits individually. Use the ID only to break ties.
  return _blocks(rows, 3, _orbitWidth);
}

/// Preserve a fixed number of individual rows and average all remaining
/// measurements per column, ignoring missing values.
List<double> _blocks(List<List<double>> rows, int individual, int width) {
  final values = <double>[];
  for (var i = 0; i < individual; i++) {
    if (i < rows.length) {
      values.addAll(rows[i].take(width));
    } else {
      values.addAll(List.filled(width, double.nan));
    }
  }
  if (rows.length > individual) {
    final others = rows.skip(individual);
    for (var i = 0; i < width; i++) {
      values.add(_mean(others.map((r) => r[i]).where((v) => v.isFinite)));
    }
  } else {
    values.addAll(List.filled(width, double.nan));
  }
  return values;
}

Iterable<_Event> _parents(_Event body) =>
    (body['Parents'] as List? ?? const []).whereType<_Event>();

/// Preserve journal units. Categorical ranks follow the usual stellar sequence.
/// Parent chains distinguish a close binary from a star orbiting a star.
List<double> _star(_Event star) {
  const types = [
    'O',
    'B',
    'B_BlueWhiteSuperGiant',
    'A',
    'A_BlueWhiteSuperGiant',
    'F',
    'F_WhiteSuperGiant',
    'G',
    'G_WhiteSuperGiant',
    'K',
    'K_OrangeGiant',
    'M',
    'M_RedGiant',
    'M_RedSuperGiant',
    'L',
    'T',
    'Y',
    'TTS',
    'AeBe',
    'C',
    'CN',
    'CJ',
    'CHd',
    'S',
    'MS',
    'W',
    'WN',
    'WNC',
    'WC',
    'WO',
    'D',
    'DA',
    'DAB',
    'DAO',
    'DAZ',
    'DAV',
    'DB',
    'DBZ',
    'DBV',
    'DC',
    'DCV',
    'DQ',
    'N',
    'H',
    'SupermassiveBlackHole',
  ];
  const luminosities = [
    'Ia0',
    'Ia',
    'Iab',
    'Ib',
    'I',
    'IIa',
    'IIab',
    'IIb',
    'II',
    'IIIa',
    'IIIab',
    'IIIb',
    'III',
    'IVa',
    'IVab',
    'IVb',
    'IV',
    'Va',
    'Vab',
    'Vb',
    'Vz',
    'V',
    'VI',
    'VII',
  ];
  final mass = _required(star, 'StellarMass');
  final radius = _required(star, 'Radius');
  final temp = _required(star, 'SurfaceTemperature');
  final t = temp / 5772;
  final reference = math.max(.00001, radius / 695500000 * (t * t));
  final axis = _optional(star, 'SemiMajorAxis');
  final ecc = _optional(star, 'Eccentricity');
  final rings = (star['Rings'] as List? ?? const []).cast<_Event>();
  final parents = _parents(star).toList();
  final massMT = _sum(rings.map((r) => _required(r, 'MassMT')));
  final row = <double>[
    mass,
    radius,
    temp,
    _optional(star, 'AbsoluteMagnitude'),
    _optional(star, 'Age_MY'),
    _optional(star, 'DistanceFromArrivalLS'),
    axis,
    ecc,
    _optional(star, 'OrbitalPeriod'),
    _optional(star, 'RotationPeriod'),
    reference,
    axis / _au / reference,
    rings.length.toDouble(),
    massMT,
  ];
  // Up to two individual belt profiles, with totals over every belt.
  for (var j = 0; j < 2; j++) {
    if (j >= rings.length) {
      row.addAll(List.filled(6, double.nan));
      continue;
    }
    final r = rings[j];
    final inner = _required(r, 'InnerRad'), outer = _required(r, 'OuterRad');
    row.addAll([
      _required(r, 'MassMT'),
      inner,
      outer,
      switch (r['RingClass']) {
        'eRingClass_Metalic' => 1.0,
        'eRingClass_MetalRich' => 2.0,
        'eRingClass_Rocky' => 3.0,
        'eRingClass_Icy' => 4.0,
        _ => 0.0,
      },
      inner / _au / reference,
      outer / _au / reference,
    ]);
  }
  row.addAll([
    types.indexOf(star['StarType'] as String).toDouble(),
    _optional(star, 'Subclass'),
    luminosities.indexOf(star['Luminosity'] as String? ?? '').toDouble(),
    for (final key in [
      'OrbitalInclination',
      'Periapsis',
      'AxialTilt',
      'AscendingNode',
      'MeanAnomaly',
    ])
      _optional(star, key),
    parents.isEmpty ? double.nan : _optional(parents.first, 'Null'),
    _required(star, 'BodyID'),
    parents.length.toDouble(),
    parents.any((p) => p.containsKey('Star')) ? 1.0 : 0.0,
    star['ScanType'] == 'AutoScan' ? 1.0 : 0.0,
    axis * (1 - ecc) / _au / reference,
    rings
        .where(
          (r) =>
              _required(r, 'InnerRad') / _au < reference * 4 &&
              _required(r, 'OuterRad') / _au > reference * 1.7,
        )
        .length
        .toDouble(),
    _min(rings.map((r) => _required(r, 'InnerRad'))) / _au / reference,
    _max(rings.map((r) => _required(r, 'OuterRad'))) / _au / reference,
    parents.where((p) => p.containsKey('Null')).length.toDouble(),
  ]);
  assert(row.length == _starWidth);
  return row;
}

/// Summarise nearby automatically resolved planets. These are measurements
/// available at discovery. Never inspect a target label or TerraformState.
List<double> _planets(List<_Event> planets, double reference) {
  if (planets.isEmpty) return List.filled(36, double.nan);
  List<double> values(String field) =>
      planets.map((p) => _optional(p, field)).where((v) => v.isFinite).toList();
  List<double> bounds(String field) {
    final xs = values(field);
    return [_min(xs), _max(xs)];
  }

  final masses = values('MassEM');
  final axes = values('SemiMajorAxis');
  final ids = values('BodyID');
  final metals = planets
      .map((p) => p['Composition'])
      .whereType<_Event>()
      .map((c) => _optional(c, 'Metal'))
      .where((v) => v.isFinite);
  return [
    for (final field in [
      'MassEM',
      'Radius',
      'SurfaceTemperature',
      'SemiMajorAxis',
      'Eccentricity',
      'SurfaceGravity',
      'SurfacePressure',
      'DistanceFromArrivalLS',
      'RotationPeriod',
      'OrbitalPeriod',
    ])
      ...bounds(field),
    _min(ids),
    _max(ids),
    _sum(masses),
    _mean(masses),
    _max(axes) / _au / reference,
    _min(axes) / _au / reference,
    _mean(metals),
    _min(metals),
    _max(metals),
    planets.where((p) => p['Landable'] == true).length.toDouble(),
    planets.where((p) => p['TidalLock'] == true).length.toDouble(),
    _max(planets.map((p) => _parents(p).length.toDouble())),
    planets
        .where((p) => _parents(p).any((q) => q.containsKey('Planet')))
        .length
        .toDouble(),
    planets
        .where((p) => p['PlanetClass'] == 'Metal rich body')
        .length
        .toDouble(),
    planets
        .where((p) => p['PlanetClass'] == 'High metal content body')
        .length
        .toDouble(),
    planets.where((p) => p['PlanetClass'] == 'Icy body').length.toDouble(),
  ];
}

/// Empirical contribution of one body to the discovery scan. Tiny moons
/// contribute at least one unit. Mass is measured in Earth masses.
double _weight(double mass) => mass < 0 || !mass.isFinite
    ? double.nan
    : mass <= .0001
    ? 1
    : 5 + math.log(mass) / math.ln10;

/// The honk counts stars and planets known before that journal event. A
/// companion may be delivered a second later but still counts as a star.
/// Recover only an aggregate of the unseen bodies, never their identities.
/// EDDN omits Progress, so training emulates the six-decimal journal reading
/// using complete inventories. Runtime uses the original journal field.
List<double> _progressFeatures(
  int count,
  List<_Event> stars,
  List<_Event> planets,
  double progress,
  Set<int> before,
) {
  const missing = [double.nan, double.nan, double.nan, double.nan];
  final left = count - stars.length - planets.length;
  // A missing arrival star (e.g. a very late honk) corrupts the numerator.
  if (left <= 0 ||
      !(progress > 0 && progress < 1) ||
      !stars.any((s) => s['DistanceFromArrivalLS'] == 0)) {
    return missing;
  }
  // Empirical in-game mass ratio from local journal comparisons.
  final solar = _sum(
    stars.map((s) => _weight(_required(s, 'StellarMass') * 333073)),
  );
  var known = solar;
  var atHonk = solar;
  for (final p in planets) {
    final weight = _weight(_optional(p, 'MassEM'));
    known += weight;
    if (before.contains(p['BodyID'])) atHonk += weight;
  }
  final total = atHonk / progress;
  final unknown = total - known;
  final mean = unknown / left;
  // Allow for journal rounding at the tiny-moon floor.
  if (!mean.isFinite || mean < .98 || mean > 12) return missing;
  return [solar / total, unknown, mean, unknown - left];
}
