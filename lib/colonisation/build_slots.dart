import 'package:edna/system_map/system_body.dart';

/// Total building sites, including those already occupied.
typedef BuildSlots = ({int orbit, int surface});

/// Initial estimates from Sai-Hakuto's Dangerously Offline measurements.
/// https://github.com/Sai-Hakuto/Dangerously-Offline-v2-Server/blob/main/Local/DangerouslyOffline.Core/NativeOffline/NativeColonisationSecondary.cs#L64-L103
///
/// The survey found no reliable orbital rule across 586 bodies. The median
/// count for each kind minimises absolute error when the architect corrects
/// the counts. Stars had a median of two, planets and moons one each.
BuildSlots predictBuildSlots(SystemBody body) {
  if (!body.countsForDiscovery) return (orbit: 0, surface: 0);
  if (body.kind == BodyKind.star) return (orbit: 2, surface: 0);

  final radius = body.radiusKm;
  if (body.landable != true ||
      radius == null ||
      !radius.isFinite ||
      radius <= 0 ||
      (body.temperatureK ?? 0) > 700) {
    return (orbit: 1, surface: 0);
  }

  // The fitted radius thresholds are in kilometres.
  var surface = switch (radius) {
    < 1500 => 1,
    < 3600 => 2,
    < 5900 => 3,
    _ => 4,
  };
  if (body.hasSurfaceAtmosphere) surface += 2;
  final volcanism = body.volcanism?.trim().toLowerCase();
  if (!const {
    null,
    '',
    'none',
    'no volcanism',
    'unknown',
  }.contains(volcanism)) {
    surface++;
  }
  return (orbit: 1, surface: surface);
}
