import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/exploration/bio_prediction.dart';
import 'package:edna/exploration/geo_prediction.dart';
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_options.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/scan_events.dart';
import 'package:edna/system_map/system_body.dart';

/// Where the survey of a system stands: what the player should do next.
enum SurveyStep {
  /// Fire the discovery scanner ("honk") to confirm the system's body count.
  honk,

  /// Find the bodies in the Full Spectrum Scanner.
  fss,

  /// Map the bodies worth it with the Detailed Surface Scanner.
  map,

  /// Log the organisms in the Codex and collect their samples.
  bio,

  /// Nothing left to do here.
  done,
}

/// One biological signal on a body and its journal-confirmed progress.
class SurveyGenus {
  const SurveyGenus({
    required this.id,
    required this.name,
    this.samples = 0,
    this.symbol,
    this.identifiedName,
    this.codexScanned = false,
  });

  /// The journal's symbol (`$Codex_Ent_Bacterial_Genus_Name;`): what
  /// `SAASignalsFound` and `ScanOrganic` have in common.
  final String id;
  final String name;

  /// 0 to 3: logged, sampled, analysed.
  final int samples;

  /// The variant or species symbol, once identified by a scan.
  final String? symbol;

  /// The identified species or variant in the language of the game.
  final String? identifiedName;

  /// Whether this signal was logged for the Codex on this body.
  final bool codexScanned;

  /// Whether the genetic sampling is complete.
  bool get done => samples >= 3;

  /// The identified species and its reference value, when catalogued.
  BioSpecies? get species => bioSpecies(symbol);

  /// Prefer the journal's localised name, retaining the variant when known.
  String? get speciesName {
    final variant = symbol;
    if (variant == null) return identifiedName;
    return identifiedName ?? bioCodexEntry(variant)?.name ?? species?.name;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    's': samples,
    'symbol': ?symbol,
    'identifiedName': ?identifiedName,
    if (codexScanned) 'codexScanned': true,
  };

  static SurveyGenus? tryFromJson(final Object? j) =>
      j is Map && j['id'] is String && j['name'] is String
      ? SurveyGenus(
          id: j['id'] as String,
          name: j['name'] as String,
          samples: (j['s'] as num?)?.toInt() ?? 0,
          symbol: j['symbol'] is String ? j['symbol'] as String : null,
          identifiedName: j['identifiedName'] is String
              ? j['identifiedName'] as String
              : null,
          codexScanned: j['codexScanned'] == true,
        )
      : null;
}

/// A surface signal reported separately from biology, geology and mining.
class SurveySurfaceSignal {
  const SurveySurfaceSignal({
    required this.type,
    required this.count,
    this.name,
  });

  /// The canonical journal signal type.
  final String type;

  /// The reported number of sites of this type.
  final int count;

  /// The game's localised name for a signal type the app does not translate.
  final String? name;

  String get label => switch (type) {
    'guardian' => tr('Guardian signals'),
    'thargoid' => tr('Thargoid signals'),
    'human' => tr('Human signals'),
    'other' => tr('Other surface signals'),
    _ => name ?? type,
  };

  Map<String, Object?> toJson() => {
    'type': type,
    'count': count,
    'name': ?name,
  };

  static SurveySurfaceSignal? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['type'] is! String ||
        json['count'] is! int ||
        (json['count'] as int) <= 0) {
      return null;
    }
    return SurveySurfaceSignal(
      type: json['type'] as String,
      count: json['count'] as int,
      name: json['name'] is String ? json['name'] as String : null,
    );
  }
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
    this.mappingEfficient,
    this.bio = 0,
    this.geo = 0,
    this.geologicalFeatures = const {},
    this.surfaceSignals = const [],
    this.curiosities = const [],
    this.genuses = const [],
    this.generaKnown = false,
    this.predictedSpecies = const [],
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

  /// Whether this body was already mapped before the current survey mapped it.
  final bool? wasMapped;

  /// What the scan and the mapping sell for, estimated, see `body_value.dart`.
  final int? scanValue;
  final int? mapValue;

  /// The estimated combined scan and surface mapping payout.
  int? get valueWhenMapped =>
      mapValue == null ? null : mapValue! + (scanValue ?? 0);

  /// Whether the player mapped it (`SAAScanComplete`).
  final bool mapped;

  /// Stars only need a scan. Planets and moons need a surface map.
  bool get targetDone => star ? scanned : mapped;

  /// The value shown in Interesting bodies.
  int? get targetValue => star ? scanValue : valueWhenMapped;

  /// Whether this mapping met the probe target, if reported by the journal.
  final bool? mappingEfficient;

  /// Biological and geological signals (`FSSBodySignals`, `SAASignalsFound`).
  final int bio;
  final int geo;

  /// Geological features logged for this body, by Codex symbol.
  final Map<String, String> geologicalFeatures;

  bool get hasGeology => geo > 0 || geologicalFeatures.isNotEmpty;

  /// The DSS count can be lower than the number of features found.
  /// Remove only the features already identified on this body.
  List<GeoFeature> possibleGeology(SystemBody? source) {
    final volcanism = source?.volcanism;
    final type = subType ?? source?.subType;
    if (geo <= 0 ||
        volcanism == null ||
        type == null ||
        source?.landable == false) {
      return const [];
    }
    return [
      for (final feature in GeoFeature.predict(type, volcanism))
        if (!geologicalFeatures.containsKey(feature.entry.symbol)) feature,
    ];
  }

  bool _matchesGeology(SurveyOptions options, SystemBody? source) {
    if (!hasGeology || !options.includes(BodyInterest.geological)) return false;
    // With all types enabled, a signal count alone is enough.
    if (options.disabledGeo.isEmpty) return true;
    if (geologicalFeatures.isNotEmpty &&
        GeoFeature.values.any(
          (feature) =>
              options.includesGeo(feature) &&
              geologicalFeatures.containsKey(feature.entry.symbol),
        )) {
      return true;
    }
    return possibleGeology(source).any(options.includesGeo);
  }

  /// Other features that warrant a closer look, such as Guardian sites.
  final List<SurveySurfaceSignal> surfaceSignals;

  /// Derived from the current system map, never saved as journal data.
  final List<SurveyCuriosity> curiosities;

  /// The genera of the biological signals, known once the body is mapped.
  final List<SurveyGenus> genuses;

  /// Whether detailed surface scanning reported the genera.
  final bool generaKnown;

  /// English catalogue names matching the planet's scan and habitat rules.
  final List<String> predictedSpecies;

  /// Habitat matches still compatible with the organic signals on this body.
  List<BioSpecies> get possibleSpecies {
    final open = {
      for (final g in genuses)
        if (g.symbol == null) bioSymbol(g.id),
    };
    final identified = {
      for (final g in genuses)
        if (g.symbol != null) bioSymbol(g.id),
    };
    return [
      for (final name in predictedSpecies)
        if (bioSpeciesByName[name] case final candidate?)
          if (open.contains(candidate.genus) ||
              (!generaKnown &&
                  genuses.length < bio &&
                  !identified.contains(candidate.genus)))
            candidate,
    ];
  }

  /// Signals with neither an identified species nor a matching prediction.
  /// Species of one genus are alternatives for the same signal.
  int get unpredictedBioSignals {
    final genera = {for (final candidate in possibleSpecies) candidate.genus};
    var missing = 0;
    for (final signal in genuses) {
      final matched = genera.remove(
        signal.species?.genus ?? bioSymbol(signal.id),
      );
      if (signal.symbol == null && !matched) missing++;
    }
    // Only signals without a known genus can use the remaining candidates.
    final unassigned = bio - genuses.length - genera.length;
    return missing + (unassigned > 0 ? unassigned : 0);
  }

  BodyInterest? get _worldType {
    final type = subType?.toLowerCase() ?? '';
    if (type.contains('earth-like') || type.contains('earthlike')) {
      return BodyInterest.earthLike;
    }
    if (type.contains('water world')) return BodyInterest.water;
    if (type.contains('ammonia world')) return BodyInterest.ammonia;
    return null;
  }

  bool get valuableClass => _worldType != null;

  /// A single match is enough. An unknown mapping history never qualifies
  /// a body for a first map, even if the player hasn't mapped it locally.
  bool interesting(
    SurveyOptions options, {
    SystemBody? source,
    Iterable<int> bioSignalValues = const [],
  }) {
    if (curiosities.any((f) => options.curiosities.includes(f.kind))) {
      return true;
    }
    if (star) {
      final type = StarInterest.fromSubType(subType);
      return options.includes(BodyInterest.stars) &&
          type != null &&
          options.includesStar(type);
    }
    final type = _worldType;
    return (type != null && options.includes(type)) ||
        (terraformable && options.includes(BodyInterest.terraformable)) ||
        (bio > 0 &&
            options.includes(BodyInterest.biological) &&
            (options.acceptsBioValues(bioSignalValues) ||
                unpredictedBioSignals > 0)) ||
        _matchesGeology(options, source) ||
        (wasMapped == false && options.includes(BodyInterest.firstToMap)) ||
        (surfaceSignals.isNotEmpty &&
            options.includes(BodyInterest.surfaceSignals));
  }

  /// Count each signal once, even if it still needs both scans.
  int get bioRemaining =>
      (bio > genuses.length ? bio : genuses.length) -
      genuses.where((g) => g.done && g.codexScanned).length;

  bool get bioDone => bio > 0 && bioRemaining == 0;

  int get analysed => genuses.where((final g) => g.done).length;

  int get codexScanned => genuses.where((final g) => g.codexScanned).length;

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
    final bool? mappingEfficient,
    final int? bio,
    final int? geo,
    final Map<String, String>? geologicalFeatures,
    final List<SurveySurfaceSignal>? surfaceSignals,
    final List<SurveyCuriosity>? curiosities,
    final List<SurveyGenus>? genuses,
    final bool? generaKnown,
    final List<String>? predictedSpecies,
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
    mappingEfficient: mappingEfficient ?? this.mappingEfficient,
    bio: bio ?? this.bio,
    geo: geo ?? this.geo,
    geologicalFeatures: geologicalFeatures ?? this.geologicalFeatures,
    surfaceSignals: surfaceSignals ?? this.surfaceSignals,
    curiosities: curiosities ?? this.curiosities,
    genuses: genuses ?? this.genuses,
    generaKnown: generaKnown ?? this.generaKnown,
    predictedSpecies: predictedSpecies ?? this.predictedSpecies,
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
    'mappingEfficient': ?mappingEfficient,
    if (bio > 0) 'bio': bio,
    if (geo > 0) 'geo': geo,
    if (geologicalFeatures.isNotEmpty) 'geologicalFeatures': geologicalFeatures,
    if (surfaceSignals.isNotEmpty)
      'surfaceSignals': [for (final signal in surfaceSignals) signal.toJson()],
    if (genuses.isNotEmpty) 'genuses': [for (final g in genuses) g.toJson()],
    if (generaKnown) 'generaKnown': true,
    if (predictedSpecies.isNotEmpty) 'predictedSpecies': predictedSpecies,
  };

  static SurveyBody? tryFromJson(final Object? j) {
    if (j is! Map || j['id'] is! int || j['name'] is! String) return null;
    int? i(final String k) => (j[k] as num?)?.toInt();
    final genuses = j['genuses'];
    final predicted = j['predictedSpecies'];
    final geologicalFeatures = j['geologicalFeatures'];
    final surfaceSignals = j['surfaceSignals'];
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
      mappingEfficient: j['mappingEfficient'] as bool?,
      bio: i('bio') ?? 0,
      geo: i('geo') ?? 0,
      geologicalFeatures: {
        if (geologicalFeatures is Map)
          for (final entry in geologicalFeatures.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
      },
      surfaceSignals: [
        if (surfaceSignals is List)
          for (final signal in surfaceSignals)
            ?SurveySurfaceSignal.tryFromJson(signal),
      ],
      genuses: [
        if (genuses is List)
          for (final g in genuses) ?SurveyGenus.tryFromJson(g),
      ],
      generaKnown: j['generaKnown'] == true,
      predictedSpecies: [
        if (predicted is List)
          for (final name in predicted)
            if (name is String) name,
      ],
    );
  }
}

/// Whether the journal has revealed this body by a scan or surface mapping.
bool hasBodyScan(final SystemBody body, final SurveyBody? survey) =>
    body.scannedByPlayer || survey?.scanned == true || survey?.mapped == true;

/// The survey of the system the player is in.
class SystemSurvey {
  const SystemSurvey({
    this.system,
    this.address,
    this.honked = false,
    this.bodyCount,
    this.nonBodyCount,
    this.signalsFound = 0,
    this.allFound = false,
    this.lastSurfaceBodyId,
    this.lastMappedBodyId,
    this.bodies = const [],
    this.systemSignals = const [],
  });

  final String? system;
  final int? address;

  /// Whether the discovery scanner was fired here (`FSSDiscoveryScan`).
  final bool honked;

  /// Stars and planets of the system, known after the honk.
  final int? bodyCount;

  /// Additional signals reported by the honk, including belt clusters.
  final int? nonBodyCount;

  /// Identified clusters and non-expiring signal sources, independent of FSS
  /// body completion and the subset shown as noteworthy destinations.
  final int signalsFound;

  /// Complete according to the honk or `FSSAllBodiesFound`.
  final bool allFound;

  /// Last body mapped with the DSS or sampled on this visit. A database
  /// refresh can add discoveries, but cannot move the player's focus.
  final int? lastSurfaceBodyId;

  /// Route origin after a completed DSS map on this visit. Biological
  /// samples, signal reports and restored progress do not move it.
  final int? lastMappedBodyId;

  /// In the order they were found.
  final List<SurveyBody> bodies;

  /// The noteworthy destinations and signals reported for the whole system.
  final List<SurveySystemSignal> systemSignals;

  bool get isEmpty => system == null;

  /// Whether this survey and [map] describe the same system.
  bool matchesMap(final SystemMap map) =>
      system == map.name &&
      (address == null || map.address == null || address == map.address);

  /// Combine astronomical findings and EDSM previews with local progress.
  /// A body can already have signals before Scan.
  SystemSurvey withMapTargets(
    SystemMap map, {
    SurveyOptions options = const SurveyOptions(),
  }) {
    if (!matchesMap(map)) return this;
    final findings = <SystemBody, List<SurveyCuriosity>>{};
    for (final f in surveyCuriosities(map, options: options.curiosities)) {
      (findings[f.body] ??= []).add(f);
      // Both participants are interesting for encounters. A ring gap or
      // a spectacular view of a giant applies only to the observing moon.
      if (f.other case final other? when f.isEncounter) {
        (findings[other] ??= []).add(
          SurveyCuriosity(f.kind, other, other: f.body, value: f.value),
        );
      }
    }
    final targets = {for (final b in bodies) b.id: b};
    final byName = {for (final b in bodies) b.name: b};
    for (final (index, source) in map.bodies.indexed) {
      if (!source.countsForDiscovery) continue;
      final local = targets[source.id] ?? byName[source.name];
      final sights = findings[source];
      if (sights == null &&
          source.kind == BodyKind.planet &&
          (!source.knownToEdsm || local?.scanned == true)) {
        continue;
      }
      // Old EDSM entries can lack a BodyID. Use a view-only key outside
      // the journal ID range until the body can be matched by name.
      final body =
          local ?? SurveyBody(id: source.id ?? -1 - index, name: source.name);
      final preview = body.copyWith(
        name: body.scanned ? body.name : source.name,
        star: source.kind == BodyKind.star,
        subType: body.subType ?? source.subType,
        terraformable: body.terraformable || source.isTerraformable,
        landable: body.landable ?? source.landable,
        distanceLs: body.distanceLs ?? source.distanceLs,
        scanned: body.scanned || source.scannedByPlayer,
        wasMapped: body.wasMapped ?? source.wasMapped,
        curiosities: sights,
      );
      // The habitat predictions and the separate biology panel need the
      // planet's data even when biology is not a mapping criterion.
      if (preview.bio == 0 && !preview.interesting(options, source: source)) {
        continue;
      }
      targets[body.id] = preview.copyWith(
        scanValue:
            body.scanValue ??
            estimateScanValue(
              source,
              firstDiscovered: source.wasDiscovered == false,
            ),
        mapValue:
            body.mapValue ??
            estimateMappingValue(
              source,
              efficient: body.mappingEfficient ?? true,
              firstMapped: preview.wasMapped == false,
            ),
        predictedSpecies: body.bio > 0 && !preview.scanned
            ? predictBioSpecies(source)
            : null,
      );
    }
    return SystemSurvey(
      system: system,
      address: address,
      honked: honked,
      bodyCount: bodyCount,
      nonBodyCount: nonBodyCount,
      signalsFound: signalsFound,
      allFound: allFound,
      lastSurfaceBodyId: lastSurfaceBodyId,
      lastMappedBodyId: lastMappedBodyId,
      bodies: targets.values.toList(),
      systemSignals: systemSignals,
    );
  }

  /// Stars and planets scanned.
  int get scanned => bodies.where((final b) => b.scanned).length;

  bool get fssDone => allFound || (bodyCount != null && scanned >= bodyCount!);

  /// Only surface mapping targets count towards the remaining DSS work.
  List<SurveyBody> get mapTargets =>
      interestingBodies(const SurveyOptions()).where((b) => !b.star).toList();

  List<SurveyBody> interestingBodies(
    SurveyOptions options, {
    SystemBody? Function(SurveyBody body)? sourceFor,
    Iterable<int>? Function(int bodyId)? bioSignalValues,
  }) => _orderedTargets(
    bodies.where(
      (b) => b.interesting(
        options,
        source: sourceFor?.call(b),
        bioSignalValues: bioSignalValues?.call(b.id) ?? const [],
      ),
    ),
    (b) => b.targetDone,
    byValue: options.sort == SurveySort.value,
  );

  List<SurveyBody> get bioTargets =>
      _orderedTargets(bodies.where((b) => b.bio > 0), (b) => b.bioDone);

  /// Name order also breaks value ties and orders the completed group.
  List<SurveyBody> _orderedTargets(
    Iterable<SurveyBody> targets,
    bool Function(SurveyBody) done, {
    bool byValue = false,
  }) => targets.toList()
    ..sort((a, b) {
      final aDone = done(a);
      if (aDone != done(b)) return aDone ? 1 : -1;
      if (!aDone && byValue) {
        final value = (b.targetValue ?? -1).compareTo(a.targetValue ?? -1);
        if (value != 0) return value;
      }
      return BodyTree.compareNames(shortBodyName(a), shortBodyName(b));
    });

  /// The body name without the system prefix, e.g. `Sol 3 a` becomes `3 a`.
  String shortBodyName(SurveyBody body) {
    final prefix = system;
    if (body.star && body.name == prefix) return tr('Arrival star');
    if (prefix != null && body.name.startsWith('$prefix ')) {
      return body.name.substring(prefix.length + 1);
    }
    return body.name;
  }

  SurveyStep get step => stepWithDiscovery(fssDone: fssDone);

  /// The next step, using the discovery state from the available journal data.
  SurveyStep stepWithDiscovery({
    required final bool fssDone,
    List<SurveyBody>? targets,
  }) {
    if (!honked && !fssDone) return SurveyStep.honk;
    if (!fssDone) return SurveyStep.fss;
    if ((targets ?? mapTargets).any((b) => !b.star && !b.mapped)) {
      return SurveyStep.map;
    }
    if (bodies.any((b) => b.bio > 0 && !b.bioDone)) return SurveyStep.bio;
    return SurveyStep.done;
  }

  Map<String, Object?> toJson() => {
    'system': ?system,
    'address': ?address,
    if (honked) 'honked': true,
    'bodyCount': ?bodyCount,
    'nonBodyCount': ?nonBodyCount,
    if (signalsFound > 0) 'signalsFound': signalsFound,
    if (allFound) 'allFound': true,
    'lastSurfaceBodyId': ?lastSurfaceBodyId,
    'lastMappedBodyId': ?lastMappedBodyId,
    'bodies': [for (final b in bodies) b.toJson()],
    if (systemSignals.isNotEmpty)
      'systemSignals': [for (final signal in systemSignals) signal.toJson()],
  };

  static SystemSurvey tryFromJson(final Object? j) {
    if (j is! Map) return const SystemSurvey();
    final bodies = j['bodies'];
    final signals = j['systemSignals'];
    return SystemSurvey(
      system: j['system'] is String ? j['system'] as String : null,
      address: (j['address'] as num?)?.toInt(),
      honked: j['honked'] == true,
      bodyCount: (j['bodyCount'] as num?)?.toInt(),
      nonBodyCount: (j['nonBodyCount'] as num?)?.toInt(),
      signalsFound: (j['signalsFound'] as num?)?.toInt() ?? 0,
      allFound: j['allFound'] == true,
      lastSurfaceBodyId: (j['lastSurfaceBodyId'] as num?)?.toInt(),
      lastMappedBodyId: (j['lastMappedBodyId'] as num?)?.toInt(),
      bodies: [
        if (bodies is List)
          for (final b in bodies) ?SurveyBody.tryFromJson(b),
      ],
      systemSignals: [
        if (signals is List)
          for (final signal in signals) ?SurveySystemSignal.tryFromJson(signal),
      ],
    );
  }
}

/// Folds the exploration events of the system the player is in into a
/// [SystemSurvey]: `FSDJump`, `CarrierJump` and `Location` start a new one for
/// another system; `FSSDiscoveryScan` (the honk), `Scan`, `FSSAllBodiesFound`,
/// `FSSBodySignals`, `FSSSignalDiscovered`, `SAAScanComplete`,
/// `SAASignalsFound`, `CodexEntry` and `ScanOrganic` fill it.
class SurveyTracker {
  SurveyTracker({this.predictSpecies = true});

  /// Only Explore needs the habitat estimates. Other systems opened from
  /// the Galaxy Map need the journal's confirmed observations.
  final bool predictSpecies;

  SystemSurvey _survey = const SystemSurvey();
  SystemSurvey get survey => _survey;

  /// The bodies by id, in the order they were found.
  final Map<int, SurveyBody> _bodies = {};
  final _scans = <int, SystemBody>{};
  // Only live observations can supersede an incoming database snapshot.
  final _liveScans = <int, SystemBody>{};
  final _clusters = <int>{};
  var _systemSignals = SurveySignalTracker();
  final _pendingSignals = <int, SurveySignalTracker>{};

  /// The events which made up the survey, and the signals of systems the
  /// player has not arrived in, for [toJson]: they say more than the survey,
  /// e.g. which scans came from this session.
  final _visit = <Map<String, dynamic>>[];
  final _ahead = <Map<String, dynamic>>[];

  Future<bool> resolveCarrierNames(
    Future<Map<String, String>> Function(List<String>) lookup,
  ) async {
    final visit = _systemSignals;
    if (!await visit.resolveCarrierNames(lookup) || visit != _systemSignals) {
      return false;
    }
    _publish();
    return true;
  }

  void clear() {
    _survey = const SystemSurvey();
    _bodies.clear();
    _scans.clear();
    _liveScans.clear();
    _clusters.clear();
    _systemSignals = SurveySignalTracker();
    _pendingSignals.clear();
    _visit.clear();
    _ahead.clear();
  }

  List<Object?> toJson() => [..._visit, ..._ahead];

  void resume(final Object? json) {
    clear();
    (json! as List).cast<Map<String, dynamic>>().forEach(apply);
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
    bool resetSignals = false,
    final bool? allFound,
    final int? lastSurfaceBodyId,
    final int? lastMappedBodyId,
  }) {
    final s = _survey;
    final total = resetSignals ? null : nonBodyCount ?? s.nonBodyCount;
    final found = _clusters.length + _systemSignals.count;
    _survey = SystemSurvey(
      system: s.system,
      address: s.address,
      honked: honked ?? s.honked,
      bodyCount: bodyCount ?? s.bodyCount,
      nonBodyCount: total,
      // The honk is a snapshot. Later arrivals cannot raise its denominator.
      signalsFound: total != null && total < found ? total : found,
      allFound: allFound ?? s.allFound,
      lastSurfaceBodyId: lastSurfaceBodyId ?? s.lastSurfaceBodyId,
      lastMappedBodyId: lastMappedBodyId ?? s.lastMappedBodyId,
      bodies: List.unmodifiable(_bodies.values),
      systemSignals: List.unmodifiable(_systemSignals.destinations),
    );
  }

  SurveyBody _body(final int id, final String? name) =>
      _bodies[id] ?? SurveyBody(id: id, name: name ?? '#$id');

  static (int? bio, int? geo, List<SurveySurfaceSignal>) _signals(
    final Object? list,
  ) {
    int? bio, geo;
    final surface = <SurveySurfaceSignal>[];
    if (list is List) {
      for (final s in list) {
        if (s is! Map) continue;
        final rawType = _s(s['Type']);
        final count = _i(s['Count']);
        if (rawType == null || count == null || count < 0) continue;
        final type = rawType
            .toLowerCase()
            .replaceFirst(r'$saa_signaltype_', '')
            .replaceFirst(RegExp(r';$'), '');
        switch (type) {
          case 'biological':
            bio = (bio ?? 0) + count;
          case 'geological':
            geo = (geo ?? 0) + count;
          case r'$planetarymininglocation_name' || 'planetary mining location':
            break;
          default:
            if (count > 0) {
              surface.add(
                SurveySurfaceSignal(
                  type: type,
                  count: count,
                  name: _s(s['Type_Localised']) ?? rawType,
                ),
              );
            }
        }
      }
    }
    return (bio, geo, surface);
  }

  void _recordOrganism(
    final int bodyId,
    final String genus, {
    final String? genusName,
    final String? symbol,
    final String? name,
    final int samples = 0,
    final bool codexScanned = false,
  }) {
    final body = _body(bodyId, null);
    final signals = [...body.genuses];
    final species = bioSpecies(symbol);
    final key = species?.genus ?? bioSymbol(genus);
    final matches = [
      for (final (i, signal) in signals.indexed)
        if ((signal.species?.genus ?? bioSymbol(signal.id)) == key ||
            bioSymbol(signal.id) == bioSymbol(genus))
          i,
    ];
    int match(final bool Function(SurveyGenus) test) =>
        matches.firstWhere((final i) => test(signals[i]), orElse: () => -1);
    var at = match(
      (final g) => g.symbol?.toLowerCase() == symbol?.toLowerCase(),
    );
    if (at < 0 && symbol != null) {
      // Join events that name the same organism at different detail levels.
      at = match(
        (final g) =>
            species != null &&
            g.species == species &&
            (bioSymbol(g.symbol!) == bioSymbol(symbol) ||
                bioCodexEntry(g.symbol!) == null ||
                bioCodexEntry(symbol) == null),
      );
    }
    if (at < 0) at = match((final g) => g.symbol == null);
    if (at < 0 && symbol == null && matches.length == 1) at = matches.single;
    final previous = at < 0 ? null : signals[at];
    final usePreviousVariant =
        previous?.symbol != null &&
        bioCodexEntry(previous!.symbol!) != null &&
        (symbol == null || bioCodexEntry(symbol) == null);
    final next = SurveyGenus(
      id: previous?.id ?? genus,
      name: genusName ?? previous?.name ?? name ?? genus,
      symbol: usePreviousVariant ? previous.symbol : symbol ?? previous?.symbol,
      identifiedName: usePreviousVariant
          ? previous.identifiedName ?? name
          : name ?? previous?.identifiedName,
      samples: previous == null || samples > previous.samples
          ? samples
          : previous.samples,
      codexScanned: codexScanned || previous?.codexScanned == true,
    );
    if (at < 0) {
      signals.add(next);
    } else {
      signals[at] = next;
    }
    _bodies[bodyId] = body.copyWith(
      genuses: signals,
      bio: body.bio < signals.length ? signals.length : null,
    );
  }

  /// Incorporate a committed snapshot without losing scans received while
  /// reading it. Physical observations are shared, credit belongs to one FID.
  /// This deliberately bypasses the sale ledger and transient system signals.
  SystemMap restore(String name, int address, SystemScanRows rows) {
    if (_survey.address != address || _survey.system != name) {
      clear();
      _survey = SystemSurvey(system: name, address: address);
    }
    final flags = <int, Map<String, dynamic>>{};
    final rings = <String, List<BodyRing>>{};
    for (final row in rows.progress) {
      if (row['event'] != 'BodyProgress') {
        _apply(row, restoring: true);
        continue;
      }
      final id = row['BodyID'] as int;
      final bodyName = _s(row['BodyName']);
      if (isBeltCluster(bodyName)) {
        if (row['Scanned'] == true) _clusters.add(id);
        continue;
      }
      final owner = ringOwnerName(bodyName);
      final mapped = row['Mapped'] == true;
      if (owner != null) {
        rings
            .putIfAbsent(owner.toLowerCase(), () => [])
            .add(
              BodyRing(
                name: bodyName!,
                mapped: mapped ? true : row['WasMapped'] as bool?,
              ),
            );
        continue;
      }
      flags[id] = row;
      if (mapped) {
        final body = _body(id, bodyName);
        _bodies[id] = body.copyWith(
          mapped: true,
          mappingEfficient: body.mappingEfficient ?? mappingEfficiency(row),
          wasMapped: row['WasMapped'] as bool?,
        );
      }
    }
    final bodies = <SystemBody>[];
    for (final body in rows.bodies) {
      final progress = flags[body.id];
      final observed = rings[body.name.toLowerCase()];
      final local = progress == null && observed == null
          ? body
          : body.merge(
              SystemBody(
                id: body.id,
                name: body.name,
                kind: body.kind,
                rings: observed ?? const [],
                scannedByPlayer: progress?['Scanned'] == true,
                wasDiscovered: progress?['WasDiscovered'] as bool?,
                wasMapped: progress?['WasMapped'] as bool?,
                wasFootfalled: progress?['WasFootfalled'] as bool?,
              ),
            );
      bodies.add(local);
      if (local.countsForDiscovery && local.id != null) {
        _recordBody(local, restoring: true);
      }
    }
    _publish();
    return SystemMap(
      name: name,
      address: address,
      bodyCount: _survey.bodyCount,
      allBodiesFound: _survey.allFound,
      reserveLevel: rows.reserveLevel,
      stations: rows.stations,
      bodies: bodies,
    );
  }

  /// Use the same calculations for database rows and journal events. The
  /// more recent live measurements take precedence over a delayed read.
  void _recordBody(SystemBody scan, {required bool restoring}) {
    final id = scan.id!;
    if (!restoring) {
      _liveScans[id] = _liveScans[id]?.merge(scan) ?? scan;
    }
    final live = _liveScans[id];
    final details = _scans[id] = restoring
        ? (live == null ? scan : scan.merge(live))
        : _scans[id]?.merge(scan) ?? scan;
    final body = _body(id, details.name);
    final wasMapped = details.wasMapped ?? body.wasMapped;
    _bodies[id] = body.copyWith(
      name: details.name,
      star: details.kind == BodyKind.star,
      subType: details.subType,
      terraformable: details.isTerraformable,
      landable: details.landable,
      distanceLs: details.distanceLs,
      scanned: details.scannedByPlayer,
      wasMapped: wasMapped,
      scanValue: estimateScanValue(
        details,
        firstDiscovered: details.wasDiscovered == false,
      ),
      mapValue: estimateMappingValue(
        details,
        efficient: body.mappingEfficient ?? true,
        firstMapped: wasMapped == false,
      ),
      predictedSpecies: !predictSpecies || details.atmosphere == null
          ? null
          : predictBioSpecies(details),
    );
  }

  /// Takes the journal event [j] into account; returns whether the survey
  /// changed.
  bool apply(final Map<String, dynamic> j) {
    final changed = _apply(j, restoring: false);
    switch (j['event']) {
      case 'Location' || 'FSDJump' || 'CarrierJump':
        if (!changed) break;
        final address = _i(j['SystemAddress']);
        _visit
          ..clear()
          ..addAll(_ahead.where((s) => _i(s['SystemAddress']) == address))
          ..add(j);
        _ahead.clear();
      case 'LoadGame':
        _ahead.clear();
        _visit.add(j);
      case 'FSSSignalDiscovered' when !changed:
        final address = _i(j['SystemAddress']);
        if (address != null && address != _survey.address) _ahead.add(j);
      // A scan can add a detail which the survey does not show yet.
      case 'Scan' when _here(j):
        _visit.add(j);
      case _ when changed:
        _visit.add(j);
    }
    return changed;
  }

  bool _apply(final Map<String, dynamic> j, {required bool restoring}) {
    final before = _survey;
    switch (j['event']) {
      case 'LoadGame':
        // The game can resend the entire arrival batch on login, even when
        // Location stays the same. Scanned clusters belong to the commander.
        _pendingSignals.clear();
        if (_systemSignals.count == 0 && _survey.nonBodyCount == null) {
          return false;
        }
        _systemSignals = SurveySignalTracker();
        _publish(resetSignals: true);
      case 'Location' || 'FSDJump' || 'CarrierJump':
        final name = _s(j['StarSystem']);
        final address = _i(j['SystemAddress']);
        if (name == null) return false;
        if (address != null &&
            address == _survey.address &&
            name == _survey.system) {
          return false;
        }
        if (address == null && name == _survey.system) return false;
        _bodies.clear();
        _scans.clear();
        _liveScans.clear();
        _clusters.clear();
        _systemSignals = _pendingSignals[address] ?? SurveySignalTracker();
        _pendingSignals.clear();
        _survey = SystemSurvey(
          system: name,
          address: address,
          signalsFound: _systemSignals.count,
          systemSignals: List.unmodifiable(_systemSignals.destinations),
        );
        return true;
      case 'FSSSignalDiscovered':
        final address = _i(j['SystemAddress']);
        if (address == null) return false;
        // Arrival signals can be written just before Location or FSDJump.
        if (address != _survey.address) {
          _pendingSignals
              .putIfAbsent(address, SurveySignalTracker.new)
              .discover(j);
          return false;
        }
        if (!_systemSignals.discover(j)) return false;
        _publish();
      case 'FSSDiscoveryScan':
        if (!_here(j)) return false;
        _publish(
          honked: true,
          bodyCount: restoring && _survey.bodyCount != null
              ? null
              : _i(j['BodyCount']),
          nonBodyCount: restoring ? null : _i(j['NonBodyCount']),
          allFound: j['Progress'] == 1 ? true : null,
        );
      case 'FSSAllBodiesFound':
        if (!_here(j)) return false;
        _publish(
          allFound: true,
          bodyCount: _survey.bodyCount ?? _i(j['Count']),
        );
      case 'Scan':
        if (!_here(j) || isBeaconScan(j)) return false;
        if (isBeltCluster(_s(j['BodyName']))) {
          final id = _i(j['BodyID']);
          if (id == null || id < 0 || !_clusters.add(id)) return false;
          _publish();
          break;
        }
        final scan = SystemBody.fromScan(j);
        if (scan == null || scan.id == null) return false;
        _recordBody(scan, restoring: false);
        _publish();
      case 'FSSBodySignals' || 'SAASignalsFound':
        final id = _i(j['BodyID']);
        final name = _s(j['BodyName']);
        if (!_here(j) || id == null || ringOwnerName(name) != null) {
          return false;
        }
        final (bio, geo, surface) = _signals(j['Signals']);
        final body = _body(id, name);
        final genuses = j['Genuses'];
        final reported = [
          if (genuses is List)
            for (final g in genuses)
              if (g is Map)
                if (_s(g['Genus']) case final id?)
                  SurveyGenus(id: id, name: _s(g['Genus_Localised']) ?? id),
        ];
        if (bio == null && geo == null && surface.isEmpty && reported.isEmpty) {
          return false;
        }
        final known = {
          for (final g in body.genuses) ...[bioSymbol(g.id), ?g.species?.genus],
        };
        final signals = [
          ...body.genuses,
          for (final g in reported)
            if (known.add(bioSymbol(g.id))) g,
        ];
        // The FSS and DSS can report different subsets of the same signals.
        final mergedSurface = {
          for (final signal in body.surfaceSignals) signal.type: signal,
          for (final signal in surface) signal.type: signal,
        };
        final bioCount = bio ?? body.bio;
        _bodies[id] = body.copyWith(
          name: name,
          bio: bioCount < signals.length ? signals.length : bioCount,
          geo: geo,
          surfaceSignals: List.unmodifiable(mergedSurface.values),
          genuses: signals,
          generaKnown: reported.isNotEmpty ? true : null,
        );
        _publish(
          lastSurfaceBodyId: !restoring && j['event'] == 'SAASignalsFound'
              ? id
              : null,
        );
      case 'SAAScanComplete':
        final id = _i(j['BodyID']);
        final name = _s(j['BodyName']);
        if (!_here(j) || id == null || ringOwnerName(name) != null) {
          return false;
        }
        final body = _body(id, name);
        if (body.star || isBeltCluster(name)) return false;
        final efficient = mappingEfficiency(j) ?? body.mappingEfficient;
        final scan = _scans[id];
        _bodies[id] = body.copyWith(
          mapped: true,
          mappingEfficient: efficient,
          mapValue: scan == null
              ? null
              : estimateMappingValue(
                  scan,
                  efficient: efficient ?? true,
                  firstMapped: body.wasMapped == false,
                ),
        );
        _publish(
          lastSurfaceBodyId: restoring ? null : id,
          lastMappedBodyId: restoring ? null : id,
        );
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
        if (samples == 0 && !(restoring && j['ScanType'] == 'Identified')) {
          return false;
        }
        _recordOrganism(
          id,
          genus,
          genusName: _s(j['Genus_Localised']),
          symbol: _s(j['Variant']) ?? _s(j['Species']),
          name: _s(j['Variant_Localised']) ?? _s(j['Species_Localised']),
          samples: samples,
          codexScanned: j['WasLogged'] == true,
        );
        _publish(lastSurfaceBodyId: restoring ? null : id);
      case 'CodexEntry':
        final id = _i(j['BodyID']);
        if (!_here(j) || id == null) return false;
        final symbol = _s(j['Name']);
        final entry =
            canonnCodex[_i(j['EntryID'])] ??
            (symbol == null ? null : bioCodexEntry(symbol));
        if (entry == null) {
          // A variant newer than the catalogue can still match a sampled one.
          final known = _bodies[id]?.genuses
              .where(
                (final g) =>
                    symbol != null &&
                    g.symbol?.toLowerCase() == symbol.toLowerCase(),
              )
              .firstOrNull;
          if (known == null) return false;
          _recordOrganism(
            id,
            known.id,
            symbol: symbol,
            name: _s(j['Name_Localised']),
            codexScanned: true,
          );
          _publish();
          break;
        }
        if (entry.category == 'Geology') {
          final body = _body(id, null);
          _bodies[id] = body.copyWith(
            geologicalFeatures: Map.unmodifiable({
              ...body.geologicalFeatures,
              entry.symbol: _s(j['Name_Localised']) ?? entry.name,
            }),
          );
          _publish();
          break;
        }
        if (!isSurfaceLife(entry)) return false;
        _recordOrganism(
          id,
          bioGenusOf(entry),
          symbol: symbol ?? entry.symbol,
          name: _s(j['Name_Localised']) ?? entry.name,
          codexScanned: true,
        );
        _publish();
      default:
        return false;
    }
    return restoring ||
        before.toJson().toString() != _survey.toJson().toString();
  }
}
