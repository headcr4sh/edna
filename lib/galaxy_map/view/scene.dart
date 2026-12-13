import 'dart:typed_data';

import 'package:edna/galaxy_map/star_buffer.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/view/overview.dart';

final quad = Float32List.fromList([-1, -1, 1, -1, -1, 1, 1, 1]);

enum GalaxyLayer {
  background('Background'),
  clouds('Overview'),
  starlight('Overview'),
  nebula('Nebula'),
  grid('Grid'),
  systems('Stars');

  const GalaxyLayer(this.shader);
  final String shader;
  bool get isOverview => this == clouds || this == starlight;
  bool get instanced => isOverview || this == systems;
}

/// Shared draw order and shader parameters for Flutter GPU and WebGL2.
final class GalaxyFrame {
  GalaxyFrame({
    required this.view,
    required this.grid,
    required this.dpr,
    required this.seconds,
    required this.systems,
    this.overview,
    this.nebulaAtlas,
    this.nebulae = const {},
    this.moving = false,
    this.regionBoundaries,
  });

  final ViewProjection view;
  final GalaxyGrid grid;
  final double dpr;
  final double seconds;
  final List<Float32List> systems;
  final GalaxyOverview? overview;
  final NebulaAtlas? nebulaAtlas;
  final Map<String, Nebula> nebulae;
  final bool moving;
  final Float32List? regionBoundaries;

  late final double overviewOpacity = _overviewOpacity();

  double _overviewOpacity() {
    final t = ((view.distance - 450) / 5800).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  int get width => (view.size.width * dpr).round().clamp(1, 16384);
  int get height => (view.size.height * dpr).round().clamp(1, 16384);

  void draw(
    final void Function(
      GalaxyLayer layer,
      Float32List vertices,
      int count,
      Float32List uniforms,
    )
    submit,
  ) {
    final focus = view.focus;
    // Common std140 Frame for the map shaders. The last vec4 holds
    // pass-specific options. Each submit copies the uniforms immediately.
    final uniforms = Float32List.fromList([
      ...view.matrix,
      focus.x,
      focus.y,
      focus.z,
      view.distance,
      width.toDouble(),
      height.toDouble(),
      dpr,
      seconds,
      0,
      view.frustum.near,
      view.frustum.far,
      height * view.focalLength / 2,
    ]);
    submit(GalaxyLayer.background, quad, 4, uniforms);
    final distant = overview;
    if (distant != null && overviewOpacity > 0) {
      uniforms[24] = 1;
      uniforms[25] = overviewOpacity;
      submit(
        GalaxyLayer.clouds,
        distant.clouds,
        distant.clouds.length ~/ overviewStride,
        uniforms,
      );
      uniforms[24] = 0;
      submit(
        GalaxyLayer.starlight,
        distant.stars,
        distant.stars.length ~/ overviewStride,
        uniforms,
      );
    }
    uniforms[24] = grid.radius;
    uniforms[25] = GalaxyGrid.opacity(view);
    uniforms[26] = grid.center.x - focus.x;
    uniforms[27] = grid.center.z - focus.z;
    submit(
      GalaxyLayer.grid,
      grid.vertices,
      grid.vertices.length ~/ 4,
      uniforms,
    );
    if (nebulaAtlas != null && nebulae.isNotEmpty) {
      final visible = <(double, Float32List)>[];
      for (final nebula in nebulae.values) {
        final depth = view.depth(nebula.center);
        final data = nebula.project(view, depth, dpr, moving: moving);
        if (data != null) visible.add((depth, data));
      }
      visible.sort((a, b) => b.$1.compareTo(a.$1));
      for (final (_, data) in visible) {
        submit(GalaxyLayer.nebula, quad, 4, data);
      }
    }
    final boundaries = regionBoundaries;
    if (boundaries != null && view.elevation != 0) {
      uniforms[25] = (view.elevation.abs() / 0.15).clamp(0.0, 1.0);
      submit(GalaxyLayer.grid, boundaries, boundaries.length ~/ 4, uniforms);
    }
    uniforms[25] = view.frustum.near;
    uniforms[26] = view.frustum.far;
    for (final cell in systems) {
      submit(GalaxyLayer.systems, cell, cell.length ~/ starStride, uniforms);
    }
  }
}
