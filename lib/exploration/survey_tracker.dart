import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';

/// Where the survey of a system stands: what the player should do next.
enum SurveyStep {
  /// Fire the discovery scanner ("honk"): until then nobody knows how many
  /// bodies there are.
  honk,

  /// Find the bodies in the Full Spectrum Scanner.
  fss,

  /// Map the bodies worth it with the Detailed Surface Scanner.
  map,

  /// Land and sample the organisms found.
  bio,

  /// Nothing left to do here.
  done,
}

/// One organism genus on a body, and how far its sampling got.
class SurveyGenus {
  const SurveyGenus({required this.id, required this.name, this.samples = 0});

  /// The journal's symbol (`$Codex_Ent_Bacterial_Genus_Name;`): what
  /// `SAASignalsFound` and `ScanOrganic` have in common.
  final String id;
  final String name;

  /// 0 to 3: logged, sampled, analysed.
  final int samples;

  bool get done => samples >= 3;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 's': samples};

  static SurveyGenus? tryFromJson(final Object? j) =>
      j is Map && j['id'] is String && j['name'] is String
      ? SurveyGenus(
          id: j['id'] as String,
          name: j['name'] as String,
          samples: (j['s'] as num?)?.toInt() ?? 0,
        )
      : null;
}

/// A star or planet of the surveyed system, as far as the scans told.
class SurveyBody {
  const SurveyBody({
    required this.id,
    required this.name,
    this.star = false,
    this.subType,
    this.terraformable = false,
    this.landable,
    this.distanceLs,
    this.scanned = false,
    this.wasMapped,
    this.scanValue,
    this.mapValue,
    this.mapped = false,
    this.bio = 0,
    this.geo = 0,
    this.genuses = const [],
  });

  final int id;
  final String name;
  final bool star;

  /// `Earth-like world`, `G (White-Yellow) Star`, ...
  final String? subType;
  final bool terraformable;
  final bool? landable;
  final double? distanceLs;

  /// Whether a `Scan` told about it; signals may come first.
  final bool scanned;
  final bool? wasMapped;

  /// What the scan and the mapping sell for, estimated, see `body_value.dart`.
  final int? scanValue;
  final int? mapValue;

  /// Whether the player mapped it (`SAAScanComplete`).
  final bool mapped;

  /// Biological and geological signals (`FSSBodySignals`, `SAASignalsFound`).
  final int bio;
  final int geo;

  /// The genera of the biological signals, known once the body is mapped.
  final List<SurveyGenus> genuses;

  String get _class => (subType ?? '').toLowerCase();

  /// The classes which are worth mapping for their own sake.
  bool get valuableClass =>
      _class.contains('earth-like') ||
      _class.contains('earthlike') ||
      _class.contains('water world') ||
      _class.contains('ammonia');

  /// Whether mapping it pays, or is needed to find its organisms.
  bool get worthMapping => !star && (valuableClass || terraformable || bio > 0);

  /// Every organism of the body analysed.
  bool get bioDone =>
      bio > 0 && genuses.length >= bio && genuses.every((final g) => g.done);

  int get analysed => genuses.where((final g) => g.done).length;

  SurveyBody copyWith({
    final String? name,
    final bool? star,
    final String? subType,
    final bool? terraformable,
    final bool? landable,
    final double? distanceLs,
    final bool? scanned,
    final bool? wasMapped,
    final int? scanValue,
    final int? mapValue,
    final bool? mapped,
    final int? bio,
    final int? geo,
    final List<SurveyGenus>? genuses,
  }) => SurveyBody(
    id: id,
    name: name ?? this.name,
    star: star ?? this.star,
    subType: subType ?? this.subType,
    terraformable: terraformable ?? this.terraformable,
    landable: landable ?? this.landable,
    distanceLs: distanceLs ?? this.distanceLs,
    scanned: scanned ?? this.scanned,
    wasMapped: wasMapped ?? this.wasMapped,
    scanValue: scanValue ?? this.scanValue,
    mapValue: mapValue ?? this.mapValue,
    mapped: mapped ?? this.mapped,
    bio: bio ?? this.bio,
    geo: geo ?? this.geo,
    genuses: genuses ?? this.genuses,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (star) 'star': true,
    'type': ?subType,
    if (terraformable) 'tf': true,
    'land': ?landable,
    'ls': ?distanceLs,
    if (scanned) 'scanned': true,
    'wasMapped': ?wasMapped,
    'sv': ?scanValue,
    'mv': ?mapValue,
    if (mapped) 'mapped': true,
    if (bio > 0) 'bio': bio,
    if (geo > 0) 'geo': geo,
    if (genuses.isNotEmpty) 'genuses': [for (final g in genuses) g.toJson()],
  };

  static SurveyBody? tryFromJson(final Object? j) {
    if (j is! Map || j['id'] is! int || j['name'] is! String) return null;
    int? i(final String k) => (j[k] as num?)?.toInt();
    final genuses = j['genuses'];
    return SurveyBody(
      id: j['id'] as int,
      name: j['name'] as String,
      star: j['star'] == true,
      subType: j['type'] is String ? j['type'] as String : null,
      terraformable: j['tf'] == true,
      landable: j['land'] is bool ? j['land'] as bool : null,
      distanceLs: (j['ls'] as num?)?.toDouble(),
      scanned: j['scanned'] == true,
      wasMapped: j['wasMapped'] is bool ? j['wasMapped'] as bool : null,
      scanValue: i('sv'),
      mapValue: i('mv'),
      mapped: j['mapped'] == true,
      bio: i('bio') ?? 0,
      geo: i('geo') ?? 0,
      genuses: [
        if (genuses is List)
          for (final g in genuses) ?SurveyGenus.tryFromJson(g),
      ],
    );
  }
}

/// The survey of the system the player is in.
class SystemSurvey {
  const SystemSurvey({
    this.system,
    this.address,
    this.honked = false,
    this.bodyCount,
    this.nonBodyCount,
    this.allFound = false,
    this.bodies = const [],
  });

  final String? system;
  final int? address;

  /// Whether the discovery scanner was fired here (`FSSDiscoveryScan`).
  final bool honked;

  /// Stars and planets of the system, known after the honk.
  final int? bodyCount;

  /// Signals which are not bodies: stations, USS, ...
  final int? nonBodyCount;

  /// `FSSAllBodiesFound`.
  final bool allFound;

  /// In the order they were found.
  final List<SurveyBody> bodies;

  bool get isEmpty => system == null;

  /// Stars and planets scanned.
  int get scanned => bodies.where((final b) => b.scanned).length;

  bool get fssDone => allFound || (bodyCount != null && scanned >= bodyCount!);

  /// The bodies worth mapping: not yet mapped first, then the nearest.
  List<SurveyBody> get mapTargets =>
      bodies.where((final b) => b.worthMapping).toList()..sort((a, b) {
        if (a.mapped != b.mapped) return a.mapped ? 1 : -1;
        return (a.distanceLs ?? double.infinity).compareTo(
          b.distanceLs ?? double.infinity,
        );
      });

  /// The bodies with organisms: unfinished first, most signals first.
  List<SurveyBody> get bioTargets =>
      bodies.where((final b) => b.bio > 0).toList()..sort((a, b) {
        if (a.bioDone != b.bioDone) return a.bioDone ? 1 : -1;
        return b.bio.compareTo(a.bio);
      });

  SurveyStep get step {
    if (!honked && !fssDone) return SurveyStep.honk;
    if (!fssDone) return SurveyStep.fss;
    if (mapTargets.any((final b) => !b.mapped)) return SurveyStep.map;
    if (bioTargets.any((final b) => !b.bioDone)) return SurveyStep.bio;
    return SurveyStep.done;
  }

  Map<String, Object?> toJson() => {
    'system': ?system,
    'address': ?address,
    if (honked) 'honked': true,
    'bodyCount': ?bodyCount,
    'nonBodyCount': ?nonBodyCount,
    if (allFound) 'allFound': true,
    'bodies': [for (final b in bodies) b.toJson()],
  };

  static SystemSurvey tryFromJson(final Object? j) {
    if (j is! Map) return const SystemSurvey();
    final bodies = j['bodies'];
    return SystemSurvey(
      system: j['system'] is String ? j['system'] as String : null,
      address: (j['address'] as num?)?.toInt(),
      honked: j['honked'] == true,
      bodyCount: (j['bodyCount'] as num?)?.toInt(),
      nonBodyCount: (j['nonBodyCount'] as num?)?.toInt(),
      allFound: j['allFound'] == true,
      bodies: [
        if (bodies is List)
          for (final b in bodies) ?SurveyBody.tryFromJson(b),
      ],
    );
  }
}

/// Folds the exploration events of the system the player is in into a
/// [SystemSurvey]: `FSDJump`, `CarrierJump` and `Location` start a new one for
/// another system; `FSSDiscoveryScan` (the honk), `Scan`, `FSSAllBodiesFound`,
/// `FSSBodySignals`, `SAAScanComplete`, `SAASignalsFound` and `ScanOrganic`
/// fill it. Events of other systems (by `SystemAddress`) are left out.
class SurveyTracker {
  SystemSurvey _survey = const SystemSurvey();
  SystemSurvey get survey => _survey;

  /// The bodies by id, in the order they were found.
  final Map<int, SurveyBody> _bodies = {};

  void clear() {
    _survey = const SystemSurvey();
    _bodies.clear();
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static int? _i(final Object? v) => v is num ? v.toInt() : null;

  bool _here(final Map<String, dynamic> j) {
    final address = _i(j['SystemAddress']);
    return address == null ||
        _survey.address == null ||
        address == _survey.address;
  }

  void _publish({
    final bool? honked,
    final int? bodyCount,
    final int? nonBodyCount,
    final bool? allFound,
  }) {
    final s = _survey;
    _survey = SystemSurvey(
      system: s.system,
      address: s.address,
      honked: honked ?? s.honked,
      bodyCount: bodyCount ?? s.bodyCount,
      nonBodyCount: nonBodyCount ?? s.nonBodyCount,
      allFound: allFound ?? s.allFound,
      bodies: List.unmodifiable(_bodies.values),
    );
  }

  SurveyBody _body(final int id, final String? name) =>
      _bodies[id] ?? SurveyBody(id: id, name: name ?? '#$id');

  static (int bio, int geo) _signals(final Object? list) {
    var bio = 0, geo = 0;
    if (list is List) {
      for (final s in list) {
        if (s is! Map) continue;
        final type = '${s['Type']}'.toLowerCase();
        final count = _i(s['Count']) ?? 0;
        if (type.contains('biological')) bio += count;
        if (type.contains('geological')) geo += count;
      }
    }
    return (bio, geo);
  }

  /// Takes the journal event [j] into account; returns whether the survey
  /// changed.
  bool apply(final Map<String, dynamic> j) {
    final before = _survey;
    switch (j['event']) {
      case 'Location' || 'FSDJump' || 'CarrierJump':
        final name = _s(j['StarSystem']);
        final address = _i(j['SystemAddress']);
        if (name == null) return false;
        if (address != null && address == _survey.address) return false;
        if (address == null && name == _survey.system) return false;
        _bodies.clear();
        _survey = SystemSurvey(system: name, address: address);
        return true;
      case 'FSSDiscoveryScan':
        if (!_here(j)) return false;
        _publish(
          honked: true,
          bodyCount: _i(j['BodyCount']),
          nonBodyCount: _i(j['NonBodyCount']),
        );
      case 'FSSAllBodiesFound':
        if (!_here(j)) return false;
        _publish(allFound: true);
      case 'Scan':
        if (!_here(j) || j['ScanType'] == 'NavBeaconDetail') return false;
        final id = _i(j['BodyID']);
        final scan = SystemBody.fromScan(j);
        // Belt clusters are no stars and no planets, and the honk does not
        // count them.
        if (id == null ||
            scan == null ||
            (_s(j['StarType']) == null && _s(j['PlanetClass']) == null)) {
          return false;
        }
        final firstDiscovered = j['WasDiscovered'] == false;
        _bodies[id] = _body(id, scan.name).copyWith(
          name: scan.name,
          star: scan.kind == BodyKind.star,
          subType: scan.subType,
          terraformable: scan.isTerraformable,
          landable: scan.landable,
          distanceLs: scan.distanceLs,
          scanned: true,
          wasMapped: scan.wasMapped,
          scanValue: estimateScanValue(scan, firstDiscovered: firstDiscovered),
          mapValue: estimateMappingValue(
            scan,
            firstMapped: scan.wasMapped == false,
          ),
        );
        _publish();
      case 'FSSBodySignals' || 'SAASignalsFound':
        final id = _i(j['BodyID']);
        if (!_here(j) || id == null) return false;
        final (bio, geo) = _signals(j['Signals']);
        final body = _body(id, _s(j['BodyName']));
        final known = {for (final g in body.genuses) g.id: g};
        final genuses = j['Genuses'];
        _bodies[id] = body.copyWith(
          bio: bio,
          geo: geo,
          genuses: genuses is! List
              ? null
              : [
                  for (final g in genuses)
                    if (g is Map)
                      if (_s(g['Genus']) case final gid?)
                        known[gid] ??
                            SurveyGenus(
                              id: gid,
                              name: _s(g['Genus_Localised']) ?? gid,
                            ),
                ],
        );
        _publish();
      case 'SAAScanComplete':
        final id = _i(j['BodyID']);
        if (!_here(j) || id == null) return false;
        _bodies[id] = _body(id, _s(j['BodyName'])).copyWith(mapped: true);
        _publish();
      case 'ScanOrganic':
        final id = _i(j['Body']);
        final genus = _s(j['Genus']);
        if (!_here(j) || id == null || genus == null) return false;
        final samples = switch (j['ScanType']) {
          'Log' => 1,
          'Sample' => 2,
          'Analyse' => 3,
          _ => 0,
        };
        if (samples == 0) return false;
        final body = _body(id, null);
        final name = _s(j['Genus_Localised']) ?? genus;
        final genuses = [...body.genuses];
        final at = genuses.indexWhere((final g) => g.id == genus);
        final next = SurveyGenus(id: genus, name: name, samples: samples);
        if (at < 0) {
          genuses.add(next);
        } else if (genuses[at].samples < samples) {
          genuses[at] = next;
        }
        _bodies[id] = body.copyWith(
          genuses: genuses,
          // Sampling tells there is life even without the signal scan.
          bio: body.bio < genuses.length ? genuses.length : null,
        );
        _publish();
      default:
        return false;
    }
    return before.toJson().toString() != _survey.toJson().toString();
  }
}
