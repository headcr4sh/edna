import 'dart:math' as math;

import 'package:edna/system_map/system_body.dart';

/// Kilometres in the camera's coordinate system (Y up, X/Z reference plane).
typedef OrbitPoint = ({double x, double y, double z});

const orbitOrigin = (x: 0.0, y: 0.0, z: 0.0);
const _rad = math.pi / 180;
const _turn = math.pi * 2;

extension OrbitVector on OrbitPoint {
  double dot(OrbitPoint v) => x * v.x + y * v.y + z * v.z;
  OrbitPoint operator *(double k) => (x: k * x, y: k * y, z: k * z);
  OrbitPoint operator +(OrbitPoint v) => (x: x + v.x, y: y + v.y, z: z + v.z);
  OrbitPoint operator -(OrbitPoint v) => (x: x - v.x, y: y - v.y, z: z - v.z);
}

/// Unit axes along periapsis, across the orbit and normal to the plane.
final class OrbitAxes {
  const OrbitAxes(this.p, this.q, this.normal);

  static const reference = OrbitAxes((x: 1, y: 0, z: 0), (x: 0, y: 0, z: 1), (
    x: 0,
    y: 1,
    z: 0,
  ));

  final OrbitPoint p, q, normal;

  /// In-plane axes with +Y towards the observer, and the length of the
  /// observer's offset projected into this plane.
  ({OrbitPoint x, OrbitPoint y, double length}) facing(OrbitPoint eye) {
    final u = eye.dot(p), v = eye.dot(q);
    final length = math.sqrt(u * u + v * v);
    return (
      x: length == 0 ? p : (p * v - q * u) * (1 / length),
      y: length == 0 ? q : (p * u + q * v) * (1 / length),
      length: length,
    );
  }

  /// Outward normal at a latitude and rotating longitude (radians).
  /// The zero of rotationAngle lies along -q, increasing towards p.
  OrbitPoint surfaceNormal(double latitude, double longitude) =>
      (p * math.sin(longitude) - q * math.cos(longitude)) * math.cos(latitude) +
      normal * math.sin(latitude);

  OrbitAxes tilt(double degrees) {
    // In the X/Z orbital plane p × q points south. A positive rotation
    // about p therefore tips q towards -normal, both for the journal's
    // orbital inclination and for the axial tilt of the rotating surface.
    final c = math.cos(degrees * _rad), s = math.sin(degrees * _rad);
    return OrbitAxes(p, q * c - normal * s, normal * c + q * s);
  }

  OrbitAxes _turnInPlane(double degrees) {
    final c = math.cos(degrees * _rad), s = math.sin(degrees * _rad);
    return OrbitAxes(p * c + q * s, q * c - p * s, normal);
  }
}

/// One ellipse in the reference frame of its parent. Body positions require
/// a dated mean anomaly and a period. A partial orbit can still be drawn.
final class KeplerOrbit {
  KeplerOrbit._(this.body, this.a, this.e, this.axes);

  final SystemBody body;
  final double a, e;
  final OrbitAxes axes;
  late final double b = a * math.sqrt(1 - e * e);
  OrbitPoint get p => axes.p;
  OrbitPoint get q => axes.q;
  OrbitPoint get normal => axes.normal;

  static KeplerOrbit? fromBody(
    SystemBody body, {
    OrbitAxes parent = OrbitAxes.reference,
    bool allowMissingNode = false,
  }) {
    final a = body.semiMajorAxisKm;
    final e = body.eccentricity;
    final inclination = body.orbitalInclination;
    final periapsis = body.argumentOfPeriapsis;
    final node = body.ascendingNode ?? (allowMissingNode ? 0.0 : null);
    if (a == null ||
        !a.isFinite ||
        a <= 0 ||
        e == null ||
        !e.isFinite ||
        e < 0 ||
        e >= 1 ||
        inclination == null ||
        !inclination.isFinite ||
        periapsis == null ||
        !periapsis.isFinite ||
        node == null ||
        !node.isFinite) {
      return null;
    }
    // The journal measures the node and periapsis in the opposite sense
    // to increasing anomaly. The inclination already carries its sign.
    final axes = parent
        ._turnInPlane(-node)
        .tilt(inclination)
        ._turnInPlane(-periapsis);
    return KeplerOrbit._(body, a, e, axes);
  }

  OrbitPoint at(double eccentricAnomaly) =>
      p * (a * (math.cos(eccentricAnomaly) - e)) +
      q * (b * math.sin(eccentricAnomaly));

  late final bool timed =
      body.ascendingNode != null &&
      body.meanAnomaly?.isFinite == true &&
      body.anomalyEpoch != null &&
      body.orbitalPeriodDays?.isFinite == true &&
      body.orbitalPeriodDays! > 0;

  OrbitPoint? position(DateTime time) {
    if (!timed) return null;
    final seconds =
        time.difference(body.anomalyEpoch!).inMicroseconds /
        Duration.microsecondsPerSecond;
    final period = body.orbitalPeriodDays! * Duration.secondsPerDay;
    final mean = body.meanAnomaly! * _rad + _turn * (seconds % period) / period;
    return at(_eccentricAnomaly(mean));
  }

  // Solve E - e sin(E) = M on a monotone interval. Bisect if a Newton
  // step would leave the bracket near periapsis on an eccentric orbit.
  double _eccentricAnomaly(double mean) {
    final m = (mean + math.pi) % _turn - math.pi;
    var low = -math.pi, high = math.pi, angle = m;
    for (var i = 0; i < 50; i++) {
      final error = angle - e * math.sin(angle) - m;
      if (error.abs() < 1e-14) break;
      if (error > 0) {
        high = angle;
      } else {
        low = angle;
      }
      final next = angle - error / (1 - e * math.cos(angle));
      angle = next > low && next < high ? next : (low + high) / 2;
    }
    return angle;
  }
}
