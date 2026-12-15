import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edna/galaxy_map/view/camera.dart';

/// A horizontal grid snapped to whole light years, at the orbit centre's Y.
final class GalaxyGrid {
  GalaxyGrid(final ViewProjection view)
    : step = _step(view.distance),
      _radiusSteps = _baseRadius * view.options.gridExtent,
      center = _snap(view.focus, _step(view.distance));

  static const _baseRadius = 17;
  final double step;
  final GalaxyPoint center;
  final double _radiusSteps;
  double get radius => _radiusSteps * step;

  /// Anchor labels to major lines even when a large font skips some of them.
  Iterable<GalaxyPoint> intersections(int stride) sync* {
    final spacing = 5 * step * stride;
    final reach = radius + 2.5 * step;
    final firstX = ((center.x - reach) / spacing).ceil() * spacing;
    final firstZ = ((center.z - reach) / spacing).ceil() * spacing;
    for (var x = firstX; x <= center.x + reach; x += spacing) {
      for (var z = firstZ; z <= center.z + reach; z += spacing) {
        yield (x: x, y: center.y, z: z);
      }
    }
  }

  // Keep the same GPU buffer across pan and zoom. Only the extent changes
  // the mesh, and only the most recent slider setting needs to be cached.
  static (double, Float32List)? _mesh;
  late final Float32List vertices = _makeMesh(_radiusSteps);

  static Float32List _makeMesh(double radiusSteps) {
    final cached = _mesh;
    if (cached != null && cached.$1 == radiusSteps) return cached.$2;
    // Three extra intervals cover the shift to the nearest major line.
    final n = radiusSteps.ceil() + 3;
    final vertices = Float32List((2 * n + 1) * 4 * 4);
    var offset = 0;
    void vertex(final int x, final int z, final bool major) {
      vertices[offset++] = x / radiusSteps;
      vertices[offset++] = 0;
      vertices[offset++] = z / radiusSteps;
      vertices[offset++] = major ? 1 : 0;
    }

    // grid.frag evaluates the fade per pixel, so a line needs only two ends.
    for (var i = -n; i <= n; i++) {
      final major = i % 5 == 0;
      vertex(i, -n, major);
      vertex(i, n, major);
      vertex(-n, i, major);
      vertex(n, i, major);
    }
    _mesh = (radiusSteps, vertices);
    return vertices;
  }

  bool covers(final ViewProjection view) =>
      _radiusSteps == _baseRadius * view.options.gridExtent &&
      step == _step(view.distance) &&
      center == _snap(view.focus, step);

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
