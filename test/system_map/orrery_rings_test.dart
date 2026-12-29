import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_light.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_rings.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = Size(800, 600);
const _rings = [
  BodyRing(
    name: 'C Ring',
    type: 'Metallic',
    innerRadiusKm: 28000,
    outerRadiusKm: 36000,
  ),
  BodyRing(
    name: 'A Ring',
    type: 'Icy',
    innerRadiusKm: 11000,
    outerRadiusKm: 15000,
  ),
  BodyRing(
    name: 'B Ring',
    type: 'Rocky',
    innerRadiusKm: 19000,
    outerRadiusKm: 22000,
  ),
  BodyRing(
    name: 'Belt',
    isBelt: true,
    innerRadiusKm: 23000,
    outerRadiusKm: 26000,
  ),
];

OrreryNode _planet([List<BodyRing> rings = _rings]) {
  final body = SystemBody(
    id: 1,
    name: 'Test 1',
    kind: BodyKind.planet,
    radiusKm: 6000,
    rings: rings,
  );
  return OrreryModel(SystemMap(name: 'Test', bodies: [body])).primary!;
}

typedef _Pixel = ({int r, int g, int b});

Future<_Pixel Function(OrbitPoint)> _render(
  WidgetTester tester, {
  required double distance,
  required double elevation,
  OrbitPoint focus = orbitOrigin,
  List<BodyRing> rings = _rings,
  List<OrbitPoint> stars = const [],
  OrreryNode? host,
}) async {
  final node = host ?? _planet(rings);
  final camera = OrbitCamera(
    galacticBounds: false,
    pose: (focus: focus, azimuth: 0, elevation: elevation, distance: distance),
  );
  addTearDown(camera.dispose);
  final view = camera.view(_size);
  final positions = {node: orbitOrigin};
  for (final (i, position) in stars.indexed) {
    final star = SystemBody(id: i + 2, name: 'Sun $i', kind: BodyKind.star);
    final source = OrreryModel(
      SystemMap(name: 'Test', bodies: [star]),
    ).primary!;
    positions[source] = position;
  }
  final scene = OrreryScene(view, 'Test', positions, null, null);
  final pixels = (await tester.runAsync(() async {
    final recorder = PictureRecorder();
    scene.paint(Canvas(recorder), _size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      _size.width.toInt(),
      _size.height.toInt(),
    );
    final bytes = await image.toByteData();
    image.dispose();
    picture.dispose();
    return bytes;
  }))!;
  return (OrbitPoint point) {
    final p = view.project(point, clipDepth: false)!;
    final i = 4 * (p.dy.floor() * _size.width.toInt() + p.dx.floor());
    return (
      r: pixels.getUint8(i),
      g: pixels.getUint8(i + 1),
      b: pixels.getUint8(i + 2),
    );
  };
}

void main() {
  testWidgets('only the near polar axis appears over the disc', (tester) async {
    for (final sign in [-1.0, 1.0]) {
      final pixel = await _render(
        tester,
        distance: 30000,
        elevation: sign * 1.2,
        rings: const [],
      );
      // Both tips project inside the disc. Only the segment beyond the
      // visible pole should be blue, leaving the interior unobstructed.
      int blue(double y) {
        final c = pixel((x: 0, y: sign * y, z: 0));
        return c.b - c.r;
      }

      expect(blue(7300), greaterThan(60));
      expect(blue(3500), lessThan(40));
      expect(blue(-7300), lessThan(40));
    }
  });

  testWidgets('a stellar belt is a pickable wireframe at the measured radii', (
    tester,
  ) async {
    const belt = BodyRing(
      name: 'Test C A Belt',
      isBelt: true,
      innerRadiusKm: 578020,
      outerRadiusKm: 1740100,
    );
    final host = OrreryModel(
      SystemMap(
        name: 'Test',
        bodies: const [
          SystemBody(
            id: 4,
            name: 'Test C',
            kind: BodyKind.star,
            radiusKm: 383896,
            rings: [belt],
          ),
        ],
      ),
    ).primary!;
    const distance = 5100000.0, elevation = math.pi / 2;
    final camera = OrbitCamera(
      galacticBounds: false,
      pose: (
        focus: orbitOrigin,
        azimuth: 0,
        elevation: elevation,
        distance: distance,
      ),
    );
    addTearDown(camera.dispose);
    final view = camera.view(_size);
    final scene = OrreryScene(view, 'Test', {host: orbitOrigin}, null, null);
    OrreryHit? at(double km) =>
        scene.pick(view.project((x: -km, y: 0, z: 0), clipDepth: false)!);
    expect(at(575000), isNull);
    expect(at(580000)?.ring, belt);
    expect(at(1740000)?.ring, belt);
    expect(at(1741000), isNull);

    final behind = _planet(const []);
    const position = (x: -1200000.0, y: -100000.0, z: 0.0);
    final overlapped = OrreryScene(
      view,
      'Test',
      {host: orbitOrigin, behind: position},
      null,
      null,
    );
    final point = view.project(position, clipDepth: false)!;
    expect(scene.pick(point)?.ring, belt);
    expect(overlapped.pick(point)?.node, behind);

    final pixel = await _render(
      tester,
      distance: distance,
      elevation: elevation,
      host: host,
    );
    final spoke = pixel((x: -1300000, y: 0, z: 0));
    final between = pixel((x: -1300000, y: 0, z: 100000));
    expect(spoke.r, greaterThan(spoke.b + 20));
    expect(spoke.r, greaterThan(between.r + 20));
    expect(between.r, lessThan(35));
  });

  testWidgets('ring shadows stay viewport-sized when crossing the eye plane', (
    _,
  ) async {
    final node = _planet();
    final camera = OrbitCamera(
      galacticBounds: false,
      pose: (
        focus: (x: 0, y: 0, z: 32000),
        azimuth: 0,
        elevation: .28,
        distance: 7000,
      ),
    );
    addTearDown(camera.dispose);
    final view = camera.view(_size);
    const stars = [(x: 0.0, y: 0.0, z: -1e6), (x: 1e5, y: 0.0, z: -1e6)];
    final canvas = TestRecordingCanvas();
    OrreryRings(
      node,
      view,
      orbitOrigin,
      null,
      1,
      null,
      light: OrreryLight.at(node.body, orbitOrigin, stars, view, 1),
    ).paint(canvas, front: false);
    var layers = 0;
    var projected = false;
    for (final call in canvas.invocations.map((record) => record.invocation)) {
      if (call.memberName == #transform) projected = true;
      if (call.memberName == #restore) projected = false;
      if (call.memberName != #saveLayer) continue;
      expect(projected, isFalse);
      final rect = call.positionalArguments.first as Rect;
      expect(rect.isEmpty, isFalse);
      expect(rect.intersect(Offset.zero & _size), rect);
      layers++;
    }
    expect(layers, 2);
    expect(canvas.getSaveCount(), 0);
  });

  test('only visible ring material intercepts a click', () {
    final node = _planet();
    OrreryHit? Function(double, double) picker(
      double distance,
      double tilt, {
      OrbitPoint focus = orbitOrigin,
    }) {
      final camera = OrbitCamera(
        galacticBounds: false,
        pose: (focus: focus, azimuth: 0, elevation: tilt, distance: distance),
      );
      addTearDown(camera.dispose);
      final view = camera.view(_size);
      final scene = OrreryScene(view, 'Test', {node: orbitOrigin}, null, null);
      return (x, z) =>
          scene.pick(view.project((x: x, y: 0.0, z: z), clipDepth: false)!);
    }

    final top = picker(100000, math.pi / 2);
    expect(top(-13000, 0)?.ring?.name, 'A Ring');
    expect(top(0, 20500)?.ring?.name, 'B Ring');
    expect(top(32000, 0)?.ring?.name, 'C Ring');
    expect(top(17000, 0), isNull);
    expect(top(24500, 0)?.ring?.isBelt, isTrue);
    expect(top(27000, 0), isNull);
    for (final tilt in [.12, -.12]) {
      final side = picker(30000, tilt);
      expect(side(0, -13000)?.ring?.name, 'A Ring');
      expect(side(0, 13000), (node: node, orbit: false, ring: null));
    }
    // The planet is behind the camera when looking across the outer ring.
    final inside = picker(7000, .28, focus: (x: 0, y: 0, z: 32000));
    expect(inside(0, 32000)?.ring?.name, 'C Ring');
  });

  testWidgets('each off-screen sun lights its own hemisphere and ring sector', (
    tester,
  ) async {
    await tester.runAsync(() async {
      terminatorProgram.value = await FragmentProgram.fromAsset(
        'assets/terminator.frag',
      );
    });
    const east = (x: 1000000.0, y: 0.0, z: 0.0);
    const south = (x: 0.0, y: 0.0, z: 1000000.0);
    Future<_Pixel Function(OrbitPoint)> litBy(List<OrbitPoint> stars) =>
        _render(tester, distance: 100000, elevation: math.pi / 2, stars: stars);
    final original = await litBy([]);
    final fromEast = await litBy([east]);
    final fromSouth = await litBy([south]);
    final both = await litBy([east, south]);
    for (final point in const [
      (x: -2500.0, y: 0.0, z: 2500.0), // surface
      (x: -13000.0, y: 0.0, z: 0.0), // icy ring
    ]) {
      final day = fromSouth(point);
      final night = fromEast(point);
      // Compositing the translucent ring on a layer can round by one step.
      final unshaded = original(point);
      expect(day.r, closeTo(unshaded.r, 1));
      expect(day.g, closeTo(unshaded.g, 1));
      expect(day.b, closeTo(unshaded.b, 1));
      expect(day.r, greaterThan(night.r + 40));
      expect(both(point).r, closeTo((day.r + night.r) / 2, 3));
    }
    const dark = (x: -2500.0, y: 0.0, z: -2500.0);
    const bright = (x: 2500.0, y: 0.0, z: 2500.0);
    const gap = (x: -27000.0, y: 0.0, z: 0.0);
    final night = both(dark);
    final day = original(dark);
    expect(night.r, closeTo(day.r * .3, 2));
    expect(night.g, closeTo(day.g * .3, 2));
    expect(night.b, closeTo(day.b * .3, 2));
    expect(both(bright), original(bright));
    expect(both(gap), original(gap));
  });

  testWidgets(
    'overlapping shadows preserve ring opacity and reach full night',
    (tester) async {
      const star = (x: 1000000.0, y: 0.0, z: 0.0);
      const shade = (x: -13000.0, y: 0.0, z: 0.0);
      final single = await _render(
        tester,
        distance: 100000,
        elevation: math.pi / 2,
        stars: [star],
      );
      final pair = await _render(
        tester,
        distance: 100000,
        elevation: math.pi / 2,
        stars: [star, star * 2],
      );
      expect(pair(shade).r, closeTo(single(shade).r, 2));
      expect(pair(shade).b, closeTo(single(shade).b, 2));
    },
  );

  testWidgets('ring geometry excludes the corners, inner hole and gaps', (
    _,
  ) async {
    // Software rasterisation can hide residual GPU colour in transparent
    // gradient stops. Check the actual area submitted to the renderer.
    final node = _planet();
    final camera = OrbitCamera(
      galacticBounds: false,
      pose: (
        focus: orbitOrigin,
        azimuth: 0,
        elevation: math.pi / 2,
        distance: 100000,
      ),
    );
    addTearDown(camera.dispose);
    final view = camera.view(_size);
    final disc = OrreryDisc.project(view, orbitOrigin, node.body)!;
    final canvas = TestRecordingCanvas();
    OrreryRings(
      node,
      view,
      orbitOrigin,
      disc,
      1,
      null,
    ).paint(canvas, front: false);
    final paths = canvas.invocations
        .map((call) => call.invocation)
        .where(
          (call) =>
              call.memberName == #drawPath &&
              (call.positionalArguments.last as Paint).style ==
                  PaintingStyle.fill,
        )
        .map((call) => call.positionalArguments.first as Path);
    final scale = _size.height * view.focalLength / (2 * view.distance);
    int coverage(double x, double y) =>
        paths.where((p) => p.contains(Offset(x, y) * scale)).length;
    expect(coverage(30000, 30000), 0);
    expect(coverage(0, 0), 0);
    expect(coverage(24500, 0), 1);
    expect(coverage(27000, 0), 0);
    expect(coverage(32000, 0), 1);
  });

  testWidgets('measured bands, gaps and material colours follow the zoom', (
    tester,
  ) async {
    for (final distance in [100000.0, 170000.0]) {
      final pixel = await _render(
        tester,
        distance: distance,
        elevation: math.pi / 2,
      );
      _Pixel at(double km) => pixel((x: -km, y: 0, z: 0));
      for (final km in [9500.0, 16400.0, 27000.0, 37600.0]) {
        expect(at(km).r, lessThan(35), reason: 'gap at $km km');
      }
      expect(at(13000).b, greaterThan(140));
      expect(at(13000).b, greaterThan(at(13000).r));
      expect(at(20000).r, greaterThan(at(20000).b + 30));
      expect(at(32000).b, greaterThan(85));
      expect(at(32000).b, lessThan(at(13000).b));
    }
  });

  testWidgets('the planet hides only the far side even inside the outer ring', (
    tester,
  ) async {
    for (final tilt in [.12, -.12]) {
      final bare = await _render(
        tester,
        distance: 30000,
        elevation: tilt,
        rings: const [],
      );
      final ringed = await _render(tester, distance: 30000, elevation: tilt);
      const front = (x: 0.0, y: 0.0, z: -13000.0);
      const back = (x: 0.0, y: 0.0, z: 13000.0);
      expect(ringed(back), bare(back));
      expect(ringed(front).b, greaterThan(bare(front).b + 60));
    }
  });

  testWidgets('the outer ring stays visible when the planet leaves the frame', (
    tester,
  ) async {
    const focus = (x: -32000.0, y: 0.0, z: 0.0);
    final pixel = await _render(
      tester,
      distance: 30000,
      elevation: math.pi / 2,
      focus: focus,
    );
    expect(pixel(focus).b, greaterThan(85));
  });

  testWidgets('looking out from a gap with the planet behind the camera', (
    tester,
  ) async {
    const focus = (x: 0.0, y: 0.0, z: 32000.0);
    final pixel = await _render(
      tester,
      distance: 7000,
      elevation: .28,
      focus: focus,
    );
    expect(pixel(focus).b, greaterThan(85));
  });
}
