import 'package:edna/codex/canonn_catalogue.dart';

/// Geological features supported by the prediction rules and Explore filter.
/// The catalogue ID identifies a feature across game and UI languages.
enum GeoFeature {
  ammoniaIceFumarole(1400160),
  ammoniaIceGeyser(1400260),
  carbonDioxideVent(1400409),
  carbonDioxideIceFumarole(1400159),
  carbonDioxideIceGeyser(1400259),
  ironSpout(1400307),
  methaneIceFumarole(1400161),
  methaneIceGeyser(1400261),
  nitrogenIceFumarole(1400162),
  nitrogenIceGeyser(1400262),
  silicateSpout(1400306),
  silicateFumarole(1400114),
  silicateVent(1400414),
  silicateIceFumarole(1400164),
  sulphurFumarole(1400102),
  sulphurVent(1400402),
  sulphurIceFumarole(1400152),
  waterFumarole(1400108),
  waterVent(1400408),
  waterGeyser(1400208),
  waterIceFumarole(1400158),
  waterIceGeyser(1400258);

  const GeoFeature(this.id);

  final int id;

  CanonnEntry get entry => canonnCodex[id]!;

  /// GeoPredictor (mcmuttons), https://github.com/mcmuttons/GeoPredictor.
  /// The journal calls iron magma "metallic" and silicate magma "rocky".
  static List<GeoFeature> predict(String type, String activity) {
    final planet = type
        .toLowerCase()
        .replaceAll('-', ' ')
        .replaceFirst(' world', ' body');
    final volcanism = activity.toLowerCase();
    final minor = volcanism.startsWith('minor ');
    final major = volcanism.startsWith('major ');
    final kind = volcanism
        .replaceFirst(RegExp(r'^(major|minor) '), '')
        .replaceFirst(' volcanism', '')
        .replaceFirst('metallic', 'iron')
        .replaceFirst('rocky', 'silicate');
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
        waterGeyser,
        waterFumarole,
        waterVent,
      ],
      ('rocky ice body', 'iron magma') when !major => [
        sulphurIceFumarole,
        if (minor) sulphurFumarole,
        sulphurVent,
        ironSpout,
      ],
      ('rocky ice body', 'silicate magma') => [
        silicateIceFumarole,
        sulphurVent,
        if (!minor) silicateSpout,
      ],
      ('rocky ice body', 'silicate vapour geysers') when minor || major =>
        const [silicateIceFumarole, silicateVent, silicateSpout],
      ('rocky ice body', 'water magma') when !major => const [waterIceFumarole],
      ('rocky ice body', 'water geysers' || 'water magma') => const [
        waterIceGeyser,
        waterIceFumarole,
        waterVent,
      ],
      ('rocky ice body', 'carbon dioxide geysers') when minor => const [
        carbonDioxideIceGeyser,
        carbonDioxideIceFumarole,
        carbonDioxideVent,
      ],
      ('icy body', 'water geysers' || 'water magma') => const [
        waterIceGeyser,
        waterIceFumarole,
      ],
      ('icy body', 'carbon dioxide geysers') => const [
        carbonDioxideIceGeyser,
        carbonDioxideIceFumarole,
      ],
      ('icy body', 'ammonia magma') when minor => const [
        ammoniaIceGeyser,
        ammoniaIceFumarole,
      ],
      ('icy body', 'methane magma') when minor => const [
        methaneIceGeyser,
        methaneIceFumarole,
      ],
      ('icy body', 'nitrogen magma') when minor => const [
        nitrogenIceGeyser,
        nitrogenIceFumarole,
      ],
      _ => const [],
    };
  }
}
