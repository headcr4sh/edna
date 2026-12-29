import 'dart:math' as math;

import 'package:edna/system_map/body_surface.dart' show rotationAngle;
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_light.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/system_body.dart';

/// Geographic degrees, independent of view and simulation time.
typedef SurfaceSpot = ({SystemBody body, double latitude, double longitude});

const _rad = math.pi / 180;
const _turn = 2 * math.pi;
const _day = Duration.millisecondsPerDay;
final _lastDate = DateTime.fromMillisecondsSinceEpoch(
  100000000 * _day,
  isUtc: true,
);

extension SurfaceLocation on SurfaceSpot {
  String get coordinates =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  OrbitPoint normal(OrreryNode node, DateTime time) =>
      node.equator.surfaceNormal(
        latitude * _rad,
        longitude * _rad + rotationAngle(node.body.rotationPeriodDays, time),
      );
}

/// Only an incomplete search has an `until` date. Never infer permanent
/// daylight or darkness from a search that ran out of evaluations.
typedef SunEvents = ({DateTime? rise, DateTime? set, DateTime? until});
const SunEvents _never = (rise: null, set: null, until: null);

/// Local sky in the same rotating frame as the surface markers.
class SurfaceSun {
  SurfaceSun._(this.spot, this.host, this.star);

  final SurfaceSpot spot;
  final OrreryNode host, star;

  static Iterable<SurfaceSun> forSpot(SystemMap map, SurfaceSpot spot) sync* {
    final host = OrreryModel(map).match(spot.body);
    final days = host?.body.rotationPeriodDays;
    if (host == null || days == null || !days.isFinite || days == 0) return;
    final frame = host.frame;
    for (final star in frame.descendants) {
      if (star.frame == frame && OrreryLight.isSun(star)) {
        yield SurfaceSun._(spot, host, star);
      }
    }
  }

  // Sum only the two paths to the common ancestor. A moon's distant
  // companion and its parent can have very different orbital periods.
  late final _path = _relativeOrbits();
  List<(OrreryNode, double)> _relativeOrbits() {
    final path = <(OrreryNode, double)>[];
    final ancestors = <OrreryNode>{host};
    for (var n = host; n != host.frame;) {
      n = n.parent!;
      ancestors.add(n);
    }
    var common = star;
    while (!ancestors.contains(common)) {
      path.add((common, 1));
      common = common.parent!;
    }
    for (var n = host; n != common; n = n.parent!) {
      path.add((n, -1));
    }
    return path;
  }

  OrbitPoint _direction(DateTime time) {
    var delta = orbitOrigin;
    for (final (node, sign) in _path) {
      delta += node.orbit!.position(time)! * sign;
    }
    return delta;
  }

  /// Degrees above the horizon and clockwise from local north.
  ({double elevation, double? azimuth})? at(DateTime time) {
    final delta = _direction(time);
    final distance = math.sqrt(delta.dot(delta));
    if (!distance.isFinite || distance == 0) return null;
    final axes = host.equator;
    final lon =
        spot.longitude * _rad +
        rotationAngle(host.body.rotationPeriodDays, time);
    final east = axes.p * math.cos(lon) + axes.q * math.sin(lon);
    final north = axes.surfaceNormal(spot.latitude * _rad + math.pi / 2, lon);
    final altitude = spot.normal(host, time).dot(delta) / distance;
    return (
      elevation: math.asin(altitude.clamp(-1, 1)) / _rad,
      azimuth: altitude.abs() >= 1 - 1e-12 || spot.latitude.abs() == 90
          ? null
          : (math.atan2(east.dot(delta), north.dot(delta)) / _rad) % 360,
    );
  }

  /// The next crossings of the star's centre through the local horizon.
  SunEvents events(DateTime start) {
    final spin = host.body.rotationPeriodDays!;
    if (host.parent != star || (host.body.axialTilt ?? 0) != 0) {
      return _crossings(start, spin.abs());
    }
    if (spot.latitude.abs() == 90) return _never;
    final orbit = host.orbit!;
    if (orbit.e != 0) return _crossings(start, spin.abs());

    final year = host.body.orbitalPeriodDays!;
    if (spin == year) return _never;
    // Height is proportional to sin(orbital angle - rotating longitude).
    // On a circle both angles advance uniformly, including retrograde spin.
    final r = orbit.position(start)!;
    final phase =
        math.atan2(r.dot(orbit.q), r.dot(orbit.p)) -
        spot.longitude * _rad -
        rotationAngle(spin, start);
    final rate = (spin - year) / spin / year;
    DateTime? next(double angle) {
      final arc = ((angle - phase) * rate.sign) % _turn;
      final days = (arc == 0 ? 1 : arc / _turn) / rate.abs();
      if (days * _day > _lastDate.difference(start).inMilliseconds) {
        return null;
      }
      return start.add(Duration(milliseconds: (days * _day).ceil()));
    }

    final rise = next(rate > 0 ? 0 : math.pi);
    final set = next(rate > 0 ? math.pi : 0);
    return (
      rise: rise,
      set: set,
      until: rise == null || set == null ? _lastDate : null,
    );
  }

  /// Bound the curvature of h = surface normal · relative position. Over dt
  /// days linear interpolation can be off by at most max|h''| * dt² / 8.
  /// This lets us skip long nights and still resolve short days near a pole.
  SunEvents _crossings(DateTime start, double spin) {
    final omega = _turn / spin;
    final cosLat = math.cos(spot.latitude * _rad).abs();
    var curvature = 0.0, scale = 0.0, maxSpeed = 0.0;
    for (final (node, _) in _path) {
      final orbit = node.orbit!;
      final n = _turn / node.body.orbitalPeriodDays!;
      // Max distance at apoapsis, max speed and acceleration at periapsis.
      final radius = orbit.a * (1 + orbit.e);
      final speed = orbit.a * n * math.sqrt((1 + orbit.e) / (1 - orbit.e));
      final acceleration = orbit.a * n * n / ((1 - orbit.e) * (1 - orbit.e));
      scale += radius;
      maxSpeed += speed;
      curvature += acceleration + cosLat * omega * (2 * speed + omega * radius);
    }

    // Only a complete, repeating interval can establish that no crossing
    // will ever occur. A moon locked to its planet need not face its sun.
    final year = host.body.orbitalPeriodDays;
    final repeats =
        host.parent == star && (spin == year || spot.latitude.abs() == 90);
    final limit = _lastDate.difference(start).inMilliseconds;
    final cycle = repeats ? year! * _day : null;
    final end = cycle != null && cycle <= limit ? cycle.ceil() : limit;
    var entireCycleExcluded = cycle != null && cycle <= limit;
    // Bound work on the UI thread, not the number of days we can predict.
    var remaining = 4096;
    DateTime? rise, set, until;
    DateTime time(int ms) => start.add(Duration(milliseconds: ms));
    ({double height, double polarDays}) sample(int ms) {
      final t = time(ms);
      final r = _direction(t);
      // Outside this declination band no longitude can see a crossing.
      // Bound how soon orbital motion could bring the sun back into it.
      final margin =
          host.equator.normal.dot(r).abs() - cosLat * math.sqrt(r.dot(r));
      return (
        height: spot.normal(host, t).dot(r),
        polarDays: (margin - scale * 1e-12) / ((1 + cosLat) * maxSpeed),
      );
    }

    void search(
      int a,
      ({double height, double polarDays}) left,
      int b,
      double hb,
    ) {
      if (until != null || (rise != null && set != null)) return;
      final ha = left.height;
      final changes = (ha >= 0) != (hb >= 0);
      final days = (b - a) / _day;
      if (!changes &&
          (days < left.polarDays ||
              math.min(ha.abs(), hb.abs()) >
                  curvature * days * days / 8 + scale * 1e-12)) {
        return;
      }
      if (b - a <= Duration.millisecondsPerSecond) {
        entireCycleExcluded = false;
        if (changes) {
          if (ha >= 0) {
            set ??= time(b);
          } else {
            rise ??= time(b);
          }
        }
        return;
      }
      if (remaining-- <= 0) {
        until = time(a);
        return;
      }
      final mid = a + (b - a) ~/ 2;
      final middle = sample(mid);
      search(a, left, mid, middle.height);
      search(mid, middle, b, hb);
    }

    var a = 0;
    var left = sample(a);
    var b = repeats ? end : math.min(end, math.max(1, spin * _day)).ceil();
    while (a < end && until == null && (rise == null || set == null)) {
      final right = sample(b);
      search(a, left, b, right.height);
      a = b;
      left = right;
      b = math.min(end, b * 2);
    }
    if (rise != null && set != null) return (rise: rise, set: set, until: null);
    if (entireCycleExcluded && until == null) return _never;
    return (rise: rise, set: set, until: until ?? time(end));
  }
}
