import 'dart:math' as math;

import 'package:edna/exploration/orbit_paths.dart';
import 'package:edna/system_map/system_body.dart';

/// In display order, with possible contact ahead of other sights.
enum CuriosityKind {
  contact,
  crossing,
  extremeSpin,
  closeApproach,
  giantSky,
  ringGap,
  ringEdge,
  fastOrbitAndRotation,
  fastOrbit,
  fastRotation,
  eccentric,
  sideways,
  nestedMoon,
  ringedMoon,
  ringedEarth,
  ringedWater,
  ringedAmmonia,
  vastRings,
  highGravity,
  hotSurface,
  tiny,
}

/// One finding from actual body data. Distances are in km, periods in
/// seconds, angles in degrees, gravity in g and temperatures in kelvin.
final class SurveyCuriosity {
  const SurveyCuriosity(this.kind, this.body, {this.other, this.value});

  final CuriosityKind kind;
  final SystemBody body;
  final SystemBody? other;
  final double? value;
}

// A new scan replaces the system map. Unrelated cockpit updates should not
// repeat the orbital calculations or keep previously visited systems alive.
final _cache = Expando<List<SurveyCuriosity>>();

List<SurveyCuriosity> surveyCuriosities(final SystemMap map) =>
    _cache[map] ??= _analyse(map.bodies);

List<SurveyCuriosity> _analyse(final List<SystemBody> bodies) {
  final results = <SurveyCuriosity>[];
  final real = bodies.where((b) => b.countsForDiscovery);
  final byId = {
    for (final b in real)
      if (b.id != null) (b.kind, b.id!): b,
  };
  final siblings = <(BodyKind, int), List<SystemBody>>{};
  for (final body in real) {
    if (body.kind == BodyKind.planet) _planet(body, results);
    final parent = body.parents.firstOrNull;
    final kind = parent?.kind;
    if (parent == null || kind == null) continue;
    final key = (kind, parent.id);
    final host = byId[key];
    if (host == body) continue;
    if (host != null) _satellite(body, host, results);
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
        if (kind == BodyKind.barycentre) _binary(other, body, results);
      } else if (body.kind == BodyKind.planet &&
          other.kind == BodyKind.planet &&
          possibleOrbitContact(other, body)) {
        results.add(
          SurveyCuriosity(CuriosityKind.crossing, other, other: body),
        );
      }
    }
    previous.add(body);
  }
  results.sort((a, b) {
    final order = a.kind.index.compareTo(b.kind.index);
    return order != 0 ? order : (a.body.id ?? 0).compareTo(b.body.id ?? 0);
  });
  return results;
}

double? _seconds(final double? days) =>
    days != null && days.isFinite && days != 0 ? days.abs() * 86400 : null;

void _planet(final SystemBody b, final List<SurveyCuriosity> results) {
  void add(CuriosityKind kind, [double? value]) =>
      results.add(SurveyCuriosity(kind, b, value: value));

  final orbit = _seconds(b.orbitalPeriodDays);
  final spin = _seconds(b.rotationPeriodDays);
  const sixHours = 6 * 3600;
  if (orbit != null &&
      spin != null &&
      orbit < sixHours &&
      spin < sixHours &&
      (spin - orbit).abs() < 1) {
    add(CuriosityKind.fastOrbitAndRotation, orbit);
  } else {
    if (orbit != null && orbit < sixHours) add(CuriosityKind.fastOrbit, orbit);
    if (spin != null && spin < sixHours) add(CuriosityKind.fastRotation, spin);
  }

  final radius = b.radiusKm;
  if (radius != null && radius.isFinite && radius > 0) {
    if (radius < 250) add(CuriosityKind.tiny, radius);
    final gravity = b.surfaceGravity;
    if (spin != null && gravity != null && gravity > 0) {
      // Equatorial centrifugal acceleration divided by surface gravity.
      final ratio =
          4 * math.pi * math.pi * radius * 1000 / (spin * spin * gravity);
      if (ratio.isFinite && ratio >= 1) add(CuriosityKind.extremeSpin, ratio);
    }
  }
  if (b.eccentricity case final e? when e >= 0.9 && e < 1) {
    add(CuriosityKind.eccentric, e);
  }
  if (b.axialTilt case final tilt? when (tilt.abs() - 90).abs() <= 0.5) {
    add(CuriosityKind.sideways, tilt);
  }
  if (b.landable == true) {
    if (b.gravityG case final g? when g.isFinite && g >= 3) {
      add(CuriosityKind.highGravity, g);
    }
    if (b.temperatureK case final k? when k.isFinite && k >= 1500) {
      add(CuriosityKind.hotSurface, k);
    }
  }

  final depth = b.parents.where((p) => p.kind == BodyKind.planet).length;
  if (depth >= 3) add(CuriosityKind.nestedMoon);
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
  if (outer >= 1000000) add(CuriosityKind.vastRings, outer);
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
void _binary(SystemBody a, SystemBody b, List<SurveyCuriosity> results) {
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
    _approach(b, a, closest, results);
  } else {
    _approach(a, b, closest, results);
  }
}

void _satellite(
  SystemBody body,
  SystemBody host,
  List<SurveyCuriosity> results,
) {
  final orbit = _ellipse(body);
  if (orbit == null) return;
  final nearest = orbit.axis * (1 - orbit.e);
  _approach(body, host, nearest, results);
  final radius = body.radiusKm;
  if (host.rings.isEmpty ||
      host.kind != BodyKind.planet ||
      radius == null ||
      !radius.isFinite ||
      radius <= 0) {
    return;
  }

  // Require clearance over the entire radial sweep, including the moon
  // itself. A radial overlap alone says nothing about crossing the ring plane.
  final inner = nearest - radius;
  final outer = orbit.axis * (1 + orbit.e) + radius;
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
  final inGap = inside.isFinite && outside.isFinite;
  if (inGap || clearance <= 250) {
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
  if (gap <= 1000) {
    results.add(
      SurveyCuriosity(
        gap <= 0 ? CuriosityKind.contact : CuriosityKind.closeApproach,
        a,
        other: b,
        value: gap.abs(),
      ),
    );
  }
  if (gap <= 0) return;
  // Maximum angular diameter for an observer on the facing surface.
  if (a.landable == true && other / (nearest - r) >= 0.5) {
    results.add(
      SurveyCuriosity(
        CuriosityKind.giantSky,
        a,
        other: b,
        value: 360 / math.pi * math.asin(other / (nearest - r)),
      ),
    );
  }
}
