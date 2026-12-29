import 'dart:math' as math;
import 'dart:ui' hide TextStyle;

import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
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
  test(
    'orbital facilities lap the surface even on slow or retrograde worlds',
    () {
      final start = DateTime.utc(2026, 12, 28);
      for (final days in [null, 0.0, 100.0, -1.0]) {
        final body = SystemBody(
          id: 1,
          name: 'Test 1',
          kind: BodyKind.planet,
          rotationPeriodDays: days,
        );
        double relative(DateTime t) =>
            OrreryScene.facilityPhase(body, t) - rotationAngle(days, t);
        final quarter = start.add(const Duration(minutes: 22, seconds: 30));
        expect(
          relative(quarter) - relative(start),
          closeTo((days ?? 0) < 0 ? -math.pi / 2 : math.pi / 2, 1e-9),
        );
        expect(
          relative(start.add(const Duration(minutes: 90))),
          closeTo(relative(start), 1e-9),
        );
      }
    },
  );

  testWidgets('no coordinate grid on non-landable worlds', (_) async {
    final node = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_planet]),
    ).primary!;
    final pointer = ValueNotifier<Offset?>(_size.center(Offset.zero));
    addTearDown(pointer.dispose);
    final scene = OrreryScene(
      _view(24000),
      'Test',
      {node: orbitOrigin},
      null,
      pointer.value,
    );
    expect(scene.hovered?.node, node);
    expect(scene.coordinates(pointer), isNull);
  });

  testWidgets('the grid snaps to the settlement across its hit area', (
    _,
  ) async {
    const body = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      radiusKm: 6000,
      landable: true,
    );
    final node = OrreryModel(
      const SystemMap(name: 'Test', bodies: [body]),
    ).primary!;
    final view = _view(24000);
    final eye = view.frustum.eye;
    final axes = node.equator;
    final now = DateTime.utc(2026, 12, 24);
    final lon =
        math.atan2(eye.dot(axes.p), -eye.dot(axes.q)) -
        rotationAngle(null, now);
    var marker = FacilityMarker(
      station: SystemStation.fromJson({
        'name': 'Dock',
        'market_id': 17,
        'parent_body_id': 1,
        'latitude': 5,
        'longitude': lon * 180 / math.pi,
      }),
      onTap: null,
      onHover: null,
      selected: false,
      hovered: false,
    );
    OrreryScene makeScene(Offset? cursor) => OrreryScene(
      view,
      'Test',
      {node: orbitOrigin},
      null,
      cursor,
      time: now,
      surfaceFacilities: {
        1: [marker],
      },
    );
    final center = makeScene(null).facilityMarkers.single.rect.center;
    final pointer = ValueNotifier<Offset?>(center + const Offset(5, 3));
    addTearDown(pointer.dispose);
    final scene = makeScene(pointer.value);
    expect(scene.hovered, isNull);
    final painter = scene.coordinates(pointer)!;
    List<Rect> draw() {
      final canvas = TestRecordingCanvas();
      painter.paint(canvas, _size);
      expect(
        canvas.invocations.where(
          (call) => call.invocation.memberName == #drawParagraph,
        ),
        hasLength(5),
      );
      return [
        for (final call in canvas.invocations)
          if (call.invocation.memberName == #drawPath)
            (call.invocation.positionalArguments.first as Path).getBounds(),
      ];
    }

    final first = draw();
    expect(first, hasLength(4));
    pointer.value = center - const Offset(3, 5);
    expect(draw(), first);

    // Construction and completed settlement must project to the same spot.
    marker = FacilityMarker(
      site: ConstructionDepot(
        marketId: 18,
        updated: now,
        station: 'Planetary Construction Site: Dock',
        plan: const FacilityData(parentId: 1),
        position: (body: 1, latitude: 5, longitude: lon * 180 / math.pi),
      ),
      onTap: null,
      onHover: null,
      selected: false,
      hovered: false,
    );
    final construction = makeScene(pointer.value);
    expect(construction.facilityMarkers.single.rect.center, center);
    final canvas = TestRecordingCanvas();
    construction.coordinates(pointer)!.paint(canvas, _size);
    expect(
      canvas.invocations.where(
        (call) => call.invocation.memberName == #drawParagraph,
      ),
      hasLength(5),
    );
  });

  testWidgets('hover coordinates follow the rotating tilted globe', (_) async {
    const body = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      radiusKm: 6000,
      rotationPeriodDays: 1,
      axialTilt: 24,
      landable: true,
    );
    final node = OrreryModel(
      const SystemMap(name: 'Test', bodies: [body]),
    ).primary!;
    final view = _view(24000);
    final clock = ValueNotifier(DateTime.utc(2026, 12, 24));
    addTearDown(clock.dispose);
    final eye = view.frustum.eye;
    final axes = node.equator;
    final lat = math.asin(eye.dot(axes.normal) / 24000) + .2;
    final lon = math.atan2(eye.dot(axes.p), -eye.dot(axes.q)) + .25;
    final pt = view.project(axes.surfaceNormal(lat, lon) * 6000)!;
    final scene = OrreryScene(
      view,
      'Test',
      {node: orbitOrigin},
      null,
      pt,
      time: clock.value,
      surfaceClock: clock,
    );
    for (final hour in [0, 6]) {
      clock.value = DateTime.utc(2026, 12, 24, hour);
      final hit = scene.surfaceCoordinates(node, pt)!;
      expect(hit.latitude, closeTo(lat, 1e-8));
      expect(
        hit.longitude,
        closeTo(
          (lon - rotationAngle(1, clock.value) + math.pi) % (2 * math.pi) -
              math.pi,
          1e-8,
        ),
      );
    }
    expect(scene.surfaceCoordinates(node, Offset.zero), isNull);
    final pointer = ValueNotifier<Offset?>(pt);
    addTearDown(pointer.dispose);
    final painter = scene.coordinates(pointer)!;
    final canvas = TestRecordingCanvas();
    painter.paint(canvas, _size);
    final lines = canvas.invocations
        .where((call) => call.invocation.memberName == #drawPath)
        .map((call) => call.invocation.positionalArguments.first as Path);
    expect(lines, hasLength(4)); // two curves, each with a dark outline
    for (final line in lines) {
      expect(line.getBounds().inflate(1).contains(pt), isTrue);
    }
    expect(
      canvas.invocations.where(
        (call) => call.invocation.memberName == #drawParagraph,
      ),
      hasLength(4),
    );
  });

  testWidgets('a hidden orbital target never puts its pin on the planet', (
    _,
  ) async {
    final node = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_planet]),
    ).primary!;
    final stations = [
      for (var i = 1; i <= 8; i++)
        FacilityMarker(
          station: SystemStation.fromJson({
            'name': 'Dock $i',
            'market_id': i,
            'parent_body_id': 1,
          }),
          onTap: null,
          onHover: null,
          selected: false,
          hovered: false,
        ),
    ];
    OrreryScene scene(int id, {int? source}) => OrreryScene(
      _view(30000),
      'Test',
      {node: orbitOrigin},
      null,
      null,
      facilities: {1: stations},
      tradeLinks: [
        if (source != null)
          (
            source: stations[source - 1].station!,
            target: stations[id - 1].station!,
            economy: 'tourism',
            tier: 2,
          ),
      ],
      markers: BodyMarkers(destination: _planet, facilityId: id),
    );
    final visible = scene(1).facilityMarkers.toList();
    final hidden = stations.firstWhere(
      (m) => !visible.any((slot) => slot.marker == m),
    );
    List<Offset> pins(int id) {
      final canvas = TestRecordingCanvas();
      scene(id).paint(canvas, _size);
      return [
        for (final record in canvas.invocations)
          if (record.invocation.memberName == #translate)
            Offset(
                  record.invocation.positionalArguments[0] as double,
                  record.invocation.positionalArguments[1] as double,
                ) +
                const Offset(0, 5),
      ];
    }

    final linked = scene(
      visible.first.marker.marketId,
      source: hidden.marketId,
    );
    final arc = linked.tradeCurves.single;
    final radius = _planet.radiusKm! * OrreryScene.facilityOrbitFactor;
    double distance(double t) => math.sqrt(arc.at(t).dot(arc.at(t)));
    expect(distance(0), closeTo(radius, .001));
    expect(distance(1), closeTo(radius, .001));
    expect(distance(.5), greaterThan(radius * 1.1));
    expect(arc.sweep.abs(), lessThanOrEqualTo(math.pi + .00001));
    expect(linked.view.project(arc.at(1)), visible.first.rect.center);
    expect(pins(hidden.marketId), isNot(contains(_size.center(Offset.zero))));
    expect(
      pins(visible.first.marker.marketId),
      contains(visible.first.rect.center),
    );
  });

  test(
    'a cross-planet link rounds both hosts even with a destination outside the viewport',
    () {
      const other = SystemBody(
        id: 2,
        name: 'Test 2',
        kind: BodyKind.planet,
        radiusKm: 6000,
      );
      final nodes = OrreryModel(
        const SystemMap(name: 'Test', bodies: [_planet, other]),
      ).bodies;
      FacilityMarker marker(int id, {int? parent}) => FacilityMarker(
        station: SystemStation.fromJson({
          'name': 'Dock $id',
          'market_id': id,
          'parent_body_id': parent ?? id,
        }),
        onTap: null,
        onHover: null,
        selected: false,
        hovered: false,
      );
      final a = marker(1), b = marker(2);
      const destination = (x: -120000.0, y: 0.0, z: 0.0);
      final scene = OrreryScene(
        _view(30000),
        'Test',
        {nodes.first: orbitOrigin, nodes.last: destination},
        null,
        null,
        facilities: {
          1: [a],
          2: [marker(0, parent: 2), b],
        },
        tradeLinks: [
          (source: a.station!, target: b.station!, economy: 'tourism', tier: 2),
        ],
      );
      expect(scene.tradeCurves, hasLength(3));
      final departure = scene.tradeCurves.first;
      final crossing = scene.tradeCurves[1];
      final arrival = scene.tradeCurves.last;
      expect(departure.phaseAt(0), 0);
      expect(departure.phaseAt(1), closeTo(crossing.phaseAt(0), 1e-10));
      expect(crossing.phaseAt(1), closeTo(arrival.phaseAt(0), 1e-10));
      expect(arrival.phaseAt(1), closeTo(1, 1e-10));
      final control = crossing.origin + crossing.x * .5;
      final midpoint = (departure.at(0) + arrival.at(1)) * .5;
      final bend = control - midpoint;
      expect(bend.dot(bend), lessThan(.000001));
      expect(departure.sweep, isPositive);
      expect(arrival.sweep, isNegative);
      expect(crossing.at(0), departure.at(1));
      final gap = crossing.at(1) - arrival.at(0);
      expect(gap.dot(gap), lessThan(.000001));
      for (final curve in scene.tradeCurves) {
        expect(curve.strong, isFalse);
        for (var i = 0; i <= 100; i++) {
          for (final host in [orbitOrigin, destination]) {
            final v = curve.at(i / 100) - host;
            expect(math.sqrt(v.dot(v)), greaterThan(6000));
          }
        }
      }
    },
  );

  testWidgets(
    'a station moves and scales even while orbital lines are hidden',
    (_) async {
      final node = OrreryModel(
        const SystemMap(name: 'Test', bodies: [_planet]),
      ).primary!;
      final station = FacilityMarker(
        station: SystemStation.fromJson({
          'name': 'Dock',
          'market_id': 17,
          'parent_body_id': 1,
        }),
        onTap: null,
        onHover: null,
        selected: false,
        hovered: false,
      );
      const start = Rect.fromLTWH(550, 80, 28, 28);
      OrreryScene scene(double t, double distance) => OrreryScene(
        _view(distance),
        'Test',
        {node: orbitOrigin},
        null,
        null,
        facilities: {
          1: [station],
        },
        diagramStations: t == 1 ? const {} : const {17: start},
        progress: t,
        orbitOpacity: t == 1 ? 1 : 0,
      );
      final end = scene(1, 30000).facilityMarkers.single.rect;
      for (final t in [0.0, .25, .5, .75]) {
        final flight = scene(t, 30000);
        expect(flight.movingStations, {17});
        final slot = flight.facilityMarkers.single;
        expect(slot.rect, Rect.lerp(start, end, t));
        expect(slot.opacity, 1);
      }
      final distant = scene(.5, 1e8).facilityMarkers.single;
      expect(distant.rect.width, 14);
      expect(distant.opacity, .5);
      expect(scene(1, 1e8).facilityMarkers, isEmpty);
    },
  );

  test('a pointer ray reaches only the exposed part of a far billboard', () {
    final view = _view(30000);
    final node = OrreryModel(
      SystemMap(name: 'Test', bodies: const [_planet]),
    ).primary!;
    final scene = OrreryScene(view, 'Test', {node: orbitOrigin}, null, null);
    final disc = OrreryDisc.project(view, orbitOrigin, _planet)!;
    final limb = disc.center.translate(disc.radius, 0);
    expect(scene.visibleTo(limb.translate(-1, 0), 40000), isFalse);
    expect(scene.visibleTo(limb.translate(1, 0), 40000), isTrue);
    expect(scene.visibleTo(disc.center, 20000), isTrue);
    expect(scene.visibleTo(disc.center, 40000), isFalse);
  });

  test('a tilted world carries its markers around its own polar axis', () {
    final axes = OrbitAxes.reference.tilt(38);
    final epoch = DateTime.utc(1600, 12, 18, 0, 23, 38);
    final turn = rotationAngle(1, epoch);
    expect(axes.surfaceNormal(0, turn).dot(axes.p), closeTo(1, 1e-10));
    expect(
      axes.surfaceNormal(0, turn + math.pi / 2).dot(axes.q),
      closeTo(1, 1e-10),
    );
    expect(
      axes.surfaceNormal(math.pi / 2, turn).dot(axes.normal),
      closeTo(1, 1e-10),
    );
    expect(
      axes.surfaceNormal(-math.pi / 6, turn).dot(axes.normal),
      closeTo(-.5, 1e-10),
    );
  });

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
            labelOffset: const Offset(0, 16),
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
      labelOffset: Offset(0, 32),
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
      final beforeBrackets = calls.takeWhile((call) => call != brackets);
      final move = beforeBrackets.lastWhere((c) => c.memberName == #translate);
      final offset = Offset(
        move.positionalArguments[0] as double,
        move.positionalArguments[1] as double,
      );
      final zoom = beforeBrackets.lastWhere((c) => c.memberName == #scale);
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
    (tester) async {
      await tester.runAsync(() async {
        atmosphereProgram.value = await FragmentProgram.fromAsset(
          'assets/atmosphere.frag',
        );
      });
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
        for (final r in [radius, radius + BodyGlyph.hazeExtent(radius)]) {
          final outline = paths.singleWhere(
            (p) => (p.getBounds().width - 2 * r).abs() < .01,
          );
          final bounds = outline.getBounds();
          expect(outline.contains(bounds.center), r == radius);
          expect(outline.contains(bounds.centerRight.translate(-1, 0)), isTrue);
          expect(outline.contains(bounds.topLeft.translate(4, 4)), isFalse);
        }
      }
    },
  );

  testWidgets('orrery labels shrink continuously below the normal font size', (
    _,
  ) async {
    final node = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_planet]),
    ).primary!;
    for (final diameter in [13.9, 14.1]) {
      final focal = _size.height * _view(30000).focalLength / 2;
      final view = _view(
        6000 * math.sqrt(1 + math.pow(2 * focal / diameter, 2)),
      );
      final canvas = TestRecordingCanvas();
      OrreryScene(
        view,
        'Test',
        {node: orbitOrigin},
        null,
        null,
      ).paint(canvas, _size);
      final calls = canvas.invocations.map((call) => call.invocation);
      expect(
        calls.where((call) => call.memberName == #drawParagraph),
        hasLength(1),
      );
      final scales = calls.where((call) => call.memberName == #scale);
      if (diameter < EdnaTheme.fontBody) {
        expect(
          scales.last.positionalArguments.first,
          closeTo(diameter / EdnaTheme.fontBody, .0001),
        );
      }
      expect(canvas.getSaveCount(), 0);
    }
  });

  testWidgets('a nearer planet hides all or part of a selected label', (
    _,
  ) async {
    const moon = SystemBody(
      id: 2,
      name: 'Test Moon',
      kind: BodyKind.planet,
      radiusKm: 900,
    );
    final model = OrreryModel(
      const SystemMap(name: 'Test', bodies: [_planet, moon]),
    );
    final front = model.match(_planet)!;
    final back = model.match(moon)!;
    final view = _view(30000);
    final limb = OrreryDisc.project(view, orbitOrigin, _planet)!;
    final right = limb.center.dx + limb.radius;
    List<Invocation> paint(double x) {
      final canvas = TestRecordingCanvas();
      OrreryScene(
        view,
        'Test',
        {front: orbitOrigin, back: (x: x, y: 0.0, z: 30000.0)},
        back,
        null,
      ).paint(canvas, _size);
      expect(canvas.getSaveCount(), 0);
      return canvas.invocations.map((call) => call.invocation).toList();
    }

    final hidden = paint(-6000);
    expect(hidden.where((c) => c.memberName == #drawParagraph), hasLength(1));
    final partial = paint(9000);
    expect(partial.where((c) => c.memberName == #drawParagraph), hasLength(2));
    final mask =
        partial
                .lastWhere((c) => c.memberName == #clipPath)
                .positionalArguments
                .first
            as Path;
    expect(mask.contains(Offset(right - 5, limb.center.dy)), isFalse);
    expect(mask.contains(Offset(right + 5, limb.center.dy)), isTrue);
  });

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
    final view = _view(300000);
    const behind = (x: 1200.0, y: 0.0, z: 3000.0);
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
