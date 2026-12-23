import 'dart:typed_data';
import 'dart:ui';

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:flutter/widgets.dart' show Matrix4, MatrixUtils;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(800, 600);
  const a = GalaxySystem(name: 'A', address: 1, x: 0, y: 0, z: 0);
  const b = GalaxySystem(name: 'A', address: 2, x: 0.25, y: 0, z: 0);
  final carrier = MapMarker(a)
    ..places.add((
      layer: MapLayer.carrier,
      title: 'Carrier',
      system: a.name,
      star: a,
      gecId: null,
      departure: null,
      screenshots: null,
    ));

  GalaxyAnnotations annotations(
    final ViewProjection view, {
    final List<GalaxySystem> stars = const [],
    final GalaxySystem? selected,
    final Offset? pointer,
    final NavRoute route = const NavRoute(),
    final List<GalaxySystem?> history = const [],
    final List<({GalaxySystem star, Color color})> bookmarks = const [],
    final Map<String, MapMarker> markers = const {},
  }) {
    final cache = GalaxyAnnotationCache();
    addTearDown(cache.dispose);
    return GalaxyAnnotations(
      cache: cache,
      view: view,
      grid: GalaxyGrid(view),
      stars: stars,
      selected: selected,
      pointer: pointer,
      route: route,
      history: history,
      bookmarks: bookmarks,
      markers: markers,
    );
  }

  testWidgets(
    'jump arrows pulse in place while waiting and move only with the ship',
    (_) async {
      final camera = OrbitCamera(
        pose: (focus: a.position, azimuth: 0, elevation: 0, distance: 24),
      );
      addTearDown(camera.dispose);
      var view = camera.view(size);
      const target = GalaxySystem(name: 'Target', x: 36, y: 0, z: 48);
      final jump = GalaxyJump(a, target, Duration.zero);
      addTearDown(jump.dispose);
      List<Rect> arrows({double? opacity}) {
        final canvas = TestRecordingCanvas();
        GalaxyJumpLine(view, jump).paint(canvas, size);
        final draw = canvas.invocations
            .singleWhere((call) => call.invocation.memberName == #drawPath)
            .invocation;
        final path = draw.positionalArguments.first as Path;
        final paint = draw.positionalArguments.last as Paint;
        expect(paint.style, PaintingStyle.fill);
        if (opacity != null) expect(paint.color.a, closeTo(opacity, .005));
        final bounds = [
          for (final triangle in path.computeMetrics())
            triangle.extractPath(0, triangle.length).getBounds(),
        ];
        // A triangle pointing right is wide at the left and narrow at the tip.
        final corner = bounds.first.topLeft;
        expect(path.contains(corner + const Offset(1, 1)), isTrue);
        expect(path.contains(corner + const Offset(6.5, 1)), isFalse);
        return bounds;
      }

      final initial = arrows(opacity: 1);
      jump.value = const Duration(milliseconds: 500);
      expect(arrows(opacity: .4), initial);
      jump.value = const Duration(seconds: 1);
      expect(arrows(opacity: 1), initial);
      jump.value = const Duration(milliseconds: 4750);
      expect(arrows(opacity: .7), initial);
      jump.value = const Duration(seconds: 5);
      expect(arrows(opacity: 1), initial);
      expect(initial.first.size, const Size(7.5, 7.5));
      expect(initial[1].left - initial[0].right, 2.5);

      // The changing depth makes a fraction of the screen segment inaccurate.
      for (final ms in [5050, 5500, 9000, 11000]) {
        jump.value = Duration(milliseconds: ms);
        final moved =
            view.project(jump.position)!.dx - view.project(a.position)!.dx;
        expect(
          arrows(opacity: 1).first.left - initial.first.left,
          closeTo(moved % 10, .001),
        );
      }

      // Track an arrow near the centre as the origin passes behind the camera.
      camera.centerOn(systemFocus(jump.position), animate: false, follow: true);
      view = camera.view(size);
      Rect nearShip() =>
          arrows().firstWhere((r) => r.left > size.width / 2 + 15);
      final tracked = nearShip();
      expect(view.depth(a.position), isPositive);
      for (final ms in [11500, 12750, 16500]) {
        jump.value = Duration(milliseconds: ms);
        camera.updateFollow(systemFocus(jump.position));
        view = camera.view(size);
        expect(nearShip().left, closeTo(tracked.left, .001));
      }
      expect(view.depth(a.position), isNegative);
      jump.value = const Duration(milliseconds: 18500);
      final arrived = arrows(opacity: 1);
      jump.value = const Duration(seconds: 19);
      expect(arrows(opacity: .4), arrived);
      jump.value = const Duration(milliseconds: 19500);
      expect(arrows(opacity: 1), arrived);
      jump.value = const Duration(seconds: 20);
      expect(arrows(opacity: .4), arrived);
    },
  );

  test('grid extent scales the radius without stretching the grid', () {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    final normal = GalaxyGrid(camera.view(size));
    for (final extent in [0.2, 20.0]) {
      camera.applyOptions(
        camera.options.withValue(MapOption.gridExtent, extent),
        size,
      );
      final view = camera.view(size);
      expect(normal.covers(view), isFalse);
      final grid = GalaxyGrid(view);
      expect(grid.step, normal.step);
      expect(grid.radius, closeTo(normal.radius * extent / 2, 1e-8));
      final vertices = grid.vertices;
      expect(vertices.lengthInBytes, lessThan(50000));
      expect(
        (vertices[16] - vertices[0]) * grid.radius,
        closeTo(grid.step, 1e-4),
      );
      camera.move(10, 0, 0);
      expect(GalaxyGrid(camera.view(size)).vertices, same(vertices));
    }
  });

  testWidgets('guide limits and width update independently', (_) async {
    const star = GalaxySystem(name: 'Test', x: 6, y: 2, z: 0);
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    Iterable<double> widths(GalaxyMapOptions options, {bool selected = false}) {
      camera.applyOptions(options, size);
      final canvas = TestRecordingCanvas();
      annotations(
        camera.view(size),
        stars: [star],
        selected: selected ? star : null,
      ).paint(canvas, size);
      // The focus ring is drawn before the guide line and its circular foot.
      return canvas.invocations
          .map((c) => c.invocation)
          .skipWhile((call) => call.memberName != #drawLine)
          .where(
            (call) =>
                call.memberName == #drawLine || call.memberName == #drawPath,
          )
          .map((call) => call.positionalArguments.last as Paint)
          .where((paint) => paint.style == PaintingStyle.stroke)
          .map((paint) => paint.strokeWidth);
    }

    const defaults = GalaxyMapOptions();
    expect(widths(defaults), [1.5, 1.5]);
    final nearby = defaults.withValue(MapOption.guideRadius, 5);
    expect(widths(nearby), isEmpty);
    expect(widths(nearby, selected: true), [1.5, 1.5]);
    expect(widths(defaults.withValue(MapOption.maxGuideLength, 1)), isEmpty);
    expect(widths(defaults.withValue(MapOption.guideWidth, 4)), [4, 4]);
  });

  testWidgets('text size applies to the grid, system and place caption', (
    _,
  ) async {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    List<double> scales(double factor) {
      camera.applyOptions(
        camera.options.withValue(MapOption.textScale, factor),
        size,
      );
      final canvas = TestRecordingCanvas();
      annotations(
        camera.view(size),
        selected: a,
        markers: {a.addressKey!: carrier},
      ).paint(canvas, size);
      final calls = canvas.invocations.map((c) => c.invocation);
      final scale = calls.firstWhere((call) => call.memberName == #scale);
      final heights = calls
          .where((call) => call.memberName == #drawParagraph)
          .map((call) => (call.positionalArguments.first as Paragraph).height)
          .toList();
      return [
        (scale.positionalArguments.last as double).abs(),
        heights[heights.length - 4],
        heights.last,
      ];
    }

    final normal = scales(1);
    final larger = scales(2);
    expect(larger.first, closeTo(normal.first * 2, 1e-8));
    for (final i in [1, 2]) {
      expect(larger[i], closeTo(normal[i] * 2, 1));
    }
  });

  testWidgets('grid labels keep perspective within Impeller’s glyph limit', (
    tester,
  ) async {
    const viewport = Size(1920, 1080);
    const dpr = 2.0;
    final camera = OrbitCamera();
    final cache = GalaxyAnnotationCache();
    addTearDown(camera.dispose);
    addTearDown(cache.dispose);
    final wide = camera.options
        .withValue(MapOption.fieldOfView, MapOption.fieldOfView.valueAt(1))
        .withValue(MapOption.gridExtent, 20);
    for (final view in [
      camera.view(viewport),
      (camera..zoom(0.01, viewport)).view(viewport),
      (camera..overview(viewport)).view(viewport),
      (camera..applyOptions(wide, viewport)).view(viewport),
      (camera..applyOptions(wide.withValue(MapOption.textScale, 10), viewport))
          .view(viewport),
    ]) {
      final canvas = TestRecordingCanvas();
      GalaxyAnnotations(
        cache: cache,
        devicePixelRatio: dpr,
        view: view,
        grid: GalaxyGrid(view),
        stars: const [],
        pointer: null,
        selected: null,
      ).paint(canvas, viewport);
      final calls = canvas.invocations.map((call) => call.invocation);
      final matrix =
          calls
                  .firstWhere((call) => call.memberName == #transform)
                  .positionalArguments
                  .single
              as Float64List;
      final projected = MatrixUtils.transformPoint(
        Matrix4.fromFloat64List(matrix),
        const Offset(1, 1),
      );
      final target = view.project((
        x: view.focus.x + 1,
        y: view.focus.y,
        z: view.focus.z + 1,
      ))!;
      expect((projected - target).distance, lessThan(0.001));
      final scales = calls.where((call) => call.memberName == #scale);
      expect(scales, isNotEmpty);
      expect(scales.length, lessThan(512));
      for (final call in scales) {
        for (final axis in [0, 1]) {
          final scale = call.positionalArguments[axis] as double;
          final basis = Offset(matrix[4 * axis], matrix[4 * axis + 1]).distance;
          expect(basis * scale.abs() * dpr * 32, lessThan(250));
        }
      }
    }
  });

  test('overlapping hit areas pick the nearest dot even for equal names', () {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    final view = camera.view(size);
    final point = view.project(b.position)!;
    expect((point - size.center(Offset.zero)).distance, lessThan(16));
    final overlay = annotations(view, stars: [a, b], selected: a);
    expect(overlay.systemAt(point), b);
    expect(overlay.systemAt(Offset.zero), isNull);
  });

  testWidgets(
    'bookmark, ship and carrier pins stack with one tip and a pickable star',
    (tester) async {
      final camera = OrbitCamera()..zoom(8, size);
      addTearDown(camera.dispose);
      final view = camera.view(size);
      final center = size.center(Offset.zero);
      expect(view.depth(a.position), greaterThan(view.frustum.far));
      const orange = Color(0xffff9f0a);
      const blue = Color(0xff3fa9ff);
      const ship = (
        layer: MapLayer.ships,
        title: 'Ship',
        system: 'A',
        star: a,
        gecId: null,
        departure: null,
        screenshots: null,
      );
      for (final (bookmarkColors, fleet, ships) in const [
        ([orange], false, false),
        (<Color>[], true, false),
        ([blue], true, false),
        ([orange, blue], false, false),
        ([blue, orange], false, false),
        (<Color>[], false, true),
        ([blue], true, true),
      ]) {
        final marker = MapMarker(a)
          ..places.addAll([
            if (fleet) ...carrier.places,
            if (ships) ...[ship, ship],
          ]);
        final map = annotations(
          view,
          bookmarks: [
            for (final color in bookmarkColors) (star: a, color: color),
          ],
          markers: {if (fleet || ships) a.addressKey!: marker},
        );
        expect(map.systemAt(center), a);
        expect(map.systemAt(center.translate(0, -11)), isNull);
        final canvas = TestRecordingCanvas();
        map.paint(canvas, size);
        final calls = canvas.invocations.map((call) => call.invocation);
        final colors = [
          ...bookmarkColors,
          if (ships) const Color(0xffffdd00),
          if (fleet) MapLayer.carrier.color,
        ];
        final frames = calls
            .where(
              (call) =>
                  call.memberName == #drawRect &&
                  (call.positionalArguments.last as Paint).style ==
                      PaintingStyle.stroke,
            )
            .toList();
        expect(frames, hasLength(colors.length));
        for (final (index, frame) in frames.indexed) {
          final rect = frame.positionalArguments.first as Rect;
          final paint = frame.positionalArguments.last as Paint;
          expect(rect.inflate(1).size, const Size(26, 25));
          expect(
            rect.inflate(1).bottomCenter,
            center.translate(0, -10 - 27.0 * index),
          );
          expect(paint.color.toARGB32(), colors[index].toARGB32());
        }
        expect(calls.where((call) => call.memberName == #drawCircle), isEmpty);
        final tip = calls.singleWhere((call) {
          if (call.memberName != #drawPath) return false;
          final bounds = (call.positionalArguments.first as Path).getBounds();
          return bounds.width == 9 && bounds.height == 6;
        });
        final bounds = (tip.positionalArguments.first as Path).getBounds();
        expect(bounds.bottomCenter, center.translate(0, -5));
        final tipPaint = tip.positionalArguments.last as Paint;
        expect(tipPaint.color.toARGB32(), colors.first.toARGB32());
      }
    },
  );

  testWidgets('selection and route stops retain labels beyond local depth', (
    tester,
  ) async {
    const route = NavRoute(
      stops: [
        RouteStop(system: 'Start', x: -40, y: 0, z: 0),
        RouteStop(system: 'Waypoint', x: 30, y: 0, z: 0),
      ],
    );
    final camera = OrbitCamera()..zoom(8, size);
    addTearDown(camera.dispose);
    final view = camera.view(size);
    final center = size.center(Offset.zero);
    final waypoint = view.project(route.stops.last.position!)!;
    expect(annotations(view, stars: [a]).systemAt(center), isNull);
    final overlay = annotations(
      view,
      selected: a,
      pointer: waypoint,
      route: route,
    );
    expect(overlay.systemAt(center), a);
    expect(overlay.systemAt(waypoint)?.name, 'Waypoint');
    expect(overlay.hovered?.name, 'Waypoint');

    final canvas = TestRecordingCanvas();
    overlay.paint(canvas, size);
    final baseline = TestRecordingCanvas();
    annotations(view, route: route).paint(baseline, size);
    expect(
      canvas.invocations.where(
        (call) => call.invocation.memberName == #drawCircle,
      ),
      hasLength(2),
    );
    Iterable<Invocation> paragraphs(final TestRecordingCanvas paint) => paint
        .invocations
        .map((call) => call.invocation)
        .where((call) => call.memberName == #drawParagraph);
    final labels = paragraphs(canvas).skip(paragraphs(baseline).length);
    expect(labels, hasLength(4));
    final positions = [
      for (final label in labels)
        (label.positionalArguments[1] as Offset).translate(
          0,
          (label.positionalArguments[0] as Paragraph).height / 2,
        ),
    ]..sort((a, b) => a.dx.compareTo(b.dx));
    for (final (label, star) in [
      (positions.first, center),
      (positions.last, waypoint),
    ]) {
      expect(label.dx, greaterThan(star.dx));
      expect(label.dy, closeTo(star.dy, 0.01));
    }
  });

  testWidgets('hover and selection show the latest filtered visit by address', (
    tester,
  ) async {
    final camera = OrbitCamera()..zoom(8, size);
    addTearDown(camera.dispose);
    final view = camera.view(size);
    final center = size.center(Offset.zero);
    GalaxySystem visit(int day) => GalaxySystem(
      name: a.name,
      address: a.address,
      x: 0,
      y: 0,
      z: 0,
      lastVisit: DateTime.utc(2026, 2, day, 9, 3, 42),
    );
    final latest = visit(18);
    final history = [visit(15), null, latest];
    final stamp =
        'Last visit: ${formatDateTime(latest.lastVisit!, seconds: true)}';
    // Match the exact shaped paragraph, not just its number of lines.
    bool paints(GalaxyAnnotations map, String text, MapLayer layer) {
      final canvas = TestRecordingCanvas();
      map.paint(canvas, size);
      final reference = TestRecordingCanvas();
      map.cache
          .label(text, 13, layer.color, false)
          .paint(reference, Offset.zero);
      final expected =
          reference.invocations.single.invocation.positionalArguments.first;
      return canvas.invocations.any(
        (call) =>
            call.invocation.memberName == #drawParagraph &&
            call.invocation.positionalArguments.first == expected,
      );
    }

    final hovered = annotations(view, history: history, pointer: center);
    expect(hovered.hovered, latest);
    expect(paints(hovered, stamp, MapLayer.history), isTrue);
    final selected = annotations(
      view,
      history: history,
      selected: a,
      bookmarks: const [(star: a, color: Color(0xffff9f0a))],
      markers: {a.addressKey!: carrier},
    );
    expect(paints(selected, '$stamp\nCarrier', MapLayer.carrier), isTrue);
    for (final map in [
      annotations(view, history: history),
      annotations(view, history: history, selected: b),
      annotations(view, selected: latest),
    ]) {
      expect(paints(map, stamp, MapLayer.history), isFalse);
    }
  });

  testWidgets('history connects up to 650 ly and the route owns shared edges', (
    tester,
  ) async {
    const stars = [
      GalaxySystem(name: 'A', address: 1, x: 0, y: 0, z: 0),
      GalaxySystem(name: 'B', address: 2, x: 650, y: 0, z: 0),
      GalaxySystem(name: 'C', address: 3, x: 1301, y: 0, z: 0),
      GalaxySystem(name: 'D', address: 4, x: 1020, y: 0, z: 0),
      GalaxySystem(name: 'E', address: 5, x: 1140, y: 0, z: 0),
    ];
    const route = NavRoute(
      stops: [
        RouteStop(system: 'E', address: 5, x: 1140, y: 0, z: 0),
        RouteStop(system: 'D', address: 4, x: 1020, y: 0, z: 0),
      ],
    );
    final camera = OrbitCamera(focus: (x: 650, y: 0, z: 0))..zoom(100, size);
    addTearDown(camera.dispose);
    final view = camera.view(size);
    final overlay = annotations(
      view,
      history: [stars[0], stars[1], stars[2], null, stars[3], stars[4]],
      route: route,
    );
    Offset point(final int index) =>
        view.project(stars[index].position, clipDepth: false)!;
    expect(overlay.systemAt(point(2)), stars[2]);
    final canvas = TestRecordingCanvas();
    overlay.paint(canvas, size);
    final calls = canvas.invocations.map((call) => call.invocation);
    expect(
      calls
          .where((call) => call.memberName == #drawLine)
          .map((call) => call.positionalArguments.take(2).toList()),
      [
        [point(0), point(1)],
        [point(4), point(3)],
      ],
    );
    expect(calls.where((call) => call.memberName == #drawCircle), hasLength(7));
  });
}
