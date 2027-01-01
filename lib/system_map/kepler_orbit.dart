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
/// a dated mean anomaly and a period unless the view requests a preview.
final class KeplerOrbit {
  KeplerOrbit._(this.body, this.a, this.e, this.axes, this._preview);

  // The reference date anchors the simulated angle across visits and
  // changes to the time scale. It is never attached to the scan.
  static final _referenceDate = DateTime.utc(2000);
  final ({String system, SystemBody source})? _preview;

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
    ({String system, SystemBody source})? preview,
  }) {
    final a = body.semiMajorAxisKm;
    final fallback = preview == null ? null : 0.0;
    final e = body.eccentricity ?? fallback;
    final inclination = body.orbitalInclination ?? fallback;
    final periapsis = body.argumentOfPeriapsis ?? fallback;
    final node =
        body.ascendingNode ??
        preview?.source.ascendingNode ??
        (allowMissingNode ? 0.0 : null);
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
    return KeplerOrbit._(body, a, e, axes, preview);
  }

  OrbitPoint at(double eccentricAnomaly) =>
      p * (a * (math.cos(eccentricAnomaly) - e)) +
      q * (b * math.sin(eccentricAnomaly));

  late final bool _hasPeriod =
      body.orbitalPeriodDays?.isFinite == true && body.orbitalPeriodDays! > 0;

  /// Only measured elements qualify for a solid line.
  late final bool timed =
      _hasPeriod &&
      body.eccentricity != null &&
      body.orbitalInclination != null &&
      body.argumentOfPeriapsis != null &&
      body.ascendingNode != null &&
      body.meanAnomaly?.isFinite == true &&
      body.anomalyEpoch != null;

  /// Some catalogue orbits (e.g. Triton) have a signed period.
  bool get canPosition =>
      timed ||
      (_preview != null &&
          body.orbitalPeriodDays?.isFinite == true &&
          body.orbitalPeriodDays != 0);

  late final _motion = _makeMotion();
  ({DateTime epoch, double phase, double period}) _makeMotion() {
    final source = timed ? body : _preview!.source;
    final measured =
        source.meanAnomaly?.isFinite == true && source.anomalyEpoch != null;
    return (
      epoch: measured ? source.anomalyEpoch! : _referenceDate,
      phase: measured
          ? source.meanAnomaly! * _rad
          : _turn *
                bodySeed('${_preview!.system}:${source.id ?? source.name}') /
                65521,
      period: source.orbitalPeriodDays! * Duration.secondsPerDay,
    );
  }

  OrbitPoint? position(DateTime time) {
    if (!canPosition) return null;
    final (:epoch, :phase, :period) = _motion;
    final seconds =
        time.difference(epoch).inMicroseconds / Duration.microsecondsPerSecond;
    final mean = phase + _turn * (seconds % period.abs()) / period;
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
