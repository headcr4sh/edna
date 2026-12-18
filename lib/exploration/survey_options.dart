import 'package:edna/exploration/geo_prediction.dart';
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/galaxy_map/spansh_star_class.dart';
import 'package:edna/system_map/system_body.dart' show starClassName;

enum SurveySort { name, route, value }

/// Independent reasons to include a body in Interesting bodies.
enum BodyInterest {
  earthLike,
  water,
  ammonia,
  terraformable,
  biological,
  geological,
  firstToMap,
  surfaceSignals,
  stars;

  bool get initiallyEnabled => this != firstToMap && this != geological;
}

/// Group spectral variants that share a display type in the journal.
enum StarInterest {
  neutron(['N'], 'Neutron star', true),
  blackHole(['H'], 'Black hole', true),
  supermassive(['SupermassiveBlackHole'], 'Supermassive black hole', true),
  whiteDwarf(
    [
      'D',
      'DA',
      'DAB',
      'DAO',
      'DAZ',
      'DAV',
      'DB',
      'DBZ',
      'DBV',
      'DO',
      'DOV',
      'DQ',
      'DC',
      'DCV',
      'DX',
    ],
    'White dwarf',
    true,
  ),
  wolfRayet(['W', 'WN', 'WNC', 'WC', 'WO'], 'Wolf-Rayet star', true),
  carbon(['C', 'CN', 'CJ', 'CHd'], 'Carbon star', true),
  s(['S'], 'S-type star', true),
  ms(['MS'], 'MS-type star', true),
  supergiant(
    [
      'B_BlueWhiteSuperGiant',
      'A_BlueWhiteSuperGiant',
      'F_WhiteSuperGiant',
      'G_WhiteSuperGiant',
      'M_RedSuperGiant',
    ],
    'Supergiant',
    true,
  ),
  giant(['K_OrangeGiant', 'M_RedGiant'], 'Giant star'),
  herbig(['AeBe'], 'Herbig Ae/Be star', true),
  tTauri(['TTS'], 'T Tauri star'),
  classO(['O'], null, true),
  classB(['B']),
  classA(['A']),
  classF(['F']),
  classG(['G']),
  classK(['K']),
  classM(['M']),
  classL(['L']),
  classT(['T']),
  classY(['Y']);

  const StarInterest(this.codes, [this.label, this.initiallyEnabled = false]);

  final List<String> codes;
  final String? label;
  final bool initiallyEnabled;

  static final _byCode = {
    for (final type in values)
      for (final code in type.codes) code: type,
  };
  static final _byName = {
    for (final entry in _byCode.entries) starClassName(entry.key): entry.value,
  };

  /// Accept journal codes, display names and catalogue aliases such as CN Star.
  static StarInterest? fromSubType(String? name) =>
      _byName[name] ?? _byCode[spanshStarClass(name) ?? name];
}

/// The panel and the settings reader accept the same physical ranges.
extension CuriosityThreshold on CuriosityKind {
  bool accepts(double value) {
    if (defaultThreshold == null || !value.isFinite || value < 0) return false;
    return switch (this) {
      CuriosityKind.sideways => value <= 90,
      CuriosityKind.giantSky => value <= 180,
      CuriosityKind.eccentric || CuriosityKind.eccentricLandable => value < 1,
      CuriosityKind.nestedMoon =>
        value >= 1 && value == value.truncateToDouble(),
      _ => true,
    };
  }
}

/// Local display preferences. Only deviations from the defaults are saved.
final class SurveyOptions {
  const SurveyOptions({
    this.sort = SurveySort.name,
    this.interests = const {},
    this.starTypes = const {},
    this.disabledGeo = const {},
    this.minimumBioSignalValue = 0,
    this.minimumBioValue = 0,
    this.curiosities = const CuriosityOptions(),
  });

  final SurveySort sort;
  final Map<BodyInterest, bool> interests;
  final Map<StarInterest, bool> starTypes;
  final Set<GeoFeature> disabledGeo;
  final int minimumBioSignalValue;
  final int minimumBioValue;
  final CuriosityOptions curiosities;

  bool includes(BodyInterest reason) =>
      interests[reason] ?? reason.initiallyEnabled;

  bool includesStar(StarInterest type) =>
      starTypes[type] ?? type.initiallyEnabled;

  bool includesGeo(GeoFeature feature) => !disabledGeo.contains(feature);

  /// Only qualifying signals contribute to the body's minimum. Even with
  /// a zero body minimum, at least one signal must pass the signal filter.
  bool acceptsBioValues(Iterable<int> signalMaxima) {
    if (minimumBioSignalValue == 0 && minimumBioValue == 0) return true;
    var total = 0;
    for (final value in signalMaxima) {
      if (value < minimumBioSignalValue) continue;
      total += value;
      if (total >= minimumBioValue) return true;
    }
    return false;
  }

  SurveyOptions _copyWith({
    SurveySort? sort,
    Map<BodyInterest, bool>? interests,
    Map<StarInterest, bool>? starTypes,
    Set<GeoFeature>? disabledGeo,
    int? minimumBioSignalValue,
    int? minimumBioValue,
    CuriosityOptions? curiosities,
  }) => SurveyOptions(
    sort: sort ?? this.sort,
    interests: interests ?? this.interests,
    starTypes: starTypes ?? this.starTypes,
    disabledGeo: disabledGeo ?? this.disabledGeo,
    minimumBioSignalValue: minimumBioSignalValue ?? this.minimumBioSignalValue,
    minimumBioValue: minimumBioValue ?? this.minimumBioValue,
    curiosities: curiosities ?? this.curiosities,
  );

  SurveyOptions withSort(SurveySort value) => _copyWith(sort: value);

  SurveyOptions withInterest(BodyInterest reason, bool enabled) =>
      _copyWith(interests: {...interests, reason: enabled});

  SurveyOptions withStar(StarInterest type, bool enabled) =>
      _copyWith(starTypes: {...starTypes, type: enabled});

  SurveyOptions withGeo(GeoFeature feature, bool enabled) {
    final disabled = {...disabledGeo};
    enabled ? disabled.remove(feature) : disabled.add(feature);
    return _copyWith(disabledGeo: disabled);
  }

  SurveyOptions withMinimumBioSignalValue(int value) =>
      _copyWith(minimumBioSignalValue: value);

  SurveyOptions withMinimumBioValue(int value) =>
      _copyWith(minimumBioValue: value);

  SurveyOptions withCuriosities({
    bool? enabled,
    Set<CuriosityKind>? disabled,
    Map<CuriosityKind, double>? thresholds,
  }) => _copyWith(
    curiosities: CuriosityOptions(
      enabled: enabled ?? curiosities.enabled,
      disabled: disabled ?? curiosities.disabled,
      thresholds: thresholds ?? curiosities.thresholds,
    ),
  );

  bool get isDefault => toJson().isEmpty;

  Map<String, Object> toJson() {
    final stars = {
      for (final entry in starTypes.entries)
        if (entry.value != entry.key.initiallyEnabled)
          entry.key.name: entry.value,
    };
    final limits = {
      for (final entry in curiosities.thresholds.entries)
        if (entry.value != entry.key.defaultThreshold)
          entry.key.name: entry.value,
    };
    return {
      if (sort != SurveySort.name) 'sort': sort.name,
      for (final entry in interests.entries)
        if (entry.value != entry.key.initiallyEnabled)
          entry.key.name: entry.value,
      if (stars.isNotEmpty) 'starTypes': stars,
      if (disabledGeo.isNotEmpty)
        'disabledGeo': [for (final feature in disabledGeo) feature.id],
      if (minimumBioSignalValue > 0)
        'minimumBioSignalValue': minimumBioSignalValue,
      if (minimumBioValue > 0) 'minimumBioValue': minimumBioValue,
      if (!curiosities.enabled) 'curiosities': false,
      if (curiosities.disabled.isNotEmpty)
        'disabled': [for (final kind in curiosities.disabled) kind.name],
      if (limits.isNotEmpty) 'thresholds': limits,
    };
  }

  factory SurveyOptions.fromJson(Object? source) {
    if (source is! Map) return const SurveyOptions();
    int minimum(Object? value) => value is int && value > 0 ? value : 0;
    final disabled = source['disabled'];
    final limits = source['thresholds'];
    final stars = source['starTypes'];
    final disabledGeo = source['disabledGeo'];
    return SurveyOptions(
      sort: SurveySort.values.asNameMap()[source['sort']] ?? SurveySort.name,
      interests: {
        for (final reason in BodyInterest.values)
          if (source[reason.name] case final bool enabled) reason: enabled,
      },
      starTypes: {
        if (stars is Map)
          for (final type in StarInterest.values)
            if (stars[type.name] case final bool enabled) type: enabled,
      },
      disabledGeo: {
        if (disabledGeo is List)
          for (final feature in GeoFeature.values)
            if (disabledGeo.contains(feature.id)) feature,
      },
      minimumBioSignalValue: minimum(source['minimumBioSignalValue']),
      minimumBioValue: minimum(source['minimumBioValue']),
      curiosities: CuriosityOptions(
        enabled: source['curiosities'] != false,
        disabled: {
          if (disabled is List)
            for (final kind in CuriosityKind.values)
              if (disabled.contains(kind.name)) kind,
        },
        thresholds: {
          if (limits is Map)
            for (final kind in CuriosityKind.values)
              if (limits[kind.name] case final num value
                  when kind.accepts(value.toDouble()))
                kind: value.toDouble(),
        },
      ),
    );
  }
}
