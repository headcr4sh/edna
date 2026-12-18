import 'dart:math' as math;

import 'package:edna/exploration/orbit_paths.dart';
import 'package:edna/system_map/system_body.dart';

/// In display order, with possible contact ahead of other sights.
enum CuriosityKind {
  contact,
  crossing,
  extremeSpin(1),
  closeApproach(1000),
  giantSky(60),
  ringGap,
  // EDAstro's 1,000 smallest ring gaps, 2026-12-16.
  ringEdge(88.7),
  fastOrbitAndRotation(4),
  fastOrbit(4),
  // Longest period in EDAstro's 10,000 fastest rotations, 2026-12-15.
  fastRotation(9525.326288 / 3600),
  eccentric(0.999),
  eccentricLandable(0.9),
  sideways(0.5),
  nestedMoon(3),
  ringedMoon,
  ringedEarth,
  ringedWater,
  ringedAmmonia,
  vastRings(1000000),
  highGravity(3),
  hotSurface(1500),
  tiny(190);

  const CuriosityKind([this.defaultThreshold]);

  /// Periods in hours, angles in degrees, distances in km, gravity in g and
  /// temperature in kelvin. A null threshold means a yes/no criterion.
  final double? defaultThreshold;
}

/// The player's selection and overrides for the thresholds above.
final class CuriosityOptions {
  const CuriosityOptions({
    this.enabled = true,
    this.disabled = const <CuriosityKind>{},
    this.thresholds = const <CuriosityKind, double>{},
  });

  final bool enabled;
  final Set<CuriosityKind> disabled;
  final Map<CuriosityKind, double> thresholds;

  bool includes(CuriosityKind kind) => enabled && !disabled.contains(kind);

  /// The configured limit for a kind with a numerical threshold.
  double limit(CuriosityKind kind) =>
      thresholds[kind] ?? kind.defaultThreshold!;

  bool _sameFilters(CuriosityOptions other) =>
      disabled.length == other.disabled.length &&
      disabled.containsAll(other.disabled) &&
      thresholds.length == other.thresholds.length &&
      thresholds.entries.every((e) => other.thresholds[e.key] == e.value);
}

/// One finding from actual body data. Distances are in km, periods in
/// seconds, angles in degrees, gravity in g and temperatures in kelvin.
final class SurveyCuriosity {
  const SurveyCuriosity(this.kind, this.body, {this.other, this.value});

  final CuriosityKind kind;
  final SystemBody body;
  final SystemBody? other;
  final double? value;

  bool get isEncounter =>
      kind == CuriosityKind.contact ||
      kind == CuriosityKind.closeApproach ||
      kind == CuriosityKind.crossing;
}

// A scan replaces the map. Keep just the latest selection per map so
// unrelated cockpit updates need not repeat the orbital calculations.
final _cache =
    Expando<({CuriosityOptions options, List<SurveyCuriosity> results})>();

List<SurveyCuriosity> surveyCuriosities(
  final SystemMap map, {
  CuriosityOptions options = const CuriosityOptions(),
}) {
  if (!options.enabled) return const [];
  final cached = _cache[map];
  if (cached != null && cached.options._sameFilters(options)) {
    return cached.results;
  }
  final results = _analyse(map.bodies, options);
  _cache[map] = (
    options: CuriosityOptions(
      disabled: Set.unmodifiable(options.disabled),
      thresholds: Map.unmodifiable(options.thresholds),
    ),
    results: results,
  );
  return results;
}

List<SurveyCuriosity> _analyse(
  final List<SystemBody> bodies,
  CuriosityOptions options,
) {
  final results = <SurveyCuriosity>[];
  final real = bodies.where((b) => b.countsForDiscovery);
  final byId = {
    for (final b in bodies)
      if (b.id != null &&
          (b.kind == BodyKind.barycentre || b.countsForDiscovery))
        (b.kind, b.id!): b,
  };
  final siblings = <(BodyKind, int), List<SystemBody>>{};
  for (final body in real) {
    if (body.kind == BodyKind.planet) _planet(body, results, options);
    final parent = body.parents.firstOrNull;
    final kind = parent?.kind;
    if (parent == null || kind == null) continue;
    final key = (kind, parent.id);
    final host = byId[key];
    if (host == body) continue;
    if (host != null) _satellite(body, host, byId, results, options);
    // At a barycentre a period is essential to distinguish the binary
    // components from independently orbiting planets.
    if (kind == BodyKind.barycentre &&
        _seconds(body.orbitalPeriodDays) == null) {
      continue;
    }
    // A moon can be scanned before its planet. Group by the *immediate*
    // parent, including its type, even if it is still missing.
    final previous = siblings.putIfAbsent(key, () => []);
    for (final other in previous) {
      if (_samePeriod(body, other)) {
        if (kind == BodyKind.barycentre) _binary(other, body, results, options);
      } else if (body.kind == BodyKind.planet &&
          other.kind == BodyKind.planet &&
          options.includes(CuriosityKind.crossing) &&
          possibleOrbitContact(other, body)) {
        results.add(
          SurveyCuriosity(CuriosityKind.crossing, other, other: body),
        );
      }
    }
    previous.add(body);
  }
  results.removeWhere((finding) => !options.includes(finding.kind));
  results.sort((a, b) {
    final order = a.kind.index.compareTo(b.kind.index);
    return order != 0 ? order : (a.body.id ?? 0).compareTo(b.body.id ?? 0);
  });
  return results;
}

double? _seconds(final double? days) =>
    days != null && days.isFinite && days != 0 ? days.abs() * 86400 : null;

void _planet(
  final SystemBody b,
  final List<SurveyCuriosity> results,
  CuriosityOptions options,
) {
  void add(CuriosityKind kind, [double? value]) =>
      results.add(SurveyCuriosity(kind, b, value: value));

  void atLeast(CuriosityKind kind, double? value) {
    if (value != null &&
        value.isFinite &&
        value > 0 &&
        value >= options.limit(kind)) {
      add(kind, value);
    }
  }

  final orbit = _seconds(b.orbitalPeriodDays);
  final spin = _seconds(b.rotationPeriodDays);
  if (orbit != null && spin != null && (spin - orbit).abs() < 1) {
    const kind = CuriosityKind.fastOrbitAndRotation;
    if (math.max(orbit, spin) <= options.limit(kind) * 3600) add(kind, orbit);
  } else {
    if (orbit != null &&
        orbit <= options.limit(CuriosityKind.fastOrbit) * 3600) {
      add(CuriosityKind.fastOrbit, orbit);
    }
    if (spin != null &&
        spin <= options.limit(CuriosityKind.fastRotation) * 3600) {
      add(CuriosityKind.fastRotation, spin);
    }
  }

  final radius = b.radiusKm;
  if (radius != null && radius.isFinite && radius > 0) {
    if (radius < options.limit(CuriosityKind.tiny)) {
      add(CuriosityKind.tiny, radius);
    }
    final gravity = b.surfaceGravity;
    if (spin != null && gravity != null && gravity.isFinite && gravity > 0) {
      // Equatorial centrifugal acceleration divided by surface gravity.
      final ratio =
          4 * math.pi * math.pi * radius * 1000 / (spin * spin * gravity);
      atLeast(CuriosityKind.extremeSpin, ratio);
    }
  }
  if (b.eccentricity case final e? when e >= 0 && e < 1) {
    // A landable world can appear on both EDAstro lists. Show one tag.
    if (options.includes(CuriosityKind.eccentric) &&
        e >= options.limit(CuriosityKind.eccentric)) {
      add(CuriosityKind.eccentric, e);
    } else if (b.landable == true &&
        e >= options.limit(CuriosityKind.eccentricLandable)) {
      add(CuriosityKind.eccentricLandable, e);
    }
  }
  if (b.axialTilt case final tilt?
      when (tilt.abs() - 90).abs() <= options.limit(CuriosityKind.sideways)) {
    add(CuriosityKind.sideways, tilt);
  }
  if (b.landable == true) {
    atLeast(CuriosityKind.highGravity, b.gravityG);
    atLeast(CuriosityKind.hotSurface, b.temperatureK);
  }

  final depth = b.parents.where((p) => p.kind == BodyKind.planet).length;
  atLeast(CuriosityKind.nestedMoon, depth.toDouble());
  final rings = b.rings.where((r) => !r.isBelt);
  if (rings.isEmpty) return;
  final ringed = switch (b.subType?.toLowerCase()) {
    'earthlike body' || 'earth-like world' => CuriosityKind.ringedEarth,
    'water world' => CuriosityKind.ringedWater,
    'ammonia world' => CuriosityKind.ringedAmmonia,
    _ => null,
  };
  if (ringed != null) add(ringed);
  if (depth > 0) add(CuriosityKind.ringedMoon);
  final outer = rings.fold(0.0, (double max, ring) {
    final edge = ring.outerRadiusKm;
    return edge != null && edge.isFinite && edge > max ? edge : max;
  });
  atLeast(CuriosityKind.vastRings, outer);
}

bool _samePeriod(final SystemBody a, final SystemBody b) {
  final left = _seconds(a.orbitalPeriodDays);
  final right = _seconds(b.orbitalPeriodDays);
  return left != null &&
      right != null &&
      (left - right).abs() <= 0.0001 * math.min(left, right);
}

({double axis, double e})? _ellipse(SystemBody body) {
  final axis = body.semiMajorAxisKm;
  final e = body.eccentricity;
  if (axis == null || !axis.isFinite || axis <= 0) return null;
  if (e == null || !e.isFinite || e < 0 || e >= 1) return null;
  return (axis: axis, e: e);
}

/// A shared barycentre can also have circumbinary planets. Only the two
/// components have matching periods and eccentricities and opposite apsides.
void _binary(
  SystemBody a,
  SystemBody b,
  List<SurveyCuriosity> results,
  CuriosityOptions options,
) {
  final left = _ellipse(a);
  final right = _ellipse(b);
  if (left == null || right == null || (left.e - right.e).abs() > 0.0001) {
    return;
  }
  final w = a.argumentOfPeriapsis;
  final w2 = b.argumentOfPeriapsis;
  if (left.e > 0 &&
      w != null &&
      w2 != null &&
      ((w - w2) % 360 - 180).abs() > 0.1) {
    return;
  }
  final inclination = a.orbitalInclination;
  final inclination2 = b.orbitalInclination;
  if (inclination != null &&
      inclination2 != null &&
      (inclination - inclination2).abs() > 0.1) {
    return;
  }
  // Each semi-major axis is measured from the common centre of mass.
  final closest = (left.axis + right.axis) * (1 - (left.e + right.e) / 2);
  // Use the landable component with the larger view of its companion.
  if (b.landable == true &&
      (a.landable != true ||
          (b.physicalRadiusKm ?? 0) < (a.physicalRadiusKm ?? 0))) {
    _approach(b, a, closest, results, options);
  } else {
    _approach(a, b, closest, results, options);
  }
}

void _satellite(
  SystemBody body,
  SystemBody host,
  Map<(BodyKind, int), SystemBody> byId,
  List<SurveyCuriosity> results,
  CuriosityOptions options,
) {
  final local = _ellipse(body);
  if (local == null) return;
  if (host.kind != BodyKind.barycentre) {
    _approach(body, host, local.axis * (1 - local.e), results, options);
  }
  final radius = body.radiusKm;
  if (radius == null || !radius.isFinite || radius <= 0) return;

  // ScanBaryCentre supplies the orbit, but the moon's Scan supplies the
  // parent chain. Allow for the largest offset at each intermediate orbit.
  var orbit = local;
  var extent = radius;
  for (var i = 1; host.kind == BodyKind.barycentre; i++) {
    if (i >= body.parents.length) return;
    final parent = body.parents[i];
    final next = byId[(parent.kind, parent.id)];
    final parentOrbit = _ellipse(host);
    if (next == null || next == body || parentOrbit == null) return;
    extent += orbit.axis * (1 + orbit.e);
    orbit = parentOrbit;
    host = next;
  }
  if (host.kind != BodyKind.planet || host.rings.isEmpty) return;

  // Require clearance over the entire radial sweep, including the moon
  // itself. A radial overlap alone says nothing about crossing the ring plane.
  final inner = orbit.axis * (1 - orbit.e) - extent;
  final outer = orbit.axis * (1 + orbit.e) + extent;
  var inside = double.infinity;
  var outside = double.infinity;
  for (final ring in host.rings) {
    if (ring.isBelt) continue;
    final low = ring.innerRadiusKm;
    final high = ring.outerRadiusKm;
    if (low == null || high == null || low <= 0 || high <= low) return;
    if (high <= inner) {
      inside = math.min(inside, inner - high);
    } else if (low >= outer) {
      outside = math.min(outside, low - outer);
    } else {
      return;
    }
  }
  final clearance = math.min(inside, outside);
  if (!clearance.isFinite) return;
  final inGap = inside.isFinite && outside.isFinite;
  if (inGap || clearance <= options.limit(CuriosityKind.ringEdge)) {
    results.add(
      SurveyCuriosity(
        inGap ? CuriosityKind.ringGap : CuriosityKind.ringEdge,
        body,
        other: host,
        value: clearance,
      ),
    );
  }
}

void _approach(
  SystemBody a,
  SystemBody b,
  double nearest,
  List<SurveyCuriosity> results,
  CuriosityOptions options,
) {
  final r = a.physicalRadiusKm;
  final other = b.physicalRadiusKm;
  if (r == null ||
      other == null ||
      !r.isFinite ||
      !other.isFinite ||
      r <= 0 ||
      other <= 0 ||
      !nearest.isFinite ||
      nearest <= 0) {
    return;
  }
  final gap = nearest - (r + other);
  if (gap <= 0 || gap <= options.limit(CuriosityKind.closeApproach)) {
    results.add(
      SurveyCuriosity(
        gap <= 0 ? CuriosityKind.contact : CuriosityKind.closeApproach,
        a,
        other: b,
        value: gap.abs(),
      ),
    );
  }
  if (gap <= 0 || a.landable != true) return;
  // Maximum angular diameter for an observer on the facing surface.
  final angle = 360 / math.pi * math.asin(other / (nearest - r));
  if (angle >= options.limit(CuriosityKind.giantSky)) {
    results.add(
      SurveyCuriosity(CuriosityKind.giantSky, a, other: b, value: angle),
    );
  }
}
