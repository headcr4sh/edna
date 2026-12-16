import 'dart:math' as math;
import 'dart:ui' hide TextStyle;

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/painting.dart' show TextStyle;
import 'package:flutter_test/flutter_test.dart';

const _size = Size(800, 600);
const _planet = SystemBody(
  id: 1,
  name: 'Test 1',
  kind: BodyKind.planet,
  radiusKm: 6000,
);
const _star = SystemBody(
  id: 0,
  name: 'Test',
  kind: BodyKind.star,
  solarRadii: 1,
);

ViewProjection _view(double km) => OrbitCamera(
  galacticBounds: false,
  pose: (focus: orbitOrigin, azimuth: 0.0, elevation: 0.0, distance: km),
).view(_size);

void main() {
  test('the original symbols are the minimum, including unknown radii', () {
    const unknown = SystemBody(id: 2, name: 'Test 2', kind: BodyKind.planet);
    for (final body in [_planet, _star, unknown]) {
      final far = OrreryDisc.project(_view(1e10), orbitOrigin, body)!;
      final near = OrreryDisc.project(_view(1e9), orbitOrigin, body)!;
      expect(far.enlarged, isTrue);
      expect(far.radius, near.radius);
      expect(far.radius, greaterThan(3));
    }
    expect(
      OrreryDisc.project(_view(500), orbitOrigin, unknown)!.enlarged,
      isTrue,
    );
  });

  test('stars and planets use their measured radii at close range', () {
    for (final body in [_planet, _star]) {
      final km = body == _star ? 695700.0 : 6000.0;
      final view = _view(4 * km);
      final disc = OrreryDisc.project(view, orbitOrigin, body)!;
      expect(disc.enlarged, isFalse);
      expect(
        disc.radius,
        closeTo(300 * view.focalLength / math.sqrt(15), .001),
      );
      expect(OrreryDisc.project(_view(km / 2), orbitOrigin, body), isNull);
    }
  });

  testWidgets('grazing a star or planet never blurs the projected ellipse', (
    _,
  ) async {
    const companion = SystemBody(id: 2, name: 'Test B', kind: BodyKind.star);
    final model = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_planet, _star, companion]),
    );
    for (final body in [_star, _planet]) {
      // Reproduce a fast flyby where the limb crosses the centre of the
      // screen while the disc centre is millions of pixels off screen.
      final km = body.physicalRadiusKm!;
      final view = _view(km * 1.0001);
      final position = (x: km, y: 0.0, z: 0.0);
      final disc = OrreryDisc.project(view, position, body)!;
      expect(disc.outerRadius, greaterThan(1e6));
      final canvas = TestRecordingCanvas();
      final scene = OrreryScene(
        view,
        'Test',
        {
          if (body == _planet) ...{
            model.match(_star)!: (x: 1e8, y: 0.0, z: 0.0),
            model.match(companion)!: (x: 0.0, y: 1e8, z: 0.0),
          },
          model.match(body)!: position,
        },
        null,
        null,
        diagram: {
          body: (
            center: Offset.zero,
            radius: 10,
            brackets: const Size.square(28),
            scale: 1,
            labelTop: 16,
            label: body.name,
            labelStyle: const TextStyle(),
            dimmed: true,
          ),
        },
      );
      expect(scene.pick(view.center.translate(5, 0))?.node.body, body);
      scene.paint(canvas, _size);
      final calls = canvas.invocations.map((record) => record.invocation);
      final layers = calls.where((c) => c.memberName == #saveLayer);
      expect(layers.first.positionalArguments.first, isA<Rect>());
      for (final layer in layers) {
        if (layer.positionalArguments.first case final Rect bounds) {
          expect(bounds.intersect(Offset.zero & _size), bounds);
        }
      }
      final fills = calls
          .where((c) => c.memberName == #drawPath)
          .map((c) => c.positionalArguments.last as Paint)
          .where((p) => p.style == PaintingStyle.fill);
      expect(fills, isNotEmpty);
      expect(fills.every((p) => p.maskFilter == null), isTrue);
      expect(canvas.getSaveCount(), 0);
    }
  });

  testWidgets('selection brackets follow the moving disc at full opacity', (
    _,
  ) async {
    final model = OrreryModel(const SystemMap(name: 'Test', bodies: [_planet]));
    final node = model.match(_planet)!;
    final view = _view(1e8);
    final end = OrreryDisc.project(view, orbitOrigin, _planet)!;
    const start = (
      center: Offset(140, 180),
      radius: 20.0,
      brackets: Size(80, 56),
      scale: 2.0,
      labelTop: 32.0,
      label: '1',
      labelStyle: TextStyle(fontSize: 20),
      dimmed: false,
    );
    for (final t in [0.0, .5, 1.0]) {
      final canvas = TestRecordingCanvas();
      OrreryScene(
        view,
        'Test',
        {node: orbitOrigin},
        node,
        null,
        diagram: {_planet: start},
        progress: t,
      ).paint(canvas, _size);
      final calls = canvas.invocations.map((call) => call.invocation);
      final brackets = calls.lastWhere((c) => c.memberName == #drawPath);
      final path = brackets.positionalArguments.first as Path;
      final pen = brackets.positionalArguments.last as Paint;
      expect(path.computeMetrics().length, 4);
      expect(pen.color.toARGB32(), EdnaTheme.orange.toARGB32());
      final move = calls.lastWhere((c) => c.memberName == #translate);
      final offset = Offset(
        move.positionalArguments[0] as double,
        move.positionalArguments[1] as double,
      );
      final zoom = calls.lastWhere((c) => c.memberName == #scale);
      final scale = zoom.positionalArguments.first as double;
      final bounds = path.getBounds().inflate(pen.strokeWidth / 2);
      final center = offset + bounds.center * scale;
      expect(
        center,
        offsetMoreOrLessEquals(
          Offset.lerp(start.center, end.center, t)!,
          epsilon: .001,
        ),
      );
      if (t == 0) {
        expect(bounds.width * scale, closeTo(start.brackets.width, .001));
        expect(bounds.height * scale, closeTo(start.brackets.height, .001));
      }
    }
  });

  testWidgets('skip a stretched star whose halo misses the viewport', (
    _,
  ) async {
    final star = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_star]),
    ).primary!;
    final view = _view(800000);
    const position = (x: 10000000.0, y: 0.0, z: 0.0);
    final disc = OrreryDisc.project(view, position, _star)!;
    expect(disc.outerRadius, greaterThan(16000));
    final canvas = TestRecordingCanvas();
    OrreryScene(
      view,
      'Test',
      {star: position},
      null,
      null,
    ).paint(canvas, _size);
    for (final record in canvas.invocations) {
      final call = record.invocation;
      if (call.memberName == #drawPath) {
        expect(
          (call.positionalArguments.last as Paint).style,
          PaintingStyle.stroke,
        );
      }
    }
  });

  test(
    'contact on the viewing axis leaves no gap or overlap between limbs',
    () {
      final view = _view(36000);
      final left = OrreryDisc.project(view, (x: -6000, y: 0, z: 0), _planet)!;
      final right = OrreryDisc.project(view, (x: 6000, y: 0, z: 0), _planet)!;
      expect(left.center.dx + left.extentX, closeTo(400, .001));
      expect(right.center.dx - right.extentX, closeTo(400, .001));
      expect(
        right.distanceTo(const Offset(400, 300)),
        closeTo(right.radius, .001),
      );
      expect(
        right.distanceTo(const Offset(399, 300)),
        greaterThan(right.radius),
      );
    },
  );

  testWidgets(
    'close-ups use circular paths for the surface and air with four corner brackets',
    (_) async {
      const body = SystemBody(
        id: 13,
        name: 'Test A 9',
        kind: BodyKind.planet,
        radiusKm: 4309.3835,
        atmosphere: 'nitrogen',
      );
      final model = OrreryModel(const SystemMap(name: 'Test', bodies: [body]));
      final node = model.match(body)!;
      final view = _view(13700);
      final radius = OrreryDisc.project(view, orbitOrigin, body)!.radius;
      expect(radius, inInclusiveRange(230, 250));
      for (final selected in [true, false]) {
        final canvas = TestRecordingCanvas();
        OrreryScene(
          view,
          'Test',
          {node: orbitOrigin},
          selected ? node : null,
          selected ? null : _size.center(Offset.zero),
        ).paint(canvas, _size);

        // Software rendering doesn't reproduce the GPU artifact. Verify the
        // geometry passed to the renderer for all three layers.
        final calls = canvas.invocations.map((call) => call.invocation);
        expect(calls.where((call) => call.memberName == #drawCircle), isEmpty);
        final paths = calls
            .where((call) => call.memberName == #drawPath)
            .map((call) => call.positionalArguments.first as Path);
        final highlight = calls.lastWhere(
          (call) =>
              call.memberName == #drawPath &&
              (call.positionalArguments[1] as Paint).style ==
                  PaintingStyle.stroke,
        );
        final brackets = highlight.positionalArguments.first as Path;
        expect(brackets.computeMetrics().length, 4);
        expect(brackets.getBounds().width, greaterThan(2 * (radius + 7)));
        expect(
          (highlight.positionalArguments[1] as Paint).color.toARGB32(),
          selected ? EdnaTheme.orange.toARGB32() : 0xFFFFFFFF,
        );
        for (final r in [radius, radius + 7]) {
          final outline = paths.singleWhere(
            (p) => (p.getBounds().width - 2 * r).abs() < .01,
          );
          final bounds = outline.getBounds();
          expect(outline.contains(bounds.center), isTrue);
          expect(outline.contains(bounds.topLeft.translate(4, 4)), isFalse);
        }
      }
    },
  );

  testWidgets('overlapping labels stay to the right, nearest painted last', (
    _,
  ) async {
    const other = SystemBody(
      id: 2,
      name: 'Test 2',
      kind: BodyKind.planet,
      radiusKm: 6000,
    );
    final model = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_planet, other]),
    );
    final front = model.match(_planet)!;
    final back = model.match(other)!;
    final view = _view(1e8);
    const behind = (x: 400000.0, y: 0.0, z: 1e6);
    List<Offset> labels(bool overlap) {
      final canvas = TestRecordingCanvas();
      OrreryScene(
        view,
        'Test',
        {front: orbitOrigin, if (overlap) back: behind},
        null,
        null,
      ).paint(canvas, _size);
      return [
        for (final call in canvas.invocations)
          if (call.invocation.memberName == #drawParagraph)
            call.invocation.positionalArguments.last as Offset,
      ];
    }

    final single = labels(false).single;
    final overlapping = labels(true);
    expect(overlapping, hasLength(2));
    expect(overlapping.last, single);
    expect(single.dx, greaterThan(400));
    expect(
      overlapping.first.dx,
      greaterThan(view.project(behind, clipDepth: false)!.dx),
    );
    expect(overlapping.first.dy, single.dy);
  });

  test('a transiting planet is pickable in front of a selected star', () {
    final model = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_star, _planet]),
    );
    final planet = model.match(_planet)!;
    final star = model.match(_star)!;
    final scene = OrreryScene(
      _view(3000000),
      'Test',
      {star: orbitOrigin, planet: (x: 0, y: 0, z: -2500000)},
      star,
      null,
    );
    expect(scene.pick(const Offset(400, 300))?.node, same(planet));
    expect(scene.pick(const Offset(530, 300))?.node, same(star));
  });
}
