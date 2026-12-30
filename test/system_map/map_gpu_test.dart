import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:edna/app_settings.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/render/map_gpu.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

/// Record the actual float stream sent to both drivers without requiring
/// a graphics context in the widget test runner.
class _Capture implements MapGpu {
  int sprites = 0;
  final axes = <Float32List>[];
  final tracks = <Float32List>[];
  final frames = <Float32List>[];
  final globeOpacities = <double>[];
  @override
  bool get multisampled => false;
  @override
  void dispose() {}
  @override
  Image render(
    int width,
    int height,
    void Function(Submit) draw, {
    bool depth = false,
    bool stencil = false,
  }) {
    expect(depth, isTrue);
    draw((
      p,
      vertices,
      count,
      frame, {
      instances,
      fragment,
      texture,
      stencil = false,
    }) {
      if (p.name == 'Sprite') {
        expect(texture, isNotNull);
        sprites++;
        return;
      }
      if (p.name == 'Track') {
        expect(p.depth, DepthTest.read);
        // The renderer reuses both uniform buffers on the next draw.
        if (count == 4 && vertices[1] == -1) {
          axes.add(Float32List.fromList(frame));
        } else {
          tracks.add(Float32List.fromList(fragment!));
        }
        return;
      }
      if (p.name == 'Band') return;
      expect(p.name, 'Globe');
      expect(p.depth, DepthTest.write);
      if (frame[23] > 0) {
        expect(fragment![27], 160);
        expect(frame[0], 80.5);
      } else {
        expect(fragment![27], lessThanOrEqualTo(0));
      }
      expect(vertices.length, count * 4);
      expect(vertices.every((v) => v.isFinite), isTrue);
      globeOpacities.add(fragment[3]);
      frames.add(Float32List.fromList(frame));
    });
    final recorder = PictureRecorder();
    Canvas(recorder);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }
}

void main() {
  test('only survey progress dims EDSM globes in both projections', () {
    const body = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      radiusKm: 6000,
      knownToEdsm: true,
    );
    final node = OrreryModel(
      SystemMap(name: 'Test', bodies: const [body]),
    ).primary!;
    const size = Size(800, 600);
    final view = OrbitCamera(
      galacticBounds: false,
      pose: (focus: orbitOrigin, azimuth: .1, elevation: .2, distance: 30000.0),
    ).view(size);
    final capture = _Capture();
    final renderer = OrreryRenderer(capture, () {}, null);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (final survey in [false, true, false]) {
      renderer.diagram(canvas, size, 2, [
        (
          body: body,
          center: const Offset(100, 300),
          radius: 80.0,
          dimmed: false,
          time: null,
        ),
      ], showSurveyProgress: survey);
      final scene = OrreryScene(
        view,
        'Test',
        {node: orbitOrigin},
        null,
        null,
        renderer: renderer,
        showSurveyProgress: survey,
      );
      renderer.render(canvas, scene, 1);
    }
    expect(capture.globeOpacities, [1, 1, .5, .5, 1, 1]);
    renderer.dispose();
    recorder.endRecording().dispose();
  });

  test(
    'ring uniforms span native GPU blocks across repeated frames',
    () async {
      // With 256-byte alignment, the globe, axis and first two rings leave
      // only 256 bytes for the third ring's 560-byte fragment uniform.
      final body = SystemBody(
        id: 1,
        name: 'Test 1',
        kind: BodyKind.planet,
        radiusKm: 6000,
        rings: [
          for (int i = 0; i < 3; i++)
            BodyRing(
              name: 'Ring $i',
              innerRadiusKm: 9000.0 + i * 1000,
              outerRadiusKm: 10000.0 + i * 1000,
            ),
        ],
      );
      final node = OrreryModel(
        SystemMap(name: 'Test', bodies: [body]),
      ).primary!;
      final camera = OrbitCamera(
        galacticBounds: false,
        pose: (
          focus: orbitOrigin,
          azimuth: .1,
          elevation: .5,
          distance: 45000.0,
        ),
      );
      addTearDown(camera.dispose);
      final renderer = await OrreryRenderer.create(() {}, aa: OrreryAA.none);
      addTearDown(renderer.dispose);
      final scene = OrreryScene(
        camera.view(const Size(192, 192)),
        'Test',
        {node: orbitOrigin},
        null,
        null,
        renderer: renderer,
      );
      for (int frame = 0; frame < 8; frame++) {
        final recorder = PictureRecorder();
        renderer.render(Canvas(recorder), scene, 1);
        recorder.endRecording().dispose();
      }
    },
    skip: ImageFilter.isShaderFilterSupported
        ? false
        : 'Requires --enable-impeller --enable-flutter-gpu',
  );

  test(
    'selected positions and saved bookmarks retain their GPU textures',
    () async {
      const body = SystemBody(
        id: 1,
        name: 'Test 1',
        kind: BodyKind.planet,
        landable: true,
        radiusKm: 6000,
      );
      final node = OrreryModel(
        SystemMap(name: 'Test', bodies: [body]),
      ).primary!;
      final capture = _Capture();
      final ready = Completer<void>();
      final renderer = OrreryRenderer(capture, ready.complete, null);
      addTearDown(renderer.dispose);
      final camera = OrbitCamera(
        galacticBounds: false,
        pose: (
          focus: orbitOrigin,
          azimuth: 0.0,
          elevation: 0.0,
          distance: 20000.0,
        ),
      );
      addTearDown(camera.dispose);
      final markers = [
        for (final saved in [false, true])
          FacilityMarker(
            pin: (
              spot: (body: body, latitude: 0.0, longitude: saved ? 15.0 : 0.0),
              color: saved ? const Color(0xff00ff00) : const Color(0xffffffff),
              name: 'Hill',
              focus: () {},
              saved: saved,
            ),
            selected: !saved,
            hovered: false,
            onTap: null,
            onHover: null,
          ),
      ];
      expect(renderer.prepare(markers), isFalse);
      await ready.future.timeout(const Duration(seconds: 5));
      final scene = OrreryScene(
        camera.view(const Size(800, 600)),
        'Test',
        {node: orbitOrigin},
        node,
        null,
        renderer: renderer,
        surfaceFacilities: {1: markers},
      );
      expect(scene.facilityMarkers, hasLength(2));
      final recorder = PictureRecorder();
      renderer.render(Canvas(recorder), scene, 1);
      recorder.endRecording().dispose();
      expect(capture.sprites, 2);
      expect(capture.frames, isNotEmpty);
    },
  );

  test(
    'selected rings and stellar belts use two anti-aliased orbit strokes',
    () {
      for (final belt in [false, true]) {
        final ring = BodyRing(
          name: 'Test ring',
          innerRadiusKm: 9000,
          outerRadiusKm: 12000,
          isBelt: belt,
        );
        final body = SystemBody(
          id: 1,
          name: 'Test 1',
          kind: belt ? BodyKind.star : BodyKind.planet,
          radiusKm: 6000,
          solarRadii: belt ? .008 : null,
          rings: [ring],
        );
        final node = OrreryModel(
          SystemMap(name: 'Test', bodies: [body]),
        ).primary!;
        final capture = _Capture();
        final renderer = OrreryRenderer(capture, () {}, null);
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        final view = OrbitCamera(
          galacticBounds: false,
          pose: (
            focus: orbitOrigin,
            azimuth: .1,
            elevation: .5,
            distance: 45000.0,
          ),
        ).view(const Size(800, 600));
        for (final selected in [false, true]) {
          capture.axes.clear();
          capture.tracks.clear();
          final scene = OrreryScene(
            view,
            'Test',
            {node: orbitOrigin},
            selected ? node : null,
            null,
            renderer: renderer,
            selectedRing: selected ? ring : null,
          );
          renderer.render(canvas, scene, 1);
          expect(capture.axes, hasLength(belt ? 0 : 1));
          if (!belt) {
            // At this inclination the pole has both height and depth.
            final axis = capture.axes.single;
            expect(axis[1].abs(), greaterThan(.1));
            expect(axis[2].abs(), greaterThan(.05));
            expect(axis[14], closeTo(-1, .0001));
          }
          expect(capture.tracks, hasLength(selected || belt ? 2 : 0));
          for (final stroke in capture.tracks) {
            expect(stroke[4], closeTo(selected ? 1.5 : 1.2, .001));
            expect(stroke[5], greaterThan(stroke[4]));
          }
        }
        renderer.dispose();
        recorder.endRecording().dispose();
      }
    },
  );

  test(
    'the camera preserves kilometre offsets even far from the system origin',
    () {
      const body = SystemBody(
        id: 1,
        name: 'Test 1',
        kind: BodyKind.planet,
        radiusKm: 6000,
      );
      final node = OrreryModel(
        SystemMap(name: 'Test', bodies: const [body]),
      ).primary!;
      const size = Size(800, 600);
      final capture = _Capture();
      final renderer = OrreryRenderer(capture, () {}, null);
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      for (final focus in const [orbitOrigin, (x: 1e13, y: -2e12, z: 3e13)]) {
        final view = OrbitCamera(
          galacticBounds: false,
          pose: (focus: focus, azimuth: .1, elevation: .2, distance: 30000.0),
        ).view(size);
        final scene = OrreryScene(
          view,
          'Test',
          {node: focus + (x: 10.0, y: 0.0, z: 0.0)},
          null,
          null,
          renderer: renderer,
        );
        renderer.render(canvas, scene, 1);
      }
      expect(capture.frames, hasLength(2));
      expect(capture.frames.last, capture.frames.first);
      expect(capture.frames.first[12], isNot(0));
      expect(capture.frames.first[23], isNegative);
      renderer.diagram(canvas, size, 2, [
        (
          body: body,
          center: const Offset(100, 300),
          radius: 80.0,
          dimmed: false,
          time: null,
        ),
      ]);
      final ortho = capture.frames.last;
      expect(ortho[23], isPositive);
      expect(ortho[12] * ortho[16] + ortho[18], closeTo(-.75, 1e-6));
      expect(ortho[13] * ortho[17] + ortho[19], closeTo(0, 1e-6));
      renderer.dispose();
      recorder.endRecording().dispose();
    },
  );
}
