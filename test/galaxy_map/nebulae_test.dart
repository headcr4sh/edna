import 'dart:ui';

import 'package:edna/data/remote_data.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/landmarks.dart';
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NebulaAtlas atlas;
  late List<Landmark> entries;
  setUpAll(() async {
    entries = (await loadLandmarks())
        .where((e) => e.category == 'nebulae')
        .toList();
    atlas = await NebulaAtlas.load();
  });

  test('every nebula has a distinct anchor and a usable gas field', () async {
    expect(atlas.width, 2048);
    expect(atlas.height, 2048);
    expect(atlas.pixels.length, 2048 * 2048 * 4);
    expect(await NebulaAtlas.load(), same(atlas));
    final addresses = <String>{};
    for (final entry in entries) {
      final star = entry.reference;
      expect(addresses.add(star.addressKey!), isTrue, reason: entry.title);
      final cloud = atlas.resolve(star, entry.title)!;
      expect(cloud.radius, greaterThan(0));
      expect(cloud.center, star.position);
    }
  });

  test(
    'volume positions track catalogue corrections independently of markers',
    () async {
      final star = entries
          .firstWhere((e) => e.title == 'Orion Nebula')
          .reference;
      final id = star.addressKey!;
      var reads = 0;
      final catalogue = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) async {
            reads++;
            if (reads == 1) {
              expect(params, {'landmarks': true});
              return [
                [id, 'Orion', 10, 20, 30, null],
              ];
            }
            expect(params['addresses'], contains(id));
            return [
              [id, 'Corrected', 40, 50, 60, null],
            ];
          },
        ),
      );
      final layers = MapLayers()..enabled = {MapLayer.volumes};
      await layers.load(catalogue);
      layers.rebuild([]);
      expect(layers.markers, isEmpty);
      expect(layers.nebulae.keys, [id]);
      expect(layers.nebulae[id]!.center, (x: 10.0, y: 20.0, z: 30.0));
      layers.invalidate({galaxyCell(10, 20, 30)!});
      expect(layers.needsLoad, isTrue);
      await layers.load(catalogue);
      layers.enabled.add(MapLayer.nebulae);
      layers.rebuild([]);
      final cloud = layers.nebulae[id]!;
      expect(cloud.star, same(layers.markers[id]!.star));
      expect(cloud.center, (x: 40.0, y: 50.0, z: 60.0));
      layers.enabled.remove(MapLayer.volumes);
      layers.rebuild([]);
      expect(layers.nebulae, isEmpty);
      expect(layers.atlas, isNull);
      expect(layers.markers[id]!.caption(selected: true), 'Orion Nebula');
      expect(reads, 2);
    },
  );

  test('bounded draws run back to front and include the inside of a cloud', () {
    final camera = OrbitCamera(
      pose: (focus: (x: 0, y: 0, z: 0), azimuth: 0, elevation: 0, distance: 24),
    );
    final view = camera.view(const Size(1280, 720));
    final orion = entries.firstWhere((e) => e.title == 'Orion Nebula');
    Nebula at(double x, double z) => atlas.resolve(
      GalaxySystem(
        address: orion.reference.address,
        name: 'Test',
        x: x,
        y: 0,
        z: z,
      ),
      orion.title,
    )!;
    final frame = GalaxyFrame(
      view: view,
      grid: GalaxyGrid(view),
      dpr: 1,
      seconds: 0,
      systems: [],
      nebulaAtlas: atlas,
      nebulae: {
        'inside': at(0, -24),
        'behind': at(0, -100),
        'near': at(0, 100),
        'far': at(0, 300),
        'tiny': at(0, 50000),
        'outside': at(700, 300),
        'edge': at(100, 100),
      },
    );
    final sizes = <double>[];
    frame.draw((layer, vertices, count, uniforms) {
      if (layer != GalaxyLayer.nebula) return;
      expect(count, 4);
      expect(uniforms.length, 36);
      expect(uniforms.every((x) => x.isFinite), isTrue);
      expect(uniforms.sublist(16, 20), everyElement(inInclusiveRange(-1, 1)));
      sizes.add(uniforms[23]);
    });
    expect(sizes.length, 4);
    expect(sizes, orderedEquals([...sizes]..sort()));
  });

  testWidgets('a centred nebula keeps nearby system labels visible', (
    tester,
  ) async {
    final orion = entries.firstWhere((e) => e.title == 'Orion Nebula');
    final star = orion.reference;
    final camera = OrbitCamera(focus: star.position);
    final cache = GalaxyAnnotationCache();
    addTearDown(camera.dispose);
    addTearDown(cache.dispose);
    const size = Size(900, 600);
    final view = camera.view(size);
    int paragraphs(List<GalaxySystem> stars) {
      final canvas = TestRecordingCanvas();
      GalaxyAnnotations(
        cache: cache,
        view: view,
        grid: GalaxyGrid(view),
        pointer: null,
        stars: stars,
        selected: star,
        nebulae: {star.addressKey!: atlas.resolve(star, orion.title)!},
      ).paint(canvas, size);
      return canvas.invocations
          .where((call) => call.invocation.memberName == #drawParagraph)
          .length;
    }

    final nearby = GalaxySystem(
      name: 'Nearby',
      x: star.x - 3,
      y: star.y,
      z: star.z,
    );
    expect(paragraphs([nearby]), greaterThan(paragraphs([])));
  });

  test('fitting tiny planetary nebulae keeps the next scroll continuous', () {
    final camera = OrbitCamera();
    const size = Size(400, 800);
    final entry = entries.firstWhere((e) => e.title == 'NGC 6790 Nebula');
    final cloud = atlas.resolve(entry.reference, entry.title)!;
    camera.fitSphere(
      cloud.center,
      cloud.radius,
      size,
      azimuth: cloud.azimuth,
      elevation: cloud.elevation,
      animate: false,
    );
    final view = camera.view(size);
    final bounds = cloud.project(
      view,
      view.depth(cloud.center),
      1,
      moving: false,
    )!;
    expect(bounds[16], closeTo(-.82, .001));
    expect(bounds[18], closeTo(.82, .001));
    camera.zoom(1.1, size);
    expect(camera.distance, closeTo(view.distance * 1.1, 1e-6));
  });
}
