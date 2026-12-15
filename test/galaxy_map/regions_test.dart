import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:edna/galaxy_map/view/regions.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GalaxyRegions regions;
  setUpAll(() async => regions = await GalaxyRegions.load());

  test('Codex regions follow the X/Z footprint, independent of elevation', () {
    expect(regions.regionAt((x: 0, y: 0, z: 0)), 'Inner Orion Spur');
    expect(regions.regionAt((x: 0, y: -3000, z: 0)), 'Inner Orion Spur');
    expect(regions.regionAt((x: 25, y: -20, z: 25899)), 'Galactic Centre');
    expect(regions.regionAt((x: -1111, y: -135, z: 65269)), 'The Abyss');
    expect(regions.regionAt((x: -49000, y: 0, z: -24000)), isNull);
    expect(regions.regionAt((x: 0, y: 0, z: -50000)), isNull);
    expect(regions.regionAt((x: 51000, y: 0, z: 0)), isNull);
    // This raster cell lies just outside the fitted display arc.
    expect(regions.regionAt((x: -42706, y: 0, z: 8984)), "Aquila's Halo");
    expect(regions.regionAt((x: -42756, y: 0, z: 8984)), isNull);
  });

  test('display lines join up and trace each raster boundary once', () {
    final lines = regions.vertices;
    final neighbors = <Offset, Set<Offset>>{};
    for (var i = 0; i < lines.length; i += 4) {
      final a = Offset(lines[i], lines[i + 1]);
      final b = Offset(lines[i + 2], lines[i + 3]);
      if (a == b ||
          !(neighbors[a] ??= {}).add(b) ||
          !(neighbors[b] ??= {}).add(a)) {
        fail('Invalid or duplicate boundary $a to $b');
      }

      // The original IDs must change within one raster cell of the line.
      final center = (a + b) / 2;
      final nearby = {
        for (final dx in [-50, 0, 50])
          for (final dz in [-50, 0, 50])
            regions.regionAt((x: center.dx + dx, y: 0, z: center.dy + dz)),
      };
      if (nearby.length < 2) {
        fail('No raster boundary near $center');
      }
    }
    expect(neighbors.values.every((edges) => edges.length >= 2), isTrue);

    // The junction at the outer edge of Aquila's Halo has a straight
    // crossbar and a perpendicular arc, even at high magnification.
    final junction = neighbors.keys.singleWhere(
      (p) => (p - const Offset(-42189, 7799)).distance < 1,
    );
    final directions = [
      for (final p in neighbors[junction]!) (p - junction).direction,
    ]..sort();
    expect(directions, hasLength(3));
    expect(directions[2] - directions[1], closeTo(math.pi / 2, 0.005));
    expect(directions[1] - directions[0], closeTo(math.pi, 0.001));
  });

  test('opaque outlines precede the centre lines on the same plane', () {
    final camera = OrbitCamera()
      ..topView(const Size(1280, 720), animate: false);
    addTearDown(camera.dispose);
    List<GalaxyLayer> draw(final bool enabled, {double planeY = 0}) {
      final view = camera.view(const Size(1280, 720));
      final grid = GalaxyGrid(view);
      final layers = <GalaxyLayer>[];
      final passes = <double>[];
      GalaxyFrame(
        view: view,
        grid: grid,
        regionBoundaries: enabled ? regions.vertices : null,
        dpr: 1,
        seconds: 0,
        systems: [],
      ).draw((layer, vertices, count, uniforms) {
        layers.add(layer);
        if (layer == GalaxyLayer.regions) {
          expect(vertices, same(regions.vertices));
          expect(count, regions.vertices.length ~/ 4);
          passes.add(uniforms[24]);
          expect(uniforms[25], 1);
          expect(uniforms[26], planeY - view.focus.y);
          expect(
            uniforms[27],
            closeTo(view.size.height * view.focalLength / 2, 0.001),
          );
        }
      });
      expect(passes, enabled ? [0, 1] : isEmpty);
      return layers;
    }

    expect(draw(false), [GalaxyLayer.background, GalaxyLayer.grid]);
    final withBorders = [
      GalaxyLayer.background,
      GalaxyLayer.regions,
      GalaxyLayer.regions,
      GalaxyLayer.grid,
    ];
    for (final (focusY, planeY) in _planeHeights) {
      camera.move(0, 0, focusY - camera.focus.y);
      expect(draw(true, planeY: planeY), withBorders);
    }
  });

  test('the two strokes fade together and disappear at local scales', () {
    // Framing of the Aquila's Halo / Errant Marches junction in the game.
    List<double> strokes(double distance, Size size, double dpr) {
      final camera = OrbitCamera(
        pose: (
          focus: (x: -39796, y: 1061, z: 10385),
          azimuth: 0.409,
          elevation: 1.358,
          distance: distance,
        ),
      );
      addTearDown(camera.dispose);
      final view = camera.view(size);
      final passes = <double>[];
      final opacity = <double>[];
      final frame = GalaxyFrame(
        view: view,
        grid: GalaxyGrid(view),
        regionBoundaries: regions.vertices,
        dpr: dpr,
        seconds: 0,
        systems: [],
      );
      frame.draw((layer, vertices, count, uniforms) {
        if (layer != GalaxyLayer.regions) return;
        passes.add(uniforms[24]);
        opacity.add(uniforms[25]);
      });
      if (frame.fadingRegions) expect(passes, [1, 0]);
      return opacity;
    }

    for (final (size, dpr) in [
      (const Size(2560, 1440), 1.0),
      (const Size(900, 600), 2.0),
    ]) {
      expect(strokes(18000, size, dpr), [1, 1]);
      final middle = strokes(14000, size, dpr);
      expect(middle, hasLength(2));
      expect(middle, everyElement(inInclusiveRange(0.5, 0.75)));
      final faint = strokes(11313, size, dpr);
      expect(faint, hasLength(2));
      expect(faint, everyElement(closeTo(0.22, 0.01)));
      expect(strokes(8400, size, dpr), isEmpty);
      expect(strokes(24, size, dpr), isEmpty);
    }
  });

  testWidgets('region names and outlines fade with the GPU borders', (_) async {
    const size = Size(1280, 720);
    final cache = GalaxyAnnotationCache();
    addTearDown(cache.dispose);
    for (final (distance, elevation) in [
      (18000.0, math.pi / 2),
      (11313.0, math.pi / 2),
      (11313.0, 0.075),
      (8400.0, math.pi / 2),
    ]) {
      final camera = OrbitCamera(
        options: const GalaxyMapOptions().withValue(MapOption.textScale, 1.25),
        pose: (
          focus: (x: 25, y: 0, z: 25899),
          azimuth: 0,
          elevation: elevation,
          distance: distance,
        ),
      );
      addTearDown(camera.dispose);
      final view = camera.view(size);
      final frame = GalaxyFrame(
        view: view,
        grid: GalaxyGrid(view),
        regionBoundaries: regions.vertices,
        dpr: 1,
        seconds: 0,
        systems: [],
      );
      final passes = <bool>{};
      regions.paint(
        TestRecordingCanvas(),
        view,
        layout: (name, fontSize, color, outline) {
          expect(fontSize, 13.5 * 1.25);
          expect(color.a, closeTo(frame.regionOpacity, 1e-6));
          passes.add(outline);
          return cache.label(name, fontSize, color, outline);
        },
      );
      expect(passes, frame.regionOpacity == 0 ? isEmpty : {false, true});
    }
  });

  testWidgets('labels follow the bounded region plane and clear controls', (
    tester,
  ) async {
    // Leave room for all 42 names, even in the test font.
    const size = Size(16384, 16384);
    final camera = OrbitCamera();
    final cache = GalaxyAnnotationCache();
    addTearDown(camera.dispose);
    addTearDown(cache.dispose);
    final anchors = <String, GalaxyPoint>{};
    int paint({final double planeY = 0, final List<Rect> controls = const []}) {
      final canvas = TestRecordingCanvas();
      final labels = <(String, Size)>[];
      final view = camera.view(size);
      regions.paint(
        canvas,
        view,
        layout: (name, fontSize, color, outline) {
          final painter = cache.label(name, fontSize, color, outline);
          if (outline) labels.add((name, painter.size));
          return painter;
        },
        controls: controls,
      );
      final calls = canvas.invocations
          .map((call) => call.invocation)
          .where((call) => call.memberName == #drawParagraph)
          .toList();
      expect(calls, hasLength(labels.length * 2));
      for (final (index, (name, bounds)) in labels.indexed) {
        final origin = calls[index * 2].positionalArguments.last as Offset;
        final center = bounds.center(origin);
        if (view.focus.y == 0) {
          final position = camera.gridPoint(center, size)!;
          expect(regions.regionAt(position), name);
          anchors[name] = position;
        } else {
          final anchor = anchors[name]!;
          final expected = view.project((x: anchor.x, y: planeY, z: anchor.z))!;
          expect(center.dx, closeTo(expected.dx, 0.01));
          expect(center.dy, closeTo(expected.dy, 0.01));
        }
      }
      return labels.length;
    }

    expect(paint(), 0);
    camera.overview(size);
    for (final (focusY, planeY) in _planeHeights) {
      camera.move(0, 0, focusY - camera.focus.y);
      expect(paint(planeY: planeY), 42);
    }
    expect(paint(controls: [Offset.zero & size]), 0);
  });
}

// Navigation grid Y and expected Codex plane Y, in light years.
const _planeHeights = <(double, double)>[
  (0, 0),
  (1700, 1700),
  (3500, 3500),
  (7000, 3500),
  (-1700, -1700),
  (-3500, -3500),
  (-7000, -3500),
];
