import 'dart:math' as math;

import 'package:edna/system_map/system_body.dart';

/// What the cartographics sell for, estimated with the formulae the community
/// reverse engineered ("Exploration value formulae", MattG, Frontier forums,
/// https://forums.frontier.co.uk/threads/exploration-value-formulae.232000/):
///
/// * stars: `k + m k / 66.25`, with the mass `m` in solar masses;
/// * planets: `k + k q m^0.2`, with the mass `m` in earth masses, and at
///   least 500 credits.
///
/// `k` is a base value per class. These are estimates: the game's own numbers
/// differ by patches and by the commander's bonuses.
double? _baseValue(final SystemBody b) {
  final t = (b.subType ?? '').toLowerCase();
  if (b.kind == BodyKind.star) {
    if (t.startsWith('neutron') || t.contains('black hole')) return 22628;
    if (t.startsWith('white dwarf') || RegExp(r'^d[a-z]*\b').hasMatch(t)) {
      return 14057;
    }
    return 1200;
  }
  if (b.kind != BodyKind.planet) return null;
  final terra = b.isTerraformable;
  // The journal says `Earthlike body`, EDSM `Earth-like world`.
  if (t.contains('earth-like') || t.contains('earthlike')) {
    return 64831 + 116295;
  }
  if (t.contains('water world')) return 64831 + (terra ? 116295 : 0);
  if (t.contains('ammonia world')) return 96932;
  if (t.contains('metal-rich') || t.contains('metal rich')) return 21790;
  if (t.contains('high metal content')) return 9654 + (terra ? 100677 : 0);
  if (t.contains('class ii gas giant')) return 9654;
  if (t.contains('gas giant')) return 1656;
  // Icy, rocky, rocky ice and everything else.
  return 300 + (terra ? 93328 : 0);
}

double? _mass(final SystemBody b) =>
    b.kind == BodyKind.star ? b.solarMasses : b.earthMasses;

/// `q` of the planet formula.
const _q = 0.56591828;

/// The value of [b] before bonuses, `null` if it cannot be estimated.
double? _base(final SystemBody b) {
  final k = _baseValue(b);
  final m = _mass(b);
  if (k == null || m == null || m <= 0) return null;
  if (b.kind == BodyKind.star) return k + m * k / 66.25;
  return k + k * _q * math.pow(m, 0.2);
}

/// The credits the scan of [b] (the discovery and detailed scan) is worth,
/// `null` for bodies which are not worth anything or not known well enough.
/// [firstDiscovered] if the commander is the first to scan it.
int? estimateScanValue(
  final SystemBody b, {
  final bool firstDiscovered = false,
}) {
  final base = _base(b);
  if (base == null) return null;
  final value = base * (firstDiscovered ? 2.6 : 1);
  return (b.kind == BodyKind.planet ? math.max(500.0, value) : value).round();
}

/// What mapping is worth more if the target number of probes was kept.
const double efficientMapping = 1.25;

/// The credits mapping [b] adds on top of the scan. [efficient] if the target
/// number of probes was kept, [firstMapped] if nobody mapped the body before.
/// Only planets can be mapped.
int? estimateMappingValue(
  final SystemBody b, {
  final bool efficient = true,
  final bool firstMapped = false,
}) {
  if (b.kind != BodyKind.planet) return null;
  final base = _base(b);
  if (base == null) return null;
  var mapped = base * (firstMapped ? 3.699622554 : 3.3333333333);
  if (efficient) mapped *= efficientMapping;
  return mapped.round();
}

/// Whether a completed surface scan met the probe target, if logged.
bool? mappingEfficiency(final Map<String, dynamic> event) {
  final target = event['EfficiencyTarget'];
  final used = event['ProbesUsed'];
  return target is num && used is num ? used <= target : null;
}
