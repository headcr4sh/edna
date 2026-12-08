/// The bodies of a star system, the way the system map shows them.
///
/// Two sources feed it, see [SystemBody.fromScan] and [SystemBody.fromEdsm]:
/// the `Scan` events of the player journal - exactly what the player scanned,
/// right now - and EDSM, which knows what other commanders scanned. Both are
/// merged by [SystemBody.merge]. Units are the ones the game shows: kilometres,
/// gravity in g, atmospheric pressure in atmospheres, periods in days and
/// distances to the star in light seconds or AU.
library;

const double _metresPerKm = 1000;
const double _gravityOfEarth = 9.80665;
const double _pascalPerAtmosphere = 101325;
const double _metresPerAu = 149597870700;
const double _secondsPerDay = 86400;
const double _solarRadiusMetres = 695700000;

/// What a body orbits: the `Parents` of a journal `Scan`, e.g. `{Planet: 3}`.
final class BodyParent {
  const BodyParent(this.type, this.id);

  /// `Star`, `Planet` or `Null` (a barycentre).
  final String type;
  final int id;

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

/// A ring or an asteroid belt of a body.
final class BodyRing {
  const BodyRing({required this.name, this.type});
  final String name;
  final String? type;

  Map<String, Object?> toJson() => {
    'name': name,
    if (type != null) 'type': type,
  };

  static BodyRing? tryFromJson(final Object? json) =>
      json is Map && json['name'] is String
      ? BodyRing(name: json['name'] as String, type: json['type'] as String?)
      : null;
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
    this.materials = const {},
    this.rings = const [],
    this.scannedByPlayer = false,
    this.wasDiscovered,
    this.wasMapped,
    this.knownToEdsm = false,
  });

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

  /// Percent of every material of the surface, by name.
  final Map<String, double> materials;
  final List<BodyRing> rings;

  /// Whether the player scanned this body in the session the journal shows.
  final bool scannedByPlayer;

  /// Whether somebody scanned the body before the player did (journal), or
  /// `null` if not known.
  final bool? wasDiscovered;
  final bool? wasMapped;

  /// Whether EDSM knows the body.
  final bool knownToEdsm;

  /// The body this one orbits for display, skipping barycentres; `null` for
  /// bodies which orbit the system's centre.
  BodyParent? get orbitedBody {
    for (final parent in parents) {
      if (parent.type != 'Null') return parent;
    }
    return null;
  }

  bool get isTerraformable =>
      terraformState != null &&
      terraformState!.isNotEmpty &&
      terraformState!.toLowerCase() != 'terraformed' &&
      terraformState!.toLowerCase() != 'none';

  /// A body of the journal: `Scan` or `ScanBaryCentre`.
  static SystemBody? fromScan(final Map<String, dynamic> json) {
    final event = json['event'];
    final name = _asString(json['BodyName']);
    final id = _asInt(json['BodyID']);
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
              scannedByPlayer: true,
            );
    }
    if (name == null) return null;
    final starType = _asString(json['StarType']);
    final isStar = starType != null;
    final radiusMetres = _num(json['Radius']);
    final materials = <String, double>{
      if (json['Materials'] is List)
        for (final m in json['Materials'] as List)
          if (m is Map && m['Name'] is String && m['Percent'] is num)
            (m['Name'] as String): (m['Percent'] as num).toDouble(),
    };
    final rings = <BodyRing>[
      if (json['Rings'] is List)
        for (final r in json['Rings'] as List)
          if (r is Map && r['Name'] is String)
            BodyRing(
              name: r['Name'] as String,
              type: _ringClass(_asString(r['RingClass'])),
            ),
    ];
    final distance = _num(json['DistanceFromArrivalLS']);
    return SystemBody(
      id: id,
      name: name,
      kind: isStar ? BodyKind.star : BodyKind.planet,
      subType: isStar ? _starClass(starType) : _asString(json['PlanetClass']),
      parents: BodyParent.listFrom(json['Parents']),
      distanceLs: distance,
      isMainStar: isStar && distance == 0,
      spectralClass: isStar ? '$starType${json['Subclass'] ?? ''}' : null,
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
      volcanism: _emptyToNull(_asString(json['Volcanism'])),
      terraformState: _emptyToNull(_asString(json['TerraformState'])),
      tidallyLocked: _asBool(json['TidalLock']),
      orbitalPeriodDays: _div(_num(json['OrbitalPeriod']), _secondsPerDay),
      rotationPeriodDays: _div(_num(json['RotationPeriod']), _secondsPerDay),
      semiMajorAxisAu: _div(_num(json['SemiMajorAxis']), _metresPerAu),
      eccentricity: _num(json['Eccentricity']),
      materials: materials,
      rings: rings,
      scannedByPlayer: true,
      wasDiscovered: _asBool(json['WasDiscovered']),
      wasMapped: _asBool(json['WasMapped']),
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
    if (name == null) return null;
    final isStar = json['type'] == 'Star';
    final rings = <BodyRing>[
      for (final key in const ['rings', 'belts'])
        if (json[key] is List)
          for (final r in json[key] as List)
            if (r is Map && r['name'] is String)
              BodyRing(name: r['name'] as String, type: r['type'] as String?),
    ];
    final materials = <String, double>{
      if (json['materials'] is Map)
        for (final m in (json['materials'] as Map).entries)
          if (m.value is num) m.key.toString(): (m.value as num).toDouble(),
    };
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
      atmosphere: _emptyToNull(json['atmosphereType'] as String?),
      volcanism: _emptyToNull(json['volcanismType'] as String?),
      terraformState: _emptyToNull(json['terraformingState'] as String?),
      tidallyLocked: json['rotationalPeriodTidallyLocked'] as bool?,
      orbitalPeriodDays: _num(json['orbitalPeriod']),
      rotationPeriodDays: _num(json['rotationalPeriod']),
      semiMajorAxisAu: _num(json['semiMajorAxis']),
      eccentricity: _num(json['orbitalEccentricity']),
      materials: materials,
      rings: rings,
      knownToEdsm: true,
    );
  }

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
    materials: other.materials.isNotEmpty ? other.materials : materials,
    rings: other.rings.isNotEmpty ? other.rings : rings,
    scannedByPlayer: other.scannedByPlayer || scannedByPlayer,
    wasDiscovered: other.wasDiscovered ?? wasDiscovered,
    wasMapped: other.wasMapped ?? wasMapped,
    knownToEdsm: other.knownToEdsm || knownToEdsm,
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
    if (materials.isNotEmpty) 'materials': materials,
    if (rings.isNotEmpty) 'rings': [for (final r in rings) r.toJson()],
    if (scannedByPlayer) 'scannedByPlayer': true,
    if (wasDiscovered != null) 'wasDiscovered': wasDiscovered,
    if (wasMapped != null) 'wasMapped': wasMapped,
    if (knownToEdsm) 'knownToEdsm': true,
  };

  static SystemBody? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final kind = BodyKind.values.asNameMap()[json['kind']];
    if (name is! String || kind == null) return null;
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
      materials: {
        if (json['materials'] is Map)
          for (final m in (json['materials'] as Map).entries)
            if (m.value is num) m.key.toString(): (m.value as num).toDouble(),
      },
      rings: [
        if (json['rings'] is List)
          for (final r in json['rings'] as List) ?BodyRing.tryFromJson(r),
      ],
      scannedByPlayer: json['scannedByPlayer'] == true,
      wasDiscovered: json['wasDiscovered'] as bool?,
      wasMapped: json['wasMapped'] as bool?,
      knownToEdsm: json['knownToEdsm'] == true,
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

  /// EDSM could not be reached and nothing is cached.
  unavailable,
}

/// The system the player is in and all that is known about its bodies.
final class SystemMap {
  const SystemMap({
    required this.name,
    this.address,
    this.bodyCount,
    this.allBodiesFound = false,
    this.bodies = const [],
    this.edsm = EdsmStatus.unknown,
  });

  final String name;
  final int? address;

  /// How many bodies the system has, as the discovery scan of the player's
  /// ship or EDSM told.
  final int? bodyCount;

  /// Whether the player scanned all bodies with the full spectrum scanner.
  final bool allBodiesFound;
  final List<SystemBody> bodies;
  final EdsmStatus edsm;

  /// How many bodies (not counting barycentres) are known.
  int get knownBodies =>
      bodies.where((final b) => b.kind != BodyKind.barycentre).length;

  Map<String, Object?> toJson() => {
    'name': name,
    if (address != null) 'address': address,
    if (bodyCount != null) 'bodyCount': bodyCount,
    if (allBodiesFound) 'allBodiesFound': true,
    'edsm': edsm.name,
    'bodies': [for (final b in bodies) b.toJson()],
  };

  static SystemMap? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    return SystemMap(
      name: json['name'] as String,
      address: json['address'] as int?,
      bodyCount: json['bodyCount'] as int?,
      allBodiesFound: json['allBodiesFound'] == true,
      edsm: EdsmStatus.values.asNameMap()[json['edsm']] ?? EdsmStatus.unknown,
      bodies: [
        if (json['bodies'] is List)
          for (final b in json['bodies'] as List) ?SystemBody.tryFromJson(b),
      ],
    );
  }

  /// [edsm] and [journal] merged into the bodies of this system: a body in
  /// both has what the journal says on top of what EDSM says, and the bodies
  /// are ordered by their distance from the arrival star.
  static List<SystemBody> mergeBodies(
    final Iterable<SystemBody> edsm,
    final Iterable<SystemBody> journal,
  ) {
    final byKey = <String, SystemBody>{};
    String keyOf(final SystemBody b) =>
        b.id != null ? '#${b.id}' : b.name.toLowerCase();
    for (final body in edsm) {
      byKey[keyOf(body)] = body;
    }
    for (final body in journal) {
      // The same body is found by its id or, if one source lacks it, by name.
      final existing =
          byKey[keyOf(body)] ??
          byKey.values.cast<SystemBody?>().firstWhere(
            (final e) => e!.name.toLowerCase() == body.name.toLowerCase(),
            orElse: () => null,
          );
      if (existing == null) {
        byKey[keyOf(body)] = body;
      } else {
        byKey[keyOf(existing)] = existing.merge(body);
      }
    }
    final list = byKey.values.toList()
      ..sort((final a, final b) {
        final byDistance = (a.distanceLs ?? double.infinity).compareTo(
          b.distanceLs ?? double.infinity,
        );
        return byDistance != 0 ? byDistance : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return list;
  }
}

double? _num(final Object? value) => value is num ? value.toDouble() : null;

double? _div(final double? value, final double divisor) =>
    value == null ? null : value / divisor;

String? _emptyToNull(final String? value) =>
    value == null || value.isEmpty || value.toLowerCase() == 'none'
    ? null
    : value;

/// `$:GasGiant_Class1;` style localisation keys and plain names both occur in
/// the journal; only plain text is shown.
String? _atmosphere(final Map<String, dynamic> json) {
  final text =
      (json['AtmosphereType'] as String?) ?? (json['Atmosphere'] as String?);
  if (text == null || text.isEmpty || text.toLowerCase() == 'none') return null;
  return text;
}

String? _ringClass(final String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'eRingClass_(\w+)').firstMatch(raw);
  final name = match?.group(1) ?? raw;
  return name.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ');
}

/// The journal names a star by its spectral letters (`F`, `M`, `TTS`,
/// `H`, `N` ...), EDSM by a description; this gives the former a description.
String _starClass(final String type) => switch (type) {
  'O' => 'O (Blue-White) Star',
  'B' => 'B (Blue-White) Star',
  'A' => 'A (Blue-White) Star',
  'F' => 'F (White) Star',
  'G' => 'G (White-Yellow) Star',
  'K' => 'K (Yellow-Orange) Star',
  'M' => 'M (Red dwarf) Star',
  'L' => 'L (Brown dwarf) Star',
  'T' => 'T (Brown dwarf) Star',
  'Y' => 'Y (Brown dwarf) Star',
  'TTS' => 'T Tauri Star',
  'AeBe' => 'Herbig Ae/Be Star',
  'W' || 'WN' || 'WNC' || 'WC' || 'WO' => 'Wolf-Rayet Star',
  'N' => 'Neutron Star',
  'H' => 'Black Hole',
  'SupermassiveBlackHole' => 'Supermassive Black Hole',
  'D' ||
  'DA' ||
  'DAB' ||
  'DAO' ||
  'DAZ' ||
  'DAV' ||
  'DB' ||
  'DBZ' ||
  'DBV' ||
  'DO' ||
  'DOV' ||
  'DQ' ||
  'DC' ||
  'DCV' ||
  'DX' => 'White Dwarf ($type) Star',
  _ => type.startsWith('C') ? 'Carbon Star ($type)' : '$type Star',
};
