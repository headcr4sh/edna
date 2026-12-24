import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart' show ViewProjection;
import 'package:edna/system_map/kepler_orbit.dart';

/// The visible arcs of a projected orbit, shared by painting and picking.
final class OrreryPath {
  // Picking needs only control points, not a native canvas path.
  late final Path path = _buildPath();
  Path _buildPath() {
    final path = Path();
    for (final (start, c, end, w) in _arcs) {
      path.moveTo(start.dx, start.dy);
      path.conicTo(c.dx, c.dy, end.dx, end.dy, w);
    }
    return path;
  }

  final _arcs = <(Offset, Offset, Offset, double)>[];

  OrreryPath(ViewProjection view, OrbitPoint focus, KeplerOrbit orbit)
    : this.ellipse(
        view,
        focus - orbit.p * (orbit.e * orbit.a),
        orbit.p * orbit.a,
        orbit.q * orbit.b,
      );

  /// A ring edge and an orbit need the same perspective clipping, including
  /// when the camera is inside the ellipse. [start] trims the foreground arc.
  OrreryPath.ellipse(
    ViewProjection view,
    OrbitPoint center,
    OrbitPoint x,
    OrbitPoint y, {
    double? start,
    double? end,
    Offset offset = Offset.zero,
  }) {
    final bounds = (Offset.zero & view.size).inflate(8).shift(-offset);
    final near = view.distance * .001;
    Offset screen(OrbitPoint p) =>
        view.project(p, clipViewport: false, clipDepth: false)!;

    // Project the control points of each rational quadratic arc and adjust
    // its weight for perspective. Split at the eye plane and viewport edges
    // to bound the work even at moon-level zoom.
    void arc(double mid, double half, OrbitPoint a, OrbitPoint b) {
      final weight = math.cos(half);
      final delta = x * math.cos(mid) + y * math.sin(mid);
      final control = center + delta * (1 / weight);
      final da = view.depth(a), db = view.depth(b), dc = view.depth(control);
      if (da < near && db < near && dc < near) return;
      if (da >= near && db >= near && dc >= near) {
        final start = screen(a), end = screen(b), c = screen(control);
        final box = _bounds(start, c, end);
        if (!bounds.overlaps(box)) return;
        if (box.longestSide < view.size.longestSide * 2) {
          final w = weight * dc / math.sqrt(da * db);
          _arcs.add((start, c, end, w));
          return;
        }
      }
      if (half < 1e-13) return;
      final middle = center + delta;
      arc(mid - half / 2, half / 2, a, middle);
      arc(mid + half / 2, half / 2, middle, b);
    }

    if (start != null && end != null) {
      // A surface grid line is bounded by the horizon and the poles.
      if (end <= start) return;
      final count = ((end - start) / (math.pi / 2)).ceil();
      final half = (end - start) / (2 * count);
      OrbitPoint point(double t) => center + x * math.cos(t) + y * math.sin(t);
      var a = point(start);
      for (var i = 0; i < count; i++) {
        final t = start + i * 2 * half;
        final b = point(t + 2 * half);
        arc(t + half, half, a, b);
        a = b;
      }
    } else if (start != null) {
      final half = (math.pi / 2 - start) / 2;
      final side = x * math.cos(start), up = center + y * math.sin(start);
      arc(start + half, half, up + side, center + y);
      arc(math.pi - start - half, half, center + y, up - side);
    } else {
      const half = math.pi / 4;
      final corners = [
        center + x,
        center + y,
        center - x,
        center - y,
        center + x,
      ];
      for (var i = 0; i < 4; i++) {
        arc((i * 2 + 1) * half, half, corners[i], corners[i + 1]);
      }
    }
  }

  /// Distance in logical pixels to the orbital track, including any dash
  /// gaps. Returns infinity if no arc is within [tolerance].
  double distanceTo(Offset point, double tolerance) {
    final area = Rect.fromCircle(center: point, radius: tolerance);
    var closest = double.infinity;
    // Positive-weight conics lie inside the control triangle. Subdivide only
    // near the pointer, until the chord is accurate to a hundredth of a pixel.
    void visit(Offset a, Offset c, Offset b, double weight) {
      final box = _bounds(a, c, b);
      if (area.left > box.right ||
          area.right < box.left ||
          area.top > box.bottom ||
          area.bottom < box.top) {
        return;
      }
      if (_segmentDistanceSquared(c, a, b) <= .0001) {
        closest = math.min(closest, _segmentDistanceSquared(point, a, b));
        return;
      }
      final left = (a + c * weight) / (1 + weight);
      final right = (b + c * weight) / (1 + weight);
      final middle = (left + right) * .5;
      final w = math.sqrt((1 + weight) * .5);
      visit(a, left, middle, w);
      visit(middle, right, b, w);
    }

    for (final (a, c, b, weight) in _arcs) {
      visit(a, c, b, weight);
    }
    return closest <= tolerance * tolerance
        ? math.sqrt(closest)
        : double.infinity;
  }

  static Rect _bounds(Offset a, Offset c, Offset b) =>
      Rect.fromPoints(a, b).expandToInclude(Rect.fromPoints(c, c));

  static double _segmentDistanceSquared(Offset point, Offset a, Offset b) {
    final ab = b - a, ap = point - a;
    final lengthSquared = ab.distanceSquared;
    if (lengthSquared == 0) return ap.distanceSquared;
    final t = (ab.dx * ap.dx + ab.dy * ap.dy) / lengthSquared;
    return (ap - ab * t.clamp(0.0, 1.0)).distanceSquared;
  }
}
