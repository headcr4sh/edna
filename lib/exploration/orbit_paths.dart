import 'dart:math' as math;

import 'package:edna/system_map/system_body.dart';

/// Whether two orbits around the same parent have points close enough for
/// the bodies to touch. This tests geometry only. The bodies may reach
/// those points at completely different times.
bool possibleOrbitContact(final SystemBody a, final SystemBody b) {
  if (!_valid(a) || !_valid(b)) return false;
  final limit = a.radiusKm! + b.radiusKm!;
  final x = a.semiMajorAxisKm!;
  final y = b.semiMajorAxisKm!;
  final e = a.eccentricity!;
  final f = b.eccentricity!;
  // Most siblings have disjoint radial ranges. Avoid any trigonometry.
  if ((x - y).abs() > x * e + y * f + limit) return false;

  final first = _Orbit(a);
  final second = _Orbit(b);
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

bool _valid(final SystemBody body) {
  final e = body.eccentricity;
  return _positive(body.radiusKm) &&
      _positive(body.semiMajorAxisKm) &&
      e != null &&
      e >= 0 &&
      e < 1 &&
      body.argumentOfPeriapsis?.isFinite == true &&
      body.ascendingNode?.isFinite == true &&
      body.orbitalInclination?.isFinite == true;
}

typedef _Vector = ({double x, double y, double z});

extension on _Vector {
  double dot(_Vector v) => x * v.x + y * v.y + z * v.z;
  _Vector operator *(double k) => (x: k * x, y: k * y, z: k * z);
  _Vector operator +(_Vector v) => (x: x + v.x, y: y + v.y, z: z + v.z);
  _Vector operator -(_Vector v) => (x: x - v.x, y: y - v.y, z: z - v.z);
}

/// Focus at the parent, with unit axes p (toward periapsis) and q.
final class _Orbit {
  _Orbit(SystemBody body) : a = body.semiMajorAxisKm!, e = body.eccentricity! {
    const rad = math.pi / 180;
    final node = body.ascendingNode! * rad;
    final tilt = body.orbitalInclination! * rad;
    final peri = body.argumentOfPeriapsis! * rad;
    final x = math.cos(node), y = math.sin(node);
    final c = math.cos(tilt), s = math.sin(tilt);
    final line = (x: x, y: y, z: 0.0);
    final across = (x: -y * c, y: x * c, z: s);
    normal = (x: y * s, y: -x * s, z: c);
    p = line * math.cos(peri) + across * math.sin(peri);
    q = across * math.cos(peri) - line * math.sin(peri);
  }

  final double a, e;
  late final double b = a * math.sqrt(1 - e * e);
  late final _Vector p, q, normal;

  // Position and its first two derivatives with respect to eccentric anomaly.
  (_Vector, _Vector, _Vector) _at(double angle) {
    final c = math.cos(angle), s = math.sin(angle);
    final offset = p * (a * c) + q * (b * s);
    return (offset - p * (a * e), q * (b * c) - p * (a * s), offset * -1);
  }

  // Project a direction onto this plane to seed the other anomaly.
  double _angle(_Vector point) {
    final x = point.dot(p), y = point.dot(q);
    return math.atan2(b * y, a * (x + e * math.sqrt(x * x + y * y)));
  }

  bool touches(_Orbit other, double limit) {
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
