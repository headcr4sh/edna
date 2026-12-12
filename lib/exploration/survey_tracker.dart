import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/exploration/bio_prediction.dart';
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

  /// Whether this mapping met the probe target, if reported by the journal.
  final bool? mappingEfficient;

  /// Biological and geological signals (`FSSBodySignals`, `SAASignalsFound`).
  final int bio;
  final int geo;

  /// Geological features logged for this body, by Codex symbol.
  final Map<String, String> geologicalFeatures;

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

  String get _class => (subType ?? '').toLowerCase();

  /// The classes which are worth mapping for their own sake.
  bool get valuableClass =>
      _class.contains('earth-like') ||
      _class.contains('earthlike') ||
      _class.contains('water world') ||
      _class.contains('ammonia world');

  /// Whether mapping it pays, or is needed to find its organisms.
  bool get worthMapping => !star && (valuableClass || terraformable || bio > 0);

  /// Every biological signal has its Codex scan and its analysis.
  bool get bioDone =>
      bio > 0 &&
      genuses.length >= bio &&
      genuses.every((final g) => g.done && g.codexScanned);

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

  /// Whether this survey and [map] describe the same system.
  bool matchesMap(final SystemMap map) =>
      system == map.name &&
      (address == null || map.address == null || address == map.address);

  /// Stars and planets scanned.
  int get scanned => bodies.where((final b) => b.scanned).length;

  bool get fssDone => allFound || (bodyCount != null && scanned >= bodyCount!);

  /// Bodies worth mapping, with open targets and larger payouts first.
  List<SurveyBody> get mapTargets =>
      bodies.where((final b) => b.worthMapping).toList()..sort((a, b) {
        if (a.mapped != b.mapped) return a.mapped ? 1 : -1;
        final value = (b.valueWhenMapped ?? -1).compareTo(
          a.valueWhenMapped ?? -1,
        );
        return value != 0 ? value : a.id.compareTo(b.id);
      });

  /// The bodies with organisms, in the order they were found.
  List<SurveyBody> get bioTargets =>
      bodies.where((final b) => b.bio > 0).toList();

  SurveyStep get step => stepWithDiscovery(fssDone: fssDone);

  /// The next step, using the discovery state from the available journal data.
  SurveyStep stepWithDiscovery({required final bool fssDone}) {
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
/// `FSSBodySignals`, `SAAScanComplete`, `SAASignalsFound`, `CodexEntry` and `ScanOrganic`
/// fill it. Events of other systems (by `SystemAddress`) are left out.
class SurveyTracker {
  SystemSurvey _survey = const SystemSurvey();
  SystemSurvey get survey => _survey;

  /// The bodies by id, in the order they were found.
  final Map<int, SurveyBody> _bodies = {};
  final _scans = <int, SystemBody>{};

  void clear() {
    _survey = const SystemSurvey();
    _bodies.clear();
    _scans.clear();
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
        if ((signal.species?.genus ?? bioSymbol(signal.id)) == key) i,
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
    _publish();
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
        _scans.clear();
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
        _publish(
          allFound: true,
          bodyCount: _survey.bodyCount ?? _i(j['Count']),
        );
      case 'Scan':
        if (!_here(j) || j['ScanType'] == 'NavBeaconDetail') return false;
        final id = _i(j['BodyID']);
        final scan = SystemBody.fromScan(j);
        if (id == null || scan == null) return false;
        final details = _scans[id] = _scans[id]?.merge(scan) ?? scan;
        final firstDiscovered = j['WasDiscovered'] == false;
        final body = _body(id, scan.name);
        final wasMapped = body.mapped
            ? body.wasMapped ?? scan.wasMapped
            : scan.wasMapped ?? body.wasMapped;
        _bodies[id] = body.copyWith(
          name: scan.name,
          star: scan.kind == BodyKind.star,
          subType: scan.subType,
          terraformable: scan.isTerraformable,
          landable: scan.landable,
          distanceLs: scan.distanceLs,
          scanned: true,
          wasMapped: wasMapped,
          scanValue: estimateScanValue(scan, firstDiscovered: firstDiscovered),
          mapValue: estimateMappingValue(
            details,
            efficient: body.mappingEfficient ?? true,
            firstMapped: wasMapped == false,
          ),
          predictedSpecies: scan.atmosphere == null
              ? null
              : predictBioSpecies(scan),
        );
        _publish();
      case 'FSSBodySignals' || 'SAASignalsFound':
        final id = _i(j['BodyID']);
        final name = _s(j['BodyName']);
        if (!_here(j) || id == null || ringOwnerName(name) != null) {
          return false;
        }
        final (bio, geo) = _signals(j['Signals']);
        final body = _body(id, name);
        final genuses = j['Genuses'];
        final reported = [
          if (genuses is List)
            for (final g in genuses)
              if (g is Map)
                if (_s(g['Genus']) case final id?)
                  SurveyGenus(id: id, name: _s(g['Genus_Localised']) ?? id),
        ];
        final known = {
          for (final g in body.genuses) g.species?.genus ?? bioSymbol(g.id),
        };
        final signals = [
          ...body.genuses,
          for (final g in reported)
            if (known.add(bioSymbol(g.id))) g,
        ];
        _bodies[id] = body.copyWith(
          name: name,
          bio: bio < signals.length ? signals.length : bio,
          geo: geo,
          genuses: signals,
          generaKnown: reported.isNotEmpty ? true : null,
        );
        _publish();
      case 'SAAScanComplete':
        final id = _i(j['BodyID']);
        final name = _s(j['BodyName']);
        if (!_here(j) || id == null || ringOwnerName(name) != null) {
          return false;
        }
        final body = _body(id, name);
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
        _recordOrganism(
          id,
          genus,
          genusName: _s(j['Genus_Localised']),
          symbol: _s(j['Variant']) ?? _s(j['Species']),
          name: _s(j['Variant_Localised']) ?? _s(j['Species_Localised']),
          samples: samples,
          codexScanned: j['WasLogged'] == true,
        );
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
      default:
        return false;
    }
    return before.toJson().toString() != _survey.toJson().toString();
  }
}
