import 'dart:typed_data';

import 'package:edna/galaxy_map/star_buffer.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/view/overview.dart';
import 'package:edna/galaxy_map/view/regions.dart';

final quad = Float32List.fromList([-1, -1, 1, -1, -1, 1, 1, 1]);

enum GalaxyLayer {
  background('Background'),
  clouds('Overview'),
  starlight('Overview'),
  nebula('Nebula'),
  grid('Grid'),
  regions('Regions'),
  systems('Stars');

  const GalaxyLayer(this.shader);
  final String shader;
  bool get isOverview => this == clouds || this == starlight;
  bool get instanced => isOverview || this == systems || this == regions;
}

/// Shared draw order and shader parameters for Flutter GPU and WebGL2.
final class GalaxyFrame {
  GalaxyFrame({
    required this.view,
    required this.grid,
    required this.dpr,
    required this.seconds,
    required this.systems,
    this.background = true,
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
  final bool background;
  final GalaxyOverview? overview;
  final NebulaAtlas? nebulaAtlas;
  final Map<String, Nebula> nebulae;
  final bool moving;
  final Float32List? regionBoundaries;

  late final double overviewOpacity = _overviewOpacity();
  late final double regionOpacity = regionBoundaries == null
      ? 0
      : GalaxyRegions.borderOpacity(view);

  // Rounded segments overlap at their ends. During the fade the stencil
  // lets only the first stroke covering each sample contribute to its colour.
  bool get fadingRegions => regionOpacity > 0 && regionOpacity < 1;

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
    // Common std140 Frame for the map shaders. Each submit copies these
    // uniforms immediately. Stars append one more vec4 for their appearance.
    final frame = <double>[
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
    ];
    final uniforms = Float32List.fromList(frame);
    if (background) submit(GalaxyLayer.background, quad, 4, uniforms);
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
    final boundaries = regionBoundaries;
    if (boundaries != null && regionOpacity > 0) {
      // The centre line gets priority with both stencil and opaque painting.
      uniforms[24] = fadingRegions ? 1 : 0;
      uniforms[25] = regionOpacity;
      uniforms[26] = GalaxyRegions.planeY(view) - focus.y;
      submit(GalaxyLayer.regions, boundaries, boundaries.length ~/ 4, uniforms);
      uniforms[24] = 1 - uniforms[24];
      submit(GalaxyLayer.regions, boundaries, boundaries.length ~/ 4, uniforms);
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
    if (systems.isEmpty) return;
    final options = view.options;
    final starUniforms = Float32List.fromList([
      ...frame,
      options.starScale,
      options.starSizeVariation,
      options.starDistanceFalloff,
      options.starOpacityFalloff,
    ]);
    for (final cell in systems) {
      submit(
        GalaxyLayer.systems,
        cell,
        cell.length ~/ starStride,
        starUniforms,
      );
    }
  }
}
