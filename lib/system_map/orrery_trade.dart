part of 'orrery_scene.dart';

// Bright centre colours of the Galaxy Map's economy swatches.
const economyColors = {
  'tourism': Color(0xff943aff),
  'service': Color(0xff2862ff),
  'refinery': Color(0xffff941f),
  'extraction': Color(0xffff2820),
  'industrial': Color(0xffffed16),
  'agriculture': Color(0xff8be51a),
  'hightech': Color(0xff0aeeee),
  'colony': Color(0xff569aff),
  'military': Color(0xffff15f7),
  'terraforming': Color(0xff04fe20),
};

/// A circular arc in the equatorial plane, or a quadratic between orbits.
/// Keep endpoints in world space even when a station sprite is culled.
final class TradeCurve {
  TradeCurve(
    this.origin,
    this.x,
    this.z,
    this.sweep,
    this.bow,
    this.color,
    this.strong,
  );
  final OrbitPoint origin, x, z;
  final double sweep, bow;
  final Color color;
  final bool strong;
  double get width => strong ? 2.8 : 1.6;

  OrbitPoint at(double t) {
    if (sweep == 0) return origin + x * t + z * (t * t);
    final r = 1 + bow * t * (1 - t);
    return origin +
        x * (math.cos(sweep * t) * r) +
        z * (math.sin(sweep * t) * r);
  }
}

typedef _Endpoint = ({OrreryNode host, OrbitPoint point, double? angle});

List<TradeCurve> _tradeCurves(OrreryScene scene) {
  if (scene.tradeLinks.isEmpty) return const [];
  final view = scene.view;
  final bodies = <int, _Endpoint>{};
  final stations = <int, _Endpoint>{};
  for (final entry in scene.positions.entries) {
    final node = entry.key, center = entry.value;
    final id = node.body.id;
    if (id == null || !node.visible) continue;
    final host = (host: node, point: center, angle: null);
    bodies[id] = host;
    final markers = scene.facilities[id];
    if (markers == null) continue;
    final disc = OrreryDisc.project(view, center, node.body);
    final radius = node.body.physicalRadiusKm;
    final resolved =
        radius != null &&
        radius.isFinite &&
        radius > 0 &&
        (disc == null ||
            OrreryScene._clearance(disc) > FacilityMarker.iconSize);
    final ordered = FacilityMarker.orbitOrder(markers, id);
    final phase = OrreryScene.facilityPhase(node.body, scene.facilityTime);
    for (final (i, marker) in ordered.indexed) {
      if (marker.station == null) continue;
      if (!resolved) {
        stations[marker.marketId] = host;
        continue;
      }
      final direction = OrreryScene.orbitalDirection(
        node.equator,
        phase,
        i,
        ordered.length,
      );
      stations[marker.marketId] = (
        host: node,
        point: center + direction * (radius * OrreryScene.facilityOrbitFactor),
        angle: phase + 2 * math.pi * i / ordered.length,
      );
    }
  }

  final lanes = <(_Endpoint, _Endpoint), Set<String>>{};
  for (final link in scene.tradeLinks) {
    final a = link.source.surface
        ? bodies[link.source.parentId]
        : stations[link.source.marketId];
    final b = link.target.surface
        ? bodies[link.target.parentId]
        : stations[link.target.marketId];
    if (a == null ||
        b == null ||
        a == b ||
        !economyColors.containsKey(link.economy)) {
      continue;
    }
    (lanes[(a, b)] ??= {}).add(link.economy);
  }
  final result = <TradeCurve>[];
  for (final entry in lanes.entries) {
    final (a, b) = entry.key;
    final local = a.host == b.host;
    for (final (i, key) in (entry.value.toList()..sort()).indexed) {
      final color = economyColors[key]!;
      if (local && a.angle != null && b.angle != null) {
        final center = scene.positions[a.host]!;
        final axes = a.host.equator;
        final angle = a.angle!;
        final sweep = (b.angle! - angle) % (2 * math.pi);
        final radius =
            a.host.body.physicalRadiusKm! * OrreryScene.facilityOrbitFactor;
        final tangent = axes.q * math.cos(angle) - axes.p * math.sin(angle);
        result.add(
          TradeCurve(
            center,
            a.point - center,
            tangent * radius,
            sweep > math.pi + 1e-10 ? sweep - 2 * math.pi : sweep,
            .64 + i * .32,
            color,
            true,
          ),
        );
      } else {
        final delta = b.point - a.point;
        final up = a.host.equator.normal;
        final side = delta.crossTrade(up);
        final bend =
            (side.dot(side) < .01 * delta.dot(delta)
                ? delta.crossTrade(a.host.equator.p)
                : side) *
            (.35 + i * .12);
        final control = (a.point + b.point) * .5 + bend;
        final start = _exit(scene, result, a, control, color, false);
        final end = _exit(scene, result, b, control, color, true);
        final tangent = (control - start) * 2;
        result.add(
          TradeCurve(start, tangent, end - start - tangent, 0, 0, color, local),
        );
      }
    }
  }
  return result;
}

extension on OrbitPoint {
  OrbitPoint crossTrade(OrbitPoint b) =>
      (x: y * b.z - z * b.y, y: z * b.x - x * b.z, z: x * b.y - y * b.x);
  OrbitPoint get unitTrade => this * (1 / math.sqrt(dot(this)));
}

// Leave a far-side station along its orbit sphere until the line to the
// control point is tangent. The same construction runs backwards on arrival.
OrbitPoint _exit(
  OrreryScene scene,
  List<TradeCurve> curves,
  _Endpoint end,
  OrbitPoint control,
  Color color,
  bool reverse,
) {
  final center = scene.positions[end.host]!;
  final toward = control - center;
  final distance = math.sqrt(toward.dot(toward));
  if (distance == 0) return end.point;
  final direction = toward * (1 / distance);
  if (end.angle == null) {
    final r = end.host.body.physicalRadiusKm ?? 0;
    if (!r.isFinite || r <= 0) return center;
    return center + direction * math.min(r, distance);
  }
  final x = end.point - center;
  final r = math.sqrt(x.dot(x));
  final radial = x * (1 / r);
  final cosine = radial.dot(direction).clamp(-1.0, 1.0);
  final limit = (r / distance).clamp(0.0, 1.0);
  if (cosine >= limit) return end.point;
  final sweep = math.acos(cosine) - math.acos(limit);
  final perpendicular = direction - radial * cosine;
  final z =
      (perpendicular.dot(perpendicular) < 1e-14
          ? end.host.equator.normal
          : perpendicular.unitTrade) *
      r;
  final out = x * math.cos(sweep) + z * math.sin(sweep);
  final tangent = z * math.cos(sweep) - x * math.sin(sweep);
  curves.add(
    reverse
        ? TradeCurve(center, out, tangent, -sweep, 0, color, false)
        : TradeCurve(center, x, z, sweep, 0, color, false),
  );
  return center + out;
}

// Canvas fallback for devices without a depth buffer.
void _paintTradeCurves(Canvas canvas, OrreryScene scene) {
  for (final curve in scene.tradeCurves) {
    final paint = Paint()
      ..strokeWidth = curve.width
      ..strokeCap = StrokeCap.round;
    const steps = 96;
    var a = curve.at(0);
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      final b = curve.at(t);
      final segment = scene.view.projectSegment(a, b);
      if (segment case (final from, final to)) {
        final middle = curve.at(t - .5 / steps);
        final p = scene.view.project(
          middle,
          clipDepth: false,
          clipViewport: false,
        );
        if (p != null && scene.visibleTo(p, scene.view.depth(middle))) {
          final phase = (t - (scene.flow?.value ?? 0)) % 1;
          paint.color = curve.color.withValues(
            alpha: .35 + .65 * phase * phase,
          );
          canvas.drawLine(from, to, paint);
        }
      }
      a = b;
    }
  }
}
