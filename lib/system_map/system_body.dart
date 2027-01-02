/// The bodies of a star system, the way the system map shows them.
///
/// Two sources feed it, see [SystemBody.fromScan] and [SystemBody.fromEdsm]:
/// the current and historical player journals and the EDSM preview. Both are
/// merged by [SystemBody.merge]. Units are the ones the game shows: kilometres,
/// gravity in g, atmospheric pressure in atmospheres, periods in days and
/// distances to the star in light seconds or AU.
library;

import 'dart:math' as math;

import 'package:edna/galaxy_map/spansh_star_class.dart' show spanshStarName;
import 'package:edna/galaxy_map/system_address.dart';
import 'package:edna/system_map/system_station.dart';

const double _metresPerKm = 1000;
const double _gravityOfEarth = 9.80665;
const double _pascalPerAtmosphere = 101325;
const double _metresPerAu = 149597870700;
const double _secondsPerDay = 86400;
const double _solarRadiusMetres = 695700000;

/// Stable across native and web, including 64-bit addresses passed as text.
/// Spread adjacent IDs over the range 0..65520.
int bodySeed(String key) {
  var hash = 0;
  for (final code in key.codeUnits) {
    hash = (hash * 65599 + code) & 0x7fffffff;
  }
  return (hash % 65521) * 40507 % 65521;
}

/// What a body orbits: the `Parents` of a journal `Scan`, e.g. `{Planet: 3}`.
final class BodyParent {
  const BodyParent(this.type, this.id);

  /// `Star`, `Planet` or `Null` (a barycentre).
  final String type;
  final int id;

  BodyKind? get kind => switch (type.toLowerCase()) {
    'star' => BodyKind.star,
    'planet' => BodyKind.planet,
    'null' || 'barycentre' || 'barycenter' => BodyKind.barycentre,
    _ => null,
  };

  Map<String, Object?> toJson() => {type: id};

  static List<BodyParent> listFrom(final Object? json) => [
    if (json is List)
      for (final entry in json)
        if (entry is Map)
          for (final e in entry.entries)
            if (e.value is int) BodyParent(e.key.toString(), e.value as int),
  ];
}

enum BodyKind { star, planet, barycentre }

/// Belt clusters have a BodyID but count as signals in the discovery scan.
bool isBeltCluster(String? name) => name?.contains(' Belt Cluster ') == true;

final _ringSuffix = RegExp(r' [a-z] Ring$', caseSensitive: false);
final _shortRingName = RegExp(r'^[a-z] (?:Ring|Belt)$', caseSensitive: false);

/// The planet or star named in a journal ring name such as `Colonia 1 A Ring`.
String? ringOwnerName(final String? name) {
  if (name == null) return null;
  final suffix = _ringSuffix.firstMatch(name);
  return suffix == null ? null : name.substring(0, suffix.start);
}

/// A scanned cluster belongs to a belt. Its arrival distance is not an
/// orbital radius and does not locate the cluster along that belt.
final class BeltCluster {
  const BeltCluster({required this.id, required this.name, this.distanceLs});

  final int id;
  final String name;
  final double? distanceLs;

  int? get number => int.tryParse(name.substring(name.lastIndexOf(' ') + 1));

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'distanceLs': ?distanceLs,
  };

  static List<BeltCluster> _merge(
    List<BeltCluster> before,
    List<BeltCluster> after,
  ) {
    if (after.isEmpty) return before;
    if (before.isEmpty) return after;
    final clusters = {for (final cluster in before) cluster.id: cluster};
    for (final cluster in after) {
      clusters[cluster.id] = BeltCluster(
        id: cluster.id,
        name: cluster.name,
        distanceLs: cluster.distanceLs ?? clusters[cluster.id]?.distanceLs,
      );
    }
    return clusters.values.toList()
      ..sort((a, b) => (a.number ?? a.id).compareTo(b.number ?? b.id));
  }
}

/// A ring or an asteroid belt of a body.
final class BodyRing {
  const BodyRing({
    required this.name,
    this.type,
    this.massMt,
    this.innerRadiusKm,
    this.outerRadiusKm,
    this.isBelt = false,
    this.clusters = const [],
    this.mapped,
  });
  final String name;
  final String? type;

  /// Mass in megatonnes.
  final double? massMt;
  final double? innerRadiusKm;
  final double? outerRadiusKm;
  final bool isBelt;
  final List<BeltCluster> clusters;

  /// A mapping event alone can name a ring without measuring its edges.
  bool get hasDimensions {
    final inner = innerRadiusKm, outer = outerRadiusKm;
    return inner != null &&
        inner > 0 &&
        outer != null &&
        outer.isFinite &&
        outer > inner;
  }

  /// Whether a ring scan or a surface mapping event established its status.
  final bool? mapped;

  /// Adds [other]'s measurements and preserves any confirmed mapping.
  BodyRing merge(final BodyRing other) => BodyRing(
    name: other.name,
    type: other.type ?? type,
    massMt: other.massMt ?? massMt,
    innerRadiusKm: other.innerRadiusKm ?? innerRadiusKm,
    outerRadiusKm: other.outerRadiusKm ?? outerRadiusKm,
    isBelt: isBelt || other.isBelt,
    clusters: BeltCluster._merge(clusters, other.clusters),
    mapped: mapped == true ? true : other.mapped ?? mapped,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    if (type != null) 'type': type,
    if (massMt != null) 'massMt': massMt,
    if (innerRadiusKm != null) 'innerRadiusKm': innerRadiusKm,
    if (outerRadiusKm != null) 'outerRadiusKm': outerRadiusKm,
    if (isBelt) 'isBelt': true,
    if (clusters.isNotEmpty) 'clusters': [for (final c in clusters) c.toJson()],
    if (mapped != null) 'mapped': mapped,
  };

  static BodyRing? tryFromJson(final Object? json) =>
      json is Map && json['name'] is String
      ? BodyRing(
          name: json['name'] as String,
          type: json['type'] as String?,
          massMt: _num(json['massMt']),
          innerRadiusKm: _num(json['innerRadiusKm']),
          outerRadiusKm: _num(json['outerRadiusKm']),
          isBelt: json['isBelt'] == true || _beltName(json['name'] as String),
          clusters: [
            if (json['clusters'] case final List<Object?> entries)
              for (final entry in entries)
                if (entry case {'id': final int id, 'name': final String name})
                  BeltCluster(
                    id: id,
                    name: name,
                    distanceLs: _num(entry['distanceLs']),
                  ),
          ],
          mapped: json['mapped'] as bool?,
        )
      : null;
}

/// Collect cluster scans independently of their host's scan order. The
/// parent chain identifies the star or barycentre. The full belt name joins
/// these observations to the host's Rings measurements, which have no IDs.
final class BeltScans {
  final _byHost = <(BodyKind, int), Map<String, BodyRing>>{};

  List<Object?> toJson() => [
    for (final MapEntry(key: (kind, id), value: belts) in _byHost.entries)
      {
        'kind': kind.name,
        'id': id,
        'belts': [for (final b in belts.values) b.toJson()],
      },
  ];

  void restore(final Object? json) {
    clear();
    for (final host in (json! as List).cast<Map<Object?, Object?>>()) {
      final kind = BodyKind.values.byName(host['kind']! as String);
      _byHost[(kind, host['id']! as int)] = {
        for (final belt
            in (host['belts']! as List).map(BodyRing.tryFromJson).nonNulls)
          belt.name.toLowerCase(): belt,
      };
    }
  }

  void clear() => _byHost.clear();

  bool observe(BodyParent? host, int? id, String? name, Object? distanceLs) {
    if (host == null ||
        host.kind == null ||
        id == null ||
        name == null ||
        !isBeltCluster(name)) {
      return false;
    }
    final belt = BodyRing(
      name: name.substring(0, name.lastIndexOf(' Cluster ')),
      isBelt: true,
      clusters: [BeltCluster(id: id, name: name, distanceLs: _num(distanceLs))],
    );
    final belts = _byHost[(host.kind!, host.id)] ??= {};
    final key = belt.name.toLowerCase();
    belts[key] = belts[key]?.merge(belt) ?? belt;
    return true;
  }

  SystemBody attach(SystemBody body) {
    if (_byHost.isEmpty) return body;
    final belts = _byHost[(body.kind, body.id)];
    if (belts == null) return body;
    return body.withRings(belts.values);
  }
}

final class SystemBody {
  const SystemBody({
    required this.id,
    required this.name,
    required this.kind,
    this.subType,
    this.parents = const [],
    this.distanceLs,
    this.isMainStar = false,
    this.isScoopable,
    this.spectralClass,
    this.luminosity,
    this.ageMillionYears,
    this.solarMasses,
    this.solarRadii,
    this.earthMasses,
    this.radiusKm,
    this.gravityG,
    this.temperatureK,
    this.pressureAtm,
    this.landable,
    this.atmosphere,
    this.volcanism,
    this.terraformState,
    this.tidallyLocked,
    this.orbitalPeriodDays,
    this.rotationPeriodDays,
    this.semiMajorAxisAu,
    this.eccentricity,
    this.absoluteMagnitude,
    this.orbitalInclination,
    this.argumentOfPeriapsis,
    this.ascendingNode,
    this.meanAnomaly,
    this.anomalyEpoch,
    this.axialTilt,
    this.reserveLevel,
    this.atmosphereComposition = const {},
    this.solidComposition = const {},
    this.materials = const {},
    this.rings = const [],
    this.scannedByPlayer = false,
    this.wasDiscovered,
    this.wasMapped,
    this.wasFootfalled,
    this.knownToEdsm = false,
    this.edsmOnlyId,
    bool? edsmOnly,
  }) : edsmOnly = edsmOnly ?? knownToEdsm;

  /// Identity within a system, including EDSM records without an ID.
  bool sameBody(SystemBody other) =>
      kind == other.kind &&
      (id == null || other.id == null ? name == other.name : id == other.id);

  /// The id of the body within its system (`BodyID`), `null` if a source did
  /// not tell.
  final int? id;
  final String name;
  final BodyKind kind;

  /// The class of a star (`F (White) Star`) or planet (`Metal-rich body`).
  final String? subType;
  final List<BodyParent> parents;
  final double? distanceLs;
  final bool isMainStar;
  final bool? isScoopable;
  final String? spectralClass;
  final String? luminosity;
  final double? ageMillionYears;
  final double? solarMasses;
  final double? solarRadii;
  final double? earthMasses;
  final double? radiusKm;
  final double? gravityG;
  final double? temperatureK;
  final double? pressureAtm;
  final bool? landable;
  final String? atmosphere;
  final String? volcanism;
  final String? terraformState;
  final bool? tidallyLocked;
  final double? orbitalPeriodDays;
  final double? rotationPeriodDays;
  final double? semiMajorAxisAu;
  final double? eccentricity;

  final double? absoluteMagnitude;

  /// Orbital angles and axial tilt, in degrees.
  final double? orbitalInclination;
  final double? argumentOfPeriapsis;
  final double? ascendingNode;
  final double? meanAnomaly;
  final double? axialTilt;

  /// UTC instant of the measured [meanAnomaly]. A catalogue update time
  /// need not be the time of the observation.
  final DateTime? anomalyEpoch;

  final String? reserveLevel;

  /// Atmospheric constituents and their percentages by name.
  final Map<String, double> atmosphereComposition;

  /// Solid constituents and their percentages by name.
  final Map<String, double> solidComposition;

  /// Percent of every material of the surface, by name.
  final Map<String, double> materials;
  final List<BodyRing> rings;

  /// Whether the active commander has scanned this body in any local journal.
  final bool scannedByPlayer;

  /// Whether somebody scanned the body before the player did (journal), or
  /// `null` if not known.
  final bool? wasDiscovered;
  final bool? wasMapped;
  final bool? wasFootfalled;

  /// Whether EDSM knows the body.
  final bool knownToEdsm;

  /// No journal observation of the body, even by another commander or
  /// through a navigation beacon. Independent of either catalogue ID.
  final bool edsmOnly;

  /// The EDSM record ID while this body comes solely from the catalogue.
  /// Unlike the game's BodyID it also identifies entries without a scan.
  final int? edsmOnlyId;

  bool get isBlackHole => kind == BodyKind.star && blackHoleType(subType);

  static bool blackHoleType(String? type) => switch (type?.toLowerCase()) {
    'h' ||
    'black hole' ||
    'supermassive black hole' ||
    'supermassiveblackhole' => true,
    _ => false,
  };

  /// Distances in a common unit for comparing orbits, surfaces and rings.
  double? get semiMajorAxisKm => semiMajorAxisAu == null
      ? null
      : semiMajorAxisAu! * (_metresPerAu / _metresPerKm);

  double? get physicalRadiusKm => solarRadii == null
      ? radiusKm
      : solarRadii! * (_solarRadiusMetres / _metresPerKm);

  /// Surface gravity in m/s², as reported by a journal scan.
  double? get surfaceGravity =>
      gravityG == null ? null : gravityG! * _gravityOfEarth;

  /// Whether this is a star or planet counted by the discovery scanner.
  bool get countsForDiscovery =>
      kind != BodyKind.barycentre &&
      ringOwnerName(name) == null &&
      !isBeltCluster(name);

  bool get isTerraformable =>
      terraformState != null &&
      !const {
        '',
        'terraformed',
        'none',
        'not terraformable',
      }.contains(terraformState!.toLowerCase());

  /// Whether a planet with a surface has an observed atmosphere.
  bool get hasSurfaceAtmosphere {
    if (kind != BodyKind.planet ||
        subType?.toLowerCase().contains('giant') == true) {
      return false;
    }
    // The game can report a non-zero pressure even for atmosphere type None.
    return switch (atmosphere?.trim().toLowerCase()) {
      'none' || 'no atmosphere' => false,
      null || '' || 'unknown' => atmosphereComposition.values.any(
        (final percent) => percent > 0,
      ),
      _ => true,
    };
  }

  /// A body of the journal: `Scan` or `ScanBaryCentre`.
  static SystemBody? fromScan(
    final Map<String, dynamic> json, {
    final bool scannedByPlayer = true,
  }) {
    final event = json['event'];
    final name = _asString(json['BodyName']);
    final id = _asInt(json['BodyID']);
    final anomaly = _num(json['MeanAnomaly']);
    final epoch = _anomalyEpoch(anomaly, json['timestamp']);
    if (event == 'ScanBaryCentre') {
      return id == null
          ? null
          : SystemBody(
              id: id,
              name: 'Barycentre $id',
              kind: BodyKind.barycentre,
              parents: BodyParent.listFrom(json['Parents']),
              semiMajorAxisAu: _div(_num(json['SemiMajorAxis']), _metresPerAu),
              eccentricity: _num(json['Eccentricity']),
              orbitalPeriodDays: _div(
                _num(json['OrbitalPeriod']),
                _secondsPerDay,
              ),
              orbitalInclination: _num(json['OrbitalInclination']),
              argumentOfPeriapsis: _num(json['Periapsis']),
              ascendingNode: _num(json['AscendingNode']),
              meanAnomaly: anomaly,
              anomalyEpoch: epoch,
              scannedByPlayer: scannedByPlayer,
            );
    }
    if (name == null) return null;
    final starType = _asString(json['StarType']);
    final planetClass = _asString(json['PlanetClass']);
    if (starType == null && planetClass == null) return null;
    final isStar = starType != null;
    final radiusMetres = _num(json['Radius']);
    final rings = <BodyRing>[
      if (json['Rings'] is List)
        for (final r in json['Rings'] as List)
          if (r is Map && r['Name'] is String)
            BodyRing(
              name: r['Name'] as String,
              type: _ringClass(_asString(r['RingClass'])),
              massMt: _num(r['MassMT']),
              innerRadiusKm: _div(_num(r['InnerRad']), _metresPerKm),
              outerRadiusKm: _div(_num(r['OuterRad']), _metresPerKm),
              isBelt: _beltName(r['Name'] as String),
              mapped: _asBool(r['WasMapped']),
            ),
    ];
    final distance = _num(json['DistanceFromArrivalLS']);
    return SystemBody(
      id: id,
      name: name,
      kind: isStar ? BodyKind.star : BodyKind.planet,
      subType: isStar ? starClassName(starType) : planetClass,
      parents: BodyParent.listFrom(json['Parents']),
      distanceLs: distance,
      isMainStar: isStar && distance == 0,
      // The spectral class of an M_RedGiant with subclass 4 is M4.
      spectralClass: isStar
          ? '${starType.split('_').first}${json['Subclass'] ?? ''}'
          : null,
      luminosity: _asString(json['Luminosity']),
      ageMillionYears: _num(json['Age_MY']),
      solarMasses: _num(json['StellarMass']),
      solarRadii: isStar ? _div(radiusMetres, _solarRadiusMetres) : null,
      earthMasses: _num(json['MassEM']),
      radiusKm: isStar ? null : _div(radiusMetres, _metresPerKm),
      gravityG: _div(_num(json['SurfaceGravity']), _gravityOfEarth),
      temperatureK: _num(json['SurfaceTemperature']),
      pressureAtm: _div(_num(json['SurfacePressure']), _pascalPerAtmosphere),
      landable: _asBool(json['Landable']),
      atmosphere: _atmosphere(json),
      volcanism: switch (_asString(json['Volcanism'])) {
        final value? => _emptyToNull(value) ?? 'No volcanism',
        null => null,
      },
      terraformState: _emptyToNull(_asString(json['TerraformState'])),
      tidallyLocked: _asBool(json['TidalLock']),
      orbitalPeriodDays: _div(_num(json['OrbitalPeriod']), _secondsPerDay),
      rotationPeriodDays: _div(_num(json['RotationPeriod']), _secondsPerDay),
      semiMajorAxisAu: _div(_num(json['SemiMajorAxis']), _metresPerAu),
      eccentricity: _num(json['Eccentricity']),
      absoluteMagnitude: _num(json['AbsoluteMagnitude']),
      orbitalInclination: _num(json['OrbitalInclination']),
      argumentOfPeriapsis: _num(json['Periapsis']),
      ascendingNode: _num(json['AscendingNode']),
      meanAnomaly: anomaly,
      anomalyEpoch: epoch,
      axialTilt: _degrees(json['AxialTilt']),
      reserveLevel: resourceReserveLevel(json['ReserveLevel']),
      atmosphereComposition: _percentList(json['AtmosphereComposition']),
      // The journal reports solid composition as fractions.
      solidComposition: _percentMap(json['Composition'], scale: 100),
      materials: _percentList(json['Materials']),
      rings: rings,
      scannedByPlayer: scannedByPlayer,
      wasDiscovered: scannedByPlayer ? _asBool(json['WasDiscovered']) : null,
      wasMapped: scannedByPlayer ? _asBool(json['WasMapped']) : null,
      wasFootfalled: scannedByPlayer ? _asBool(json['WasFootfalled']) : null,
    );
  }

  /// Values of the journal, `null` where a field has another type than the
  /// one documented: a game update or a garbled line must not break a scan.
  static String? _asString(final Object? v) => v is String ? v : null;
  static int? _asInt(final Object? v) => v is int ? v : null;
  static bool? _asBool(final Object? v) => v is bool ? v : null;

  /// A body of an answer of the EDSM `bodies` API.
  static SystemBody? fromEdsm(final Map<String, dynamic> json) {
    final name = json['name'] as String?;
    if (name == null || ringOwnerName(name) != null || json['type'] == 'Ring') {
      return null;
    }
    final isStar = json['type'] == 'Star';
    final rings = <BodyRing>[
      for (final key in const ['rings', 'belts'])
        if (json[key] is List)
          for (final r in json[key] as List)
            if (r is Map && r['name'] is String)
              BodyRing(
                name: _fullRingName(name, r['name'] as String),
                type: _ringClass(_asString(r['type'])),
                massMt: _num(r['mass']),
                innerRadiusKm: _num(r['innerRadius']),
                outerRadiusKm: _num(r['outerRadius']),
                isBelt: key == 'belts' || _beltName(r['name'] as String),
              ),
    ];
    return SystemBody(
      id: json['bodyId'] as int?,
      name: name,
      kind: isStar ? BodyKind.star : BodyKind.planet,
      subType: json['subType'] as String?,
      parents: BodyParent.listFrom(json['parents']),
      distanceLs: _num(json['distanceToArrival']),
      isMainStar: json['isMainStar'] == true,
      isScoopable: json['isScoopable'] as bool?,
      spectralClass: json['spectralClass'] as String?,
      luminosity: json['luminosity'] as String?,
      ageMillionYears: _num(json['age']),
      solarMasses: _num(json['solarMasses']),
      solarRadii: _num(json['solarRadius']),
      earthMasses: _num(json['earthMasses']),
      radiusKm: isStar ? null : _num(json['radius']),
      gravityG: _num(json['gravity']),
      temperatureK: _num(json['surfaceTemperature']),
      pressureAtm: _num(json['surfacePressure']),
      landable: json['isLandable'] as bool?,
      atmosphere: _atmosphereName(_asString(json['atmosphereType'])),
      volcanism: _emptyToNull(json['volcanismType'] as String?),
      terraformState: _emptyToNull(json['terraformingState'] as String?),
      tidallyLocked: json['rotationalPeriodTidallyLocked'] as bool?,
      orbitalPeriodDays: _num(json['orbitalPeriod']),
      rotationPeriodDays: _num(json['rotationalPeriod']),
      semiMajorAxisAu: _num(json['semiMajorAxis']),
      eccentricity: _num(json['orbitalEccentricity']),
      absoluteMagnitude: _num(json['absoluteMagnitude']),
      orbitalInclination: _num(json['orbitalInclination']),
      argumentOfPeriapsis: _num(json['argOfPeriapsis']),
      ascendingNode: _num(json['ascendingNode']),
      meanAnomaly: _num(json['meanAnomaly']),
      axialTilt: _degrees(json['axialTilt']),
      reserveLevel: _asString(json['reserveLevel']),
      atmosphereComposition: _percentMap(json['atmosphereComposition']),
      solidComposition: _percentMap(json['solidComposition']),
      materials: _percentMap(json['materials']),
      rings: rings,
      knownToEdsm: true,
      edsmOnlyId: _asInt(json['id']),
    );
  }

  /// A belt or ring observation does not constitute a scan of its host.
  SystemBody withRings(Iterable<BodyRing> observed) => merge(
    SystemBody(
      id: id,
      name: name,
      kind: kind,
      rings: observed.toList(),
      edsmOnly: edsmOnly,
    ),
  );

  /// This body with what [other] knows added: values of [other] win where it
  /// has one, so that the journal - which is right now - overrules EDSM.
  SystemBody merge(final SystemBody other) => SystemBody(
    id: other.id ?? id,
    name: other.name,
    kind: other.kind,
    subType: other.subType ?? subType,
    parents: other.parents.isNotEmpty ? other.parents : parents,
    distanceLs: other.distanceLs ?? distanceLs,
    isMainStar: other.isMainStar || isMainStar,
    isScoopable: other.isScoopable ?? isScoopable,
    spectralClass: other.spectralClass ?? spectralClass,
    luminosity: other.luminosity ?? luminosity,
    ageMillionYears: other.ageMillionYears ?? ageMillionYears,
    solarMasses: other.solarMasses ?? solarMasses,
    solarRadii: other.solarRadii ?? solarRadii,
    earthMasses: other.earthMasses ?? earthMasses,
    radiusKm: other.radiusKm ?? radiusKm,
    gravityG: other.gravityG ?? gravityG,
    temperatureK: other.temperatureK ?? temperatureK,
    pressureAtm: other.pressureAtm ?? pressureAtm,
    landable: other.landable ?? landable,
    atmosphere: other.atmosphere ?? atmosphere,
    volcanism: other.volcanism ?? volcanism,
    terraformState: other.terraformState ?? terraformState,
    tidallyLocked: other.tidallyLocked ?? tidallyLocked,
    orbitalPeriodDays: other.orbitalPeriodDays ?? orbitalPeriodDays,
    rotationPeriodDays: other.rotationPeriodDays ?? rotationPeriodDays,
    semiMajorAxisAu: other.semiMajorAxisAu ?? semiMajorAxisAu,
    eccentricity: other.eccentricity ?? eccentricity,
    absoluteMagnitude: other.absoluteMagnitude ?? absoluteMagnitude,
    orbitalInclination: other.orbitalInclination ?? orbitalInclination,
    argumentOfPeriapsis: other.argumentOfPeriapsis ?? argumentOfPeriapsis,
    ascendingNode: other.ascendingNode ?? ascendingNode,
    meanAnomaly: other.meanAnomaly ?? meanAnomaly,
    anomalyEpoch: other.meanAnomaly == null ? anomalyEpoch : other.anomalyEpoch,
    axialTilt: other.axialTilt ?? axialTilt,
    reserveLevel: other.reserveLevel ?? reserveLevel,
    atmosphereComposition: other.atmosphereComposition.isNotEmpty
        ? other.atmosphereComposition
        : atmosphereComposition,
    solidComposition: other.solidComposition.isNotEmpty
        ? other.solidComposition
        : solidComposition,
    materials: other.materials.isNotEmpty ? other.materials : materials,
    rings: _mergeRings(name, rings, other.rings),
    scannedByPlayer: other.scannedByPlayer || scannedByPlayer,
    // These are the conditions at first observation. A later Scan can be
    // reporting the result of our own mapping.
    wasDiscovered: wasDiscovered ?? other.wasDiscovered,
    wasMapped: wasMapped ?? other.wasMapped,
    wasFootfalled: wasFootfalled ?? other.wasFootfalled,
    knownToEdsm: other.knownToEdsm || knownToEdsm,
    edsmOnly: edsmOnly && other.edsmOnly,
    edsmOnlyId: edsmOnly && other.edsmOnly
        ? other.edsmOnlyId ?? edsmOnlyId
        : null,
  );

  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    'name': name,
    'kind': kind.name,
    if (subType != null) 'subType': subType,
    if (parents.isNotEmpty) 'parents': [for (final p in parents) p.toJson()],
    if (distanceLs != null) 'distanceLs': distanceLs,
    if (isMainStar) 'isMainStar': true,
    if (isScoopable != null) 'isScoopable': isScoopable,
    if (spectralClass != null) 'spectralClass': spectralClass,
    if (luminosity != null) 'luminosity': luminosity,
    if (ageMillionYears != null) 'ageMillionYears': ageMillionYears,
    if (solarMasses != null) 'solarMasses': solarMasses,
    if (solarRadii != null) 'solarRadii': solarRadii,
    if (earthMasses != null) 'earthMasses': earthMasses,
    if (radiusKm != null) 'radiusKm': radiusKm,
    if (gravityG != null) 'gravityG': gravityG,
    if (temperatureK != null) 'temperatureK': temperatureK,
    if (pressureAtm != null) 'pressureAtm': pressureAtm,
    if (landable != null) 'landable': landable,
    if (atmosphere != null) 'atmosphere': atmosphere,
    if (volcanism != null) 'volcanism': volcanism,
    if (terraformState != null) 'terraformState': terraformState,
    if (tidallyLocked != null) 'tidallyLocked': tidallyLocked,
    if (orbitalPeriodDays != null) 'orbitalPeriodDays': orbitalPeriodDays,
    if (rotationPeriodDays != null) 'rotationPeriodDays': rotationPeriodDays,
    if (semiMajorAxisAu != null) 'semiMajorAxisAu': semiMajorAxisAu,
    if (eccentricity != null) 'eccentricity': eccentricity,
    if (absoluteMagnitude != null) 'absoluteMagnitude': absoluteMagnitude,
    if (orbitalInclination != null) 'orbitalInclination': orbitalInclination,
    if (argumentOfPeriapsis != null) 'argumentOfPeriapsis': argumentOfPeriapsis,
    if (ascendingNode != null) 'ascendingNode': ascendingNode,
    if (meanAnomaly != null) 'meanAnomaly': meanAnomaly,
    if (anomalyEpoch != null)
      'anomalyEpoch': anomalyEpoch!.toUtc().toIso8601String(),
    if (axialTilt != null) 'axialTilt': axialTilt,
    if (reserveLevel != null) 'reserveLevel': reserveLevel,
    if (atmosphereComposition.isNotEmpty)
      'atmosphereComposition': atmosphereComposition,
    if (solidComposition.isNotEmpty) 'solidComposition': solidComposition,
    if (materials.isNotEmpty) 'materials': materials,
    if (rings.isNotEmpty) 'rings': [for (final r in rings) r.toJson()],
    if (scannedByPlayer) 'scannedByPlayer': true,
    if (wasDiscovered != null) 'wasDiscovered': wasDiscovered,
    if (wasMapped != null) 'wasMapped': wasMapped,
    'wasFootfalled': ?wasFootfalled,
    if (knownToEdsm) 'knownToEdsm': true,
    if (knownToEdsm) 'edsmOnly': edsmOnly,
    'edsmOnlyId': ?edsmOnlyId,
  };

  static SystemBody? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final kind = BodyKind.values.asNameMap()[json['kind']];
    if (name is! String || kind == null) return null;
    final anomaly = _num(json['meanAnomaly']);
    return SystemBody(
      id: json['id'] as int?,
      name: name,
      kind: kind,
      subType: json['subType'] as String?,
      parents: BodyParent.listFrom(json['parents']),
      distanceLs: _num(json['distanceLs']),
      isMainStar: json['isMainStar'] == true,
      isScoopable: json['isScoopable'] as bool?,
      spectralClass: json['spectralClass'] as String?,
      luminosity: json['luminosity'] as String?,
      ageMillionYears: _num(json['ageMillionYears']),
      solarMasses: _num(json['solarMasses']),
      solarRadii: _num(json['solarRadii']),
      earthMasses: _num(json['earthMasses']),
      radiusKm: _num(json['radiusKm']),
      gravityG: _num(json['gravityG']),
      temperatureK: _num(json['temperatureK']),
      pressureAtm: _num(json['pressureAtm']),
      landable: json['landable'] as bool?,
      atmosphere: json['atmosphere'] as String?,
      volcanism: json['volcanism'] as String?,
      terraformState: json['terraformState'] as String?,
      tidallyLocked: json['tidallyLocked'] as bool?,
      orbitalPeriodDays: _num(json['orbitalPeriodDays']),
      rotationPeriodDays: _num(json['rotationPeriodDays']),
      semiMajorAxisAu: _num(json['semiMajorAxisAu']),
      eccentricity: _num(json['eccentricity']),
      absoluteMagnitude: _num(json['absoluteMagnitude']),
      orbitalInclination: _num(json['orbitalInclination']),
      argumentOfPeriapsis: _num(json['argumentOfPeriapsis']),
      ascendingNode: _num(json['ascendingNode']),
      meanAnomaly: anomaly,
      anomalyEpoch: _anomalyEpoch(anomaly, json['anomalyEpoch']),
      axialTilt: _num(json['axialTilt']),
      reserveLevel: _asString(json['reserveLevel']),
      atmosphereComposition: _percentMap(json['atmosphereComposition']),
      solidComposition: _percentMap(json['solidComposition']),
      materials: _percentMap(json['materials']),
      rings: [
        if (json['rings'] is List)
          for (final r in json['rings'] as List) ?BodyRing.tryFromJson(r),
      ],
      scannedByPlayer: json['scannedByPlayer'] == true,
      wasDiscovered: json['wasDiscovered'] as bool?,
      wasMapped: json['wasMapped'] as bool?,
      wasFootfalled: json['wasFootfalled'] as bool?,
      knownToEdsm: json['knownToEdsm'] == true,
      edsmOnly: json['edsmOnly'] as bool?,
      edsmOnlyId: _asInt(json['edsmOnlyId']),
    );
  }
}

/// How EDSM answered, as far as the system map shows it.
enum EdsmStatus {
  /// Not asked (yet).
  unknown,

  /// Answered, bodies are included.
  ok,

  /// Answered from the local cache while EDSM could not be reached.
  stale,

  /// EDSM knows nothing about the system.
  notKnown,

  /// The lookup did not yield an answer and no cached bodies are available.
  unavailable,
}

/// A journal observation may precede the scan identifying the body.
typedef BodyReference = ({int? id, String? name});

const resourceReserveLevels = [
  'Pristine',
  'Major',
  'Common',
  'Low',
  'Depleted',
];

String? resourceReserveLevel(Object? value) {
  if (value is! String) return null;
  const suffix = 'Resources';
  final level = value.endsWith(suffix)
      ? value.substring(0, value.length - suffix.length)
      : value;
  return resourceReserveLevels.contains(level) ? level : null;
}

typedef SystemScanRows = ({
  String? reserveLevel,
  List<SystemBody> bodies,
  List<SystemStation> stations,
  List<Map<String, dynamic>> progress,
});

extension SystemScanContents on SystemScanRows {
  bool get isEmpty =>
      reserveLevel == null &&
      bodies.isEmpty &&
      stations.isEmpty &&
      progress.isEmpty;
}

/// What is known about the bodies of one system.
final class SystemMap {
  const SystemMap({
    required this.name,
    this.address,
    this._addressKey,
    this._reserveLevel,
    this.loadingScans = false,
    this.bodyCount,
    this.approachedBody,
    this.allBodiesFound = false,
    this.bodies = const [],
    this.stations = const [],
    this._simulated,
    this.edsm = EdsmStatus.unknown,
    this._sources,
  });

  final String name;
  final int? address;
  final String? _addressKey;

  /// Preserve all 64 bits for comparisons on web clients.
  String? get addressKey => _addressKey ?? address?.toString();

  final String? _reserveLevel;
  final bool loadingScans;

  /// A live scan or preview can arrive before the stored system details.
  String? get reserveLevel => _reserveLevel ?? bodyReserveLevel;

  String? get bodyReserveLevel {
    String? found;
    for (final body in bodies) {
      final level = resourceReserveLevel(body.reserveLevel);
      if (level == null) continue;
      if (found != null && found != level) return null;
      found = level;
    }
    return found;
  }

  /// How many bodies the system has, as the discovery scan of the player's
  /// ship or EDSM told.
  final int? bodyCount;

  /// Active `ApproachBody` until `LeaveBody` or the next arrival. Session only.
  final BodyReference? approachedBody;

  /// Whether the player scanned all bodies with the full spectrum scanner.
  final bool allBodiesFound;
  final List<SystemBody> bodies;
  final List<SystemStation> stations;
  final bool? _simulated;

  /// A simulated colony may consist entirely of surviving real stations.
  bool get simulated => _simulated ?? stations.any((s) => s.projected);

  final EdsmStatus edsm;

  // Clients can use different activities on the same live session. Keep the
  // original measurements, including fields left blank by the journal.
  final ({SystemMap journal, List<SystemBody> catalogue, int? count})? _sources;

  SystemMap get journalOnly => _sources?.journal ?? this;

  /// A view-local projection. Keep the journal and EDSM sources untouched.
  SystemMap withStations(
    List<SystemStation> facilities, {
    bool simulated = false,
  }) => SystemMap(
    name: name,
    address: address,
    addressKey: _addressKey,
    reserveLevel: _reserveLevel,
    loadingScans: loadingScans,
    bodyCount: bodyCount,
    approachedBody: approachedBody,
    allBodiesFound: allBodiesFound,
    bodies: bodies,
    stations: facilities,
    simulated: simulated,
    edsm: edsm,
    sources: _sources,
  );

  SystemMap withEdsm(
    List<SystemBody> catalogue,
    int? count,
    EdsmStatus status,
  ) {
    if (catalogue.isEmpty && count == null && status == EdsmStatus.unknown) {
      return this;
    }
    return SystemMap(
      name: name,
      address: address,
      addressKey: _addressKey,
      reserveLevel: _reserveLevel,
      loadingScans: loadingScans,
      bodyCount: bodyCount ?? count,
      approachedBody: approachedBody,
      allBodiesFound: allBodiesFound,
      stations: stations,
      bodies: catalogue.isEmpty ? bodies : mergeBodies(catalogue, bodies),
      edsm: status,
      sources: (journal: this, catalogue: catalogue, count: count),
    );
  }

  /// How many stars and planets are known.
  int get knownBodies => bodies.where((final b) => b.countsForDiscovery).length;

  int get edsmBodies => bodies
      .where((body) => body.knownToEdsm && body.countsForDiscovery)
      .length;

  Map<String, Object?> toJson() {
    // Send each source once. The receiver builds the same two views locally.
    if (_sources case final sources?) {
      return {
        ...sources.journal.toJson(),
        'edsm': edsm.name,
        'edsmBodies': [for (final body in sources.catalogue) body.toJson()],
        'edsmBodyCount': ?sources.count,
      };
    }
    return {
      'name': name,
      'address': ?systemAddressJson(address, _addressKey),
      'reserveLevel': ?_reserveLevel,
      if (loadingScans) 'loadingScans': true,
      if (bodyCount != null) 'bodyCount': bodyCount,
      if (approachedBody case final body?)
        'approachedBody': {'id': ?body.id, 'name': ?body.name},
      if (allBodiesFound) 'allBodiesFound': true,
      'edsm': edsm.name,
      'bodies': [for (final b in bodies) b.toJson()],
      if (stations.isNotEmpty)
        'stations': [for (final s in stations) s.toJson()],
    };
  }

  static SystemMap? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    final address = json['address'];
    final status =
        EdsmStatus.values.asNameMap()[json['edsm']] ?? EdsmStatus.unknown;
    final catalogue = json['edsmBodies'];
    final map = SystemMap(
      name: json['name'] as String,
      address: parseSystemAddress(address),
      addressKey: address is String ? address : null,
      reserveLevel: resourceReserveLevel(json['reserveLevel']),
      loadingScans: json['loadingScans'] == true,
      bodyCount: json['bodyCount'] as int?,
      approachedBody: switch (json['approachedBody']) {
        final Map<String, dynamic> body => (
          id: body['id'] as int?,
          name: body['name'] as String?,
        ),
        _ => null,
      },
      allBodiesFound: json['allBodiesFound'] == true,
      edsm: catalogue is List ? EdsmStatus.unknown : status,
      stations: [
        if (json['stations'] case final List<dynamic> items)
          for (final s in items) ?SystemStation.tryFromJson(s),
      ],
      bodies: [
        if (json['bodies'] is List)
          for (final b in json['bodies'] as List) ?SystemBody.tryFromJson(b),
      ],
    );
    if (catalogue is! List) return map;
    return map.withEdsm(
      [for (final b in catalogue) ?SystemBody.tryFromJson(b)],
      json['edsmBodyCount'] as int?,
      status,
    );
  }

  /// [edsm] and [journal] merged into the bodies of this system: a body in
  /// both has what the journal says on top of what EDSM says, and the bodies
  /// are ordered by their distance from the arrival star.
  static List<SystemBody> mergeBodies(
    final Iterable<SystemBody> edsm,
    final Iterable<SystemBody> journal,
  ) {
    final byId = <int, SystemBody>{};
    final byName = <String, SystemBody>{};
    final missingId = <String, SystemBody>{};
    for (final body in edsm.followedBy(journal)) {
      // Only fall back to a name when an old observation lacks a body ID.
      final name = body.name.toLowerCase();
      final id = body.id;
      final previous = id == null
          ? byName[name]
          : byId[id] ?? missingId.remove(name);
      final merged = previous?.merge(body) ?? body;
      byName[name] = merged;
      if (merged.id case final int key) {
        byId[key] = merged;
      } else {
        missingId[name] = merged;
      }
    }
    final list =
        byId.values
            .followedBy(missingId.values)
            .where(
              (final b) =>
                  b.kind == BodyKind.barycentre || b.countsForDiscovery,
            )
            .toList()
          ..sort((final a, final b) {
            final byDistance = (a.distanceLs ?? double.infinity).compareTo(
              b.distanceLs ?? double.infinity,
            );
            return byDistance != 0
                ? byDistance
                : (a.id ?? 0).compareTo(b.id ?? 0);
          });
    return list;
  }
}

double? _num(final Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

DateTime? _anomalyEpoch(final double? anomaly, final Object? timestamp) {
  if (anomaly == null || timestamp is! String) return null;
  final time = DateTime.tryParse(timestamp);
  return time != null && time.isUtc ? time : null;
}

// Both sources give axial tilt in radians and the orbital angles in degrees.
double? _degrees(final Object? radians) {
  final value = _num(radians);
  return value == null ? null : value * 180 / math.pi;
}

Map<String, double> _percentList(final Object? json) => {
  if (json is List)
    for (final entry in json)
      if (entry is Map && entry['Name'] is String)
        (entry['Name'] as String): ?_num(entry['Percent']),
};

Map<String, double> _percentMap(final Object? json, {final double scale = 1}) =>
    {
      if (json is Map)
        for (final entry in json.entries)
          if (_num(entry.value) case final percent?)
            entry.key.toString(): percent * scale,
    };

double? _div(final double? value, final double divisor) =>
    value == null ? null : value / divisor;

String? _emptyToNull(final String? value) =>
    value == null || value.isEmpty || value.toLowerCase() == 'none'
    ? null
    : value;

String? _atmosphereName(final String? value) =>
    switch (value?.trim().toLowerCase()) {
      'none' || 'no atmosphere' => 'No atmosphere',
      null || '' => null,
      _ => value?.trim(),
    };

/// Prefer the journal's atmosphere type and keep explicit absence distinct
/// from a basic scan without atmosphere data.
String? _atmosphere(final Map<String, dynamic> json) {
  final type = SystemBody._asString(json['AtmosphereType']);
  final text = SystemBody._asString(json['Atmosphere']);
  return _atmosphereName(type) ??
      _atmosphereName(text) ??
      (type != null || text != null ? 'No atmosphere' : null);
}

String? _ringClass(final String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'eRingClass_(\w+)').firstMatch(raw);
  final name = match?.group(1) ?? raw;
  if (name == 'Metalic') return 'Metallic';
  return name.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ');
}

bool _beltName(final String name) => name.toLowerCase().endsWith(' belt');

String _fullRingName(final String body, final String ring) =>
    _shortRingName.hasMatch(ring) ? '$body $ring' : ring;

List<BodyRing> _mergeRings(
  final String owner,
  final List<BodyRing> before,
  final List<BodyRing> after,
) {
  if (after.isEmpty) return before;
  if (before.isEmpty) return after;
  final rings = {
    for (final ring in before)
      _fullRingName(owner, ring.name).toLowerCase(): ring,
  };
  for (final ring in after) {
    final key = _fullRingName(owner, ring.name).toLowerCase();
    rings[key] = rings[key]?.merge(ring) ?? ring;
  }
  return rings.values.toList();
}

/// Use the same class descriptions as the catalogue for journal scans.
String starClassName(final String type) => switch (type) {
  'DAO' || 'DO' || 'DOV' || 'DX' => 'White Dwarf ($type) Star',
  _ when type.startsWith('C') => 'Carbon Star ($type)',
  _ => spanshStarName(type) ?? '$type Star',
};
