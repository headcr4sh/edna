import 'dart:ui' as ui;
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:edna/render/map_gpu.dart';
import 'package:flutter/widgets.dart';

const _corner = [('corner', 2)];
const galaxyPrograms = {
  'Background': Program('Background', _corner, blend: Compositing.opaque),
  'Overview': Program(
    'Overview',
    _corner,
    instances: [('position', 3), ('color', 4)],
    pointsOnWeb: true,
    blend: Compositing.straight,
  ),
  'Nebula': Program('Nebula', _corner, sampler: 'nebulaAtlas'),
  'Grid': Program('Grid', [('line', 4)], lines: true),
  'Regions': Program('Regions', _corner, instances: [('segment', 4)]),
  'Stars': Program(
    'Stars',
    batchInstances: true,
    blend: Compositing.screen,
    _corner,
    instances: [('positionTime', 4), ('starColor', 4)],
  ),
};

ui.Image drawGalaxy(MapGpu device, GalaxyFrame frame) => device.render(
  frame.width,
  frame.height,
  stencil: frame.regionBoundaries != null,
  (submit) {
    final atlas = frame.nebulaAtlas;
    frame.draw((layer, vertices, count, uniforms) {
      final grid = layer == GalaxyLayer.grid;
      submit(
        galaxyPrograms[layer.shader]!,
        grid ? vertices : quad,
        count,
        uniforms,
        instances: layer.instanced ? vertices : null,
        texture: layer == GalaxyLayer.nebula && atlas != null
            ? (width: atlas.width, height: atlas.height, pixels: atlas.pixels)
            : null,
        stencil: layer == GalaxyLayer.regions && frame.fadingRegions,
      );
    });
  },
);

class GalaxySurface extends StatefulWidget {
  const GalaxySurface({super.key, required this.frame, required this.onError});

  final GalaxyFrame frame;
  final void Function(Object error, StackTrace stack) onError;

  @override
  State<GalaxySurface> createState() => _GalaxySurfaceState();
}

class _GalaxySurfaceState extends State<GalaxySurface> {
  MapGpu? _renderer;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final renderer = await MapGpu.create('galaxy', galaxyPrograms.values);
      if (!mounted) {
        renderer.dispose();
        return;
      }
      setState(() => _renderer = renderer);
    } catch (error, stack) {
      if (mounted) widget.onError(error, stack);
    }
  }

  @override
  void dispose() {
    _renderer?.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => CustomPaint(
    painter: _renderer == null ? null : _MapPainter(_renderer!, widget.frame),
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.renderer, this.frame);

  final MapGpu renderer;
  final GalaxyFrame frame;

  @override
  void paint(final Canvas canvas, final Size size) {
    final image = drawGalaxy(renderer, frame);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint(),
    );
    image.dispose();
  }

  @override
  bool shouldRepaint(final _MapPainter old) => old.frame != frame;
}
