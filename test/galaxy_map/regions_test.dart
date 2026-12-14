import 'dart:ui';

import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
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
  });

  test('each edge separates different regions and is drawn once', () {
    final lines = regions.vertices;
    final segments = <(double, double, double, double)>{};
    for (var i = 0; i < lines.length; i += 8) {
      final x = lines[i], z = lines[i + 2];
      final right = lines[i + 4], top = lines[i + 6];
      final mx = (x + right) / 2, mz = (z + top) / 2;
      final dx = x == right ? 1.0 : 0.0, dz = z == top ? 1.0 : 0.0;
      if (dx == dz ||
          lines[i + 1] != 0 ||
          lines[i + 5] != 0 ||
          lines[i + 3] != 2 ||
          lines[i + 7] != 2 ||
          !segments.add((x, z, right, top)) ||
          regions.regionAt((x: mx - dx, y: 0, z: mz - dz)) ==
              regions.regionAt((x: mx + dx, y: 0, z: mz + dz))) {
        fail('Invalid or duplicate boundary ($x, $z) to ($right, $top)');
      }
    }
    expect(segments, isNotEmpty);
  });

  test('boundaries add one optional draw to the existing GPU grid pass', () {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    final view = camera.view(const Size(1280, 720));
    final grid = GalaxyGrid(view);
    List<GalaxyLayer> draw(final bool enabled) {
      final layers = <GalaxyLayer>[];
      GalaxyFrame(
        view: view,
        grid: grid,
        regionBoundaries: enabled ? regions.vertices : null,
        dpr: 1,
        seconds: 0,
        systems: [],
      ).draw((layer, vertices, count, uniforms) {
        layers.add(layer);
        if (vertices == regions.vertices) {
          expect(count, regions.vertices.length ~/ 4);
          expect(uniforms[24], grid.radius);
          expect(uniforms[25], 1);
        }
      });
      return layers;
    }

    expect(draw(false), [GalaxyLayer.background, GalaxyLayer.grid]);
    expect(draw(true), [...draw(false), GalaxyLayer.grid]);
  });

  testWidgets('labels stay on Y=0 in their regions and clear controls', (
    tester,
  ) async {
    // Leave room for all 42 names, even in the test font.
    const size = Size(16384, 16384);
    final camera = OrbitCamera();
    final cache = GalaxyAnnotationCache();
    addTearDown(camera.dispose);
    addTearDown(cache.dispose);
    final anchors = <String, GalaxyPoint>{};
    int paint({final List<Rect> controls = const []}) {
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
          final expected = view.project(anchors[name]!)!;
          expect(center.dx, closeTo(expected.dx, 0.01));
          expect(center.dy, closeTo(expected.dy, 0.01));
        }
      }
      return labels.length;
    }

    expect(paint(), 0);
    camera.overview(size);
    expect(paint(), 42);
    camera.move(0, 0, 7000);
    expect(paint(), 42);
    expect(paint(controls: [Offset.zero & size]), 0);
  });
}
