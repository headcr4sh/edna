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

  const HonkPrediction._(
    this.elw,
    this.terraformable,
    this.water,
    this.ammonia,
  );

  /// Encodes the scores for paired clients and persisted visit state.
  Map<String, double> toJson() => {
    'elw': elw,
    'terraformable': terraformable,
    'water': water,
    if (ammonia case final double value) 'ammonia': value,
  };

  /// Accepts both three- and four-score messages. Invalid scores reject the message.
  static HonkPrediction? tryFromJson(Object? json) {
    if (json is! Map) return null;
    double? score(String key) {
      final value = json[key];
      return value is num && value >= 0 && value <= 1 ? value.toDouble() : null;
    }

    final elw = score('elw'),
        terra = score('terraformable'),
        water = score('water'),
        ammonia = score('ammonia');
    if (json.containsKey('ammonia') && ammonia == null) return null;
    return elw == null || terra == null || water == null
        ? null
        : HonkPrediction._(elw, terra, water, ammonia);
  }
}

/// Offline inference from decoded journal events. Load once and reuse.
class HonkModel {
  final List<dynamic> _elw;
  final List<dynamic> _terraformable;
  final List<dynamic> _water;
  final List<dynamic> _ammonia;

  HonkModel._(this._elw, this._terraformable, this._water, this._ammonia);

  /// Decodes the text from the bundled honk-model.json asset.
  factory HonkModel.fromJson(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    if (data['format'] != 'edmap-honk-v1' || data['features'] != 83) {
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
    );
  }

  /// Scores one FSSDiscoveryScan and the surrounding journal events in arrival
  /// order. Returns null when there is no eligible stellar AutoScan yet.
  /// Throws FormatException for a malformed honk or required numeric input.
  HonkPrediction? predict({
    required Map<String, dynamic> honk,
    required Iterable<Map<String, dynamic>> scans,
  }) {
    final row = honkFeatures(honk: honk, scans: scans);
    if (row == null) return null;
    return HonkPrediction._(
      _probability(_elw, row),
      _probability(_terraformable, row),
      _probability(_water, row),
      _probability(_ammonia, row),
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

/// Builds the 83 training inputs. Exposed for checking journal adapters.
/// Pass events from one commander and one visit, in their original order.
List<double>? honkFeatures({
  required Map<String, dynamic> honk,
  required Iterable<Map<String, dynamic>> scans,
}) {
  final time = DateTime.tryParse(honk['timestamp']?.toString() ?? '');
  final address = honk['SystemAddress'];
  final bodies = honk['BodyCount'];
  if (honk['event'] != 'FSSDiscoveryScan' ||
      time == null ||
      address == null ||
      bodies is! int ||
      bodies < 1) {
    throw const FormatException(
      'Expected a timestamped FSSDiscoveryScan with system address and body count',
    );
  }
  final start = time.subtract(const Duration(seconds: 60));
  final end = time.add(const Duration(seconds: 5));
  final seen = <int>{};
  final stars = <({int order, double mass, Map<String, dynamic> data})>[];
  for (final event in scans) {
    final id = event['BodyID'];
    final type = event['StarType'];
    if (event['event'] != 'Scan' ||
        event['ScanType'] != 'AutoScan' ||
        event['SystemAddress'] != address ||
        type is! String ||
        type.isEmpty ||
        id is! int ||
        seen.contains(id)) {
      continue;
    }
    final at = DateTime.tryParse(event['timestamp']?.toString() ?? '');
    if (at == null || at.isBefore(start) || at.isAfter(end)) continue;
    seen.add(id);
    stars.add((
      order: stars.length,
      mass: _required(event, 'StellarMass'),
      data: event,
    ));
  }
  if (stars.isEmpty) return null;

  // Python used a stable sort. Keep journal order when two masses are equal.
  stars.sort((a, b) {
    final byMass = b.mass.compareTo(a.mass);
    return byMass == 0 ? a.order.compareTo(b.order) : byMass;
  });
  final row = List<double>.filled(83, double.nan);
  row[0] = stars.length.toDouble();
  row[1] = stars.fold<double>(0, (total, star) => total + star.mass);
  for (var i = 0; i < math.min(3, stars.length); i++) {
    _writeStar(row, 2 + i * 26, stars[i].data);
  }
  row[80] = bodies.toDouble();
  row[81] = _optional(honk, 'NonBodyCount');
  row[82] = (bodies - stars.length).toDouble();
  return row;
}

/// Reads a required measurement in its original journal unit.
double _required(Map<String, dynamic> event, String key) {
  final value = event[key];
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('Expected a finite $key');
}

/// Keeps a missing measurement distinct from a measured zero.
double _optional(Map<String, dynamic> event, String key) =>
    event[key] == null ? double.nan : _required(event, key);

/// Writes one 26-column stellar block. Missing stars and rings stay NaN.
void _writeStar(List<double> row, int offset, Map<String, dynamic> star) {
  const au = 149597870700.0;
  final radius = _required(star, 'Radius');
  final temperature = _required(star, 'SurfaceTemperature');
  final relative = temperature / 5772;
  final reference = math.max(
    0.00001,
    radius / 695500000 * (relative * relative),
  );
  final axis = _optional(star, 'SemiMajorAxis');
  final rings = (star['Rings'] as List? ?? const [])
      .cast<Map<String, dynamic>>();

  row.setAll(offset, [
    _required(star, 'StellarMass'),
    radius,
    temperature,
    _optional(star, 'AbsoluteMagnitude'),
    _optional(star, 'Age_MY'),
    _optional(star, 'DistanceFromArrivalLS'),
    axis,
    _optional(star, 'Eccentricity'),
    _optional(star, 'OrbitalPeriod'),
    _optional(star, 'RotationPeriod'),
    reference,
    axis.isNaN ? 0.0 : (axis / au) / reference,
    rings.length.toDouble(),
    rings.fold<double>(0, (total, ring) => total + _required(ring, 'MassMT')),
  ]);

  // Both aggregates include every ring, but only the first two get a block.
  for (var j = 0; j < math.min(2, rings.length); j++) {
    final ring = rings[j];
    final inner = _required(ring, 'InnerRad');
    final outer = _required(ring, 'OuterRad');
    final code = switch (ring['RingClass']) {
      'eRingClass_Metalic' => 1.0, // Exact journal spelling used in training.
      'eRingClass_MetalRich' => 2.0,
      'eRingClass_Rocky' => 3.0,
      _ => 0.0,
    };
    row.setAll(offset + 14 + j * 6, [
      _required(ring, 'MassMT'),
      inner,
      outer,
      code,
      (inner / au) / reference,
      (outer / au) / reference,
    ]);
  }
}
