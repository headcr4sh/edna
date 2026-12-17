import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/system_map/system_body.dart';

/// Geological candidates from GeoPredictor's field observations, using the
/// body's class and the type and intensity of its volcanism. The DSS count
/// can be lower than the number of features found. Remove confirmed features
/// individually rather than truncating the list to that count.
List<String> predictGeoFeatures(SurveyBody body, SystemBody? source) {
  final volcanism = source?.volcanism;
  final type = body.subType ?? source?.subType;
  if (body.geo <= 0 ||
      volcanism == null ||
      type == null ||
      source?.landable == false) {
    return const [];
  }
  final planet = type
      .toLowerCase()
      .replaceAll('-', ' ')
      .replaceFirst(' world', ' body');
  return [
    for (final id in _geology(planet, volcanism.toLowerCase()))
      if (canonnCodex[id] case final feature?)
        if (!body.geologicalFeatures.containsKey(feature.symbol)) feature.name,
  ];
}

// GeoPredictor (mcmuttons), https://github.com/mcmuttons/GeoPredictor.
// The journal calls iron magma "metallic" and silicate magma "rocky".
List<int> _geology(String planet, String volcanism) {
  final minor = volcanism.startsWith('minor ');
  final major = volcanism.startsWith('major ');
  final kind = volcanism
      .replaceFirst(RegExp(r'^(major|minor) '), '')
      .replaceFirst(' volcanism', '')
      .replaceFirst('metallic', 'iron')
      .replaceFirst('rocky', 'silicate');
  const sulphurFumarole = 1400102, sulphurVent = 1400402;
  const silicateFumarole = 1400114, silicateVent = 1400414;
  const silicateSpout = 1400306, ironSpout = 1400307;
  const waterVent = 1400408,
      waterIceGeyser = 1400258,
      waterIceFumarole = 1400158;
  const iceSilicate = 1400164;
  final metalRich = planet == 'metal rich body';
  return switch ((planet, kind)) {
    (
      'metal rich body' || 'high metal content body' || 'rocky body',
      'iron magma',
    ) =>
      [sulphurFumarole, sulphurVent, if (!metalRich) ironSpout],
    (
      'metal rich body' || 'high metal content body' || 'rocky body',
      'silicate magma',
    )
        when planet != 'rocky body' || minor =>
      [
        sulphurFumarole,
        sulphurVent,
        silicateVent,
        if (!metalRich) silicateSpout,
      ],
    (
      'metal rich body' || 'high metal content body' || 'rocky body',
      'silicate vapour geysers',
    ) =>
      [silicateFumarole, silicateVent, if (!metalRich) silicateSpout],
    ('rocky body', 'water magma') when minor => const [
      1400208,
      1400108,
      waterVent,
    ],
    ('rocky ice body', 'iron magma') when !major => [
      1400152,
      if (minor) sulphurFumarole,
      sulphurVent,
      ironSpout,
    ],
    ('rocky ice body', 'silicate magma') => [
      iceSilicate,
      sulphurVent,
      if (!minor) silicateSpout,
    ],
    ('rocky ice body', 'silicate vapour geysers') when minor || major => const [
      iceSilicate,
      silicateVent,
      silicateSpout,
    ],
    ('rocky ice body', 'water magma') when !major => const [waterIceFumarole],
    ('rocky ice body', 'water geysers' || 'water magma') => const [
      waterIceGeyser,
      waterIceFumarole,
      waterVent,
    ],
    ('rocky ice body', 'carbon dioxide geysers') when minor => const [
      1400259,
      1400159,
      1400409,
    ],
    ('icy body', 'water geysers' || 'water magma') => const [
      waterIceGeyser,
      waterIceFumarole,
    ],
    ('icy body', 'carbon dioxide geysers') => const [1400259, 1400159],
    ('icy body', 'ammonia magma') when minor => const [1400260, 1400160],
    ('icy body', 'methane magma') when minor => const [1400261, 1400161],
    ('icy body', 'nitrogen magma') when minor => const [1400262, 1400162],
    _ => const [],
  };
}
