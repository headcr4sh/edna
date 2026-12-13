import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edna/galaxy_map/view/camera.dart';

/// A horizontal grid snapped to whole light years, at the orbit centre's Y.
final class GalaxyGrid {
  GalaxyGrid(final ViewProjection view)
    : step = _step(view.distance),
      center = _snap(view.focus, _step(view.distance));

  final double step;
  final GalaxyPoint center;
  static const _radius = 34;
  double get radius => _radius * step;
  late final intersections = [
    for (var x = -35; x <= 35; x += 5)
      for (var z = -35; z <= 35; z += 5)
        (x: center.x + x * step, y: center.y, z: center.z + z * step),
  ];

  // The GPU scales and translates this one mesh. Snap to a major intersection
  // so every fifth line stays major. Three extra intervals cover the shift.
  static final _mesh = _makeMesh();
  Float32List get vertices => _mesh;

  static Float32List _makeMesh() {
    const n = _radius + 3;
    final vertices = Float32List((2 * n + 1) * (2 * n) * 4 * 4);
    var offset = 0;
    void vertex(final int x, final int z, final bool major) {
      vertices[offset++] = x / _radius;
      vertices[offset++] = 0;
      vertices[offset++] = z / _radius;
      vertices[offset++] = major ? 1 : 0;
    }

    // Subdivide at intersections to preserve the radial fade near the eye.
    for (var i = -n; i <= n; i++) {
      final major = i % 5 == 0;
      for (var j = -n; j < n; j++) {
        vertex(i, j, major);
        vertex(i, j + 1, major);
        vertex(j, i, major);
        vertex(j + 1, i, major);
      }
    }
    return vertices;
  }

  bool covers(final ViewProjection view) =>
      step == _step(view.distance) && center == _snap(view.focus, step);

  static GalaxyPoint _snap(final GalaxyPoint focus, final double step) => (
    x: (focus.x / (5 * step)).round() * (5 * step),
    y: focus.y,
    z: (focus.z / (5 * step)).round() * (5 * step),
  );

  static double _step(final double distance) {
    final target = math.max(1.0, distance / 14);
    var scale = 1.0;
    while (scale * 10 < target) {
      scale *= 10;
    }
    for (final multiplier in const [1, 2, 5]) {
      if (scale * multiplier >= target) return scale * multiplier;
    }
    return scale * 10;
  }

  static double opacity(final ViewProjection view) {
    final fade = ((view.distance - 5800) / 100000).clamp(0.0, 1.0);
    final horizon = math.min(1.0, view.elevation.abs() / 0.15);
    final overview = math.min(1.0, view.distance / 5800);
    return (1 - 0.8 * fade) * (1 - overview * (1 - horizon));
  }
}
