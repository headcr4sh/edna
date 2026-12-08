import 'dart:math' as math;

import 'package:edna/system_map/system_body.dart';

/// What the cartographics sell for, estimated with the formula the community
/// reverse engineered: `k + 3 k m^0.199977 / 5.3`, with the mass `m` of the
/// body (solar masses for stars, earth masses for planets) and a base value
/// `k` per class.
///
/// These are estimates. The base values are from the community tables as
/// remembered, not checked against the game; the game's own numbers differ by
/// patches and by the commander's bonuses.
double? _baseValue(final SystemBody b) {
  final t = (b.subType ?? '').toLowerCase();
  if (b.kind == BodyKind.star) {
    if (t.startsWith('neutron') || t.contains('black hole')) return 54309;
    if (t.startsWith('white dwarf') || RegExp(r'^d[a-z]*\b').hasMatch(t)) {
      return 33737;
    }
    return 2880;
  }
  if (b.kind != BodyKind.planet) return null;
  final terra = b.isTerraformable;
  // The journal says `Earthlike body`, EDSM `Earth-like world`.
  if (t.contains('earth-like') || t.contains('earthlike')) {
    return 64831 + 116295;
  }
  if (t.contains('water world')) return 64831 + (terra ? 116295 : 0);
  if (t.contains('ammonia')) return 96932;
  if (t.contains('metal-rich') || t.contains('metal rich')) return 21790;
  if (t.contains('high metal content')) return 9654 + (terra ? 100677 : 0);
  if (t.contains('class ii gas giant')) return 9654;
  if (t.contains('gas giant')) return 1656;
  // Icy, rocky, rocky ice and everything else.
  return 300 + (terra ? 93328 : 0);
}

double? _mass(final SystemBody b) =>
    b.kind == BodyKind.star ? b.solarMasses : b.earthMasses;

/// The credits the scan of [b] (the discovery and detailed scan) is worth,
/// `null` for bodies which are not worth anything or not known well enough.
/// [firstDiscovered] if the commander is the first to scan it.
int? estimateScanValue(
  final SystemBody b, {
  final bool firstDiscovered = false,
}) {
  final k = _baseValue(b);
  final m = _mass(b);
  if (k == null || m == null || m <= 0) return null;
  final base = k + 3 * k * math.pow(m, 0.199977) / 5.3;
  return (base * (firstDiscovered ? 2.6 : 1)).round();
}

/// The credits mapping [b] adds on top of the scan. [efficient] if the target
/// number of probes was kept, [firstMapped] if nobody mapped the body before.
/// Only planets can be mapped.
int? estimateMappingValue(
  final SystemBody b, {
  final bool efficient = true,
  final bool firstMapped = false,
}) {
  if (b.kind != BodyKind.planet) return null;
  final k = _baseValue(b);
  final m = _mass(b);
  if (k == null || m == null || m <= 0) return null;
  final base = k + 3 * k * math.pow(m, 0.199977) / 5.3;
  var mapped = base * (firstMapped ? 3.699622554 : 3.3333333333);
  if (efficient) mapped *= 1.25;
  return mapped.round();
}
