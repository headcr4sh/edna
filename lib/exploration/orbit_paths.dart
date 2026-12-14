import 'dart:math' as math;

import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/system_body.dart';

/// Whether two orbits around the same parent have points close enough for
/// the bodies to touch. This tests geometry only. The bodies may reach
/// those points at completely different times.
bool possibleOrbitContact(final SystemBody a, final SystemBody b) {
  if (!_positive(a.radiusKm) || !_positive(b.radiusKm)) return false;
  final x = a.semiMajorAxisKm, y = b.semiMajorAxisKm;
  final e = a.eccentricity, f = b.eccentricity;
  if (x == null || y == null || e == null || f == null) return false;
  final limit = a.radiusKm! + b.radiusKm!;
  // Most siblings have disjoint radial ranges. Avoid any trigonometry.
  if ((x - y).abs() > x * e + y * f + limit) return false;

  final first = KeplerOrbit.fromBody(a);
  final second = KeplerOrbit.fromBody(b);
  if (first == null || second == null) return false;
  // Coincident paths (including a circular orbit with a different choice
  // of periapsis) tell us nothing about the separation of co-orbitals.
  if (x == y &&
      e == f &&
      first.normal.dot(second.normal).abs() > 1 - 1e-14 &&
      (e == 0 || first.p.dot(second.p) > 1 - 1e-14)) {
    return false;
  }
  return first.touches(second, limit) || second.touches(first, limit);
}

bool _positive(final double? n) => n != null && n.isFinite && n > 0;

extension on KeplerOrbit {
  // Position and its first two derivatives with respect to eccentric anomaly.
  (OrbitPoint, OrbitPoint, OrbitPoint) _at(double angle) {
    final c = math.cos(angle), s = math.sin(angle);
    final offset = p * (a * c) + q * (b * s);
    return (offset - p * (a * e), q * (b * c) - p * (a * s), offset * -1);
  }

  // Project a direction onto this plane to seed the other anomaly.
  double _angle(OrbitPoint point) {
    final x = point.dot(p), y = point.dot(q);
    return math.atan2(b * y, a * (x + e * math.sqrt(x * x + y * y)));
  }

  bool touches(KeplerOrbit other, double limit) {
    // Minimise squared distance in the two independent anomalies with
    // bounded Newton steps. A missed minimum can hide a grazing pass, but
    // only a pair of actual points on the two ellipses can trigger a match.
    for (var i = 0; i < 16; i++) {
      var u = i * math.pi / 8;
      var v = other._angle(_at(u).$1);
      for (var step = 0; step < 16; step++) {
        final (x, dx, ddx) = _at(u);
        final (y, dy, ddy) = other._at(v);
        final gap = x - y;
        if (gap.dot(gap) <= limit * limit) return true;
        final uu = dx.dot(dx) + gap.dot(ddx);
        final vv = dy.dot(dy) - gap.dot(ddy);
        final uv = -dx.dot(dy);
        final det = uu * vv - uv * uv;
        if (uu <= 0 || det <= 0) break;
        final gu = gap.dot(dx), gv = -gap.dot(dy);
        final du = (gu * vv - gv * uv) / det;
        final dv = (gv * uu - gu * uv) / det;
        if (du.abs() + dv.abs() < 1e-13) break;
        u -= du.clamp(-0.5, 0.5);
        v -= dv.clamp(-0.5, 0.5);
      }
    }
    return false;
  }
}
