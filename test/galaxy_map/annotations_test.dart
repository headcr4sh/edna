import 'dart:typed_data';
import 'dart:ui';

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:flutter/widgets.dart' show Matrix4, MatrixUtils;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(800, 600);
  const a = GalaxySystem(name: 'A', address: 1, x: 0, y: 0, z: 0);
  const b = GalaxySystem(name: 'A', address: 2, x: 0.25, y: 0, z: 0);

  GalaxyAnnotations annotations(
    final ViewProjection view, {
    final List<GalaxySystem> stars = const [],
    final GalaxySystem? selected,
    final Offset? pointer,
    final NavRoute route = const NavRoute(),
    final List<GalaxySystem?> history = const [],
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
    );
  }

  testWidgets('grid labels keep perspective within Impeller’s glyph limit', (
    tester,
  ) async {
    const viewport = Size(1920, 1080);
    const dpr = 2.0;
    final camera = OrbitCamera();
    final cache = GalaxyAnnotationCache();
    addTearDown(camera.dispose);
    addTearDown(cache.dispose);
    for (final view in [
      camera.view(viewport),
      (camera..zoom(0.01, viewport)).view(viewport),
      (camera..overview(viewport)).view(viewport),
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

  testWidgets(
    'history gaps stay visible as dots and the route owns shared edges',
    (tester) async {
      const stars = [
        GalaxySystem(name: 'A', address: 1, x: 0, y: 0, z: 0),
        GalaxySystem(name: 'B', address: 2, x: 400, y: 0, z: 0),
        GalaxySystem(name: 'C', address: 3, x: 801, y: 0, z: 0),
        GalaxySystem(name: 'D', address: 4, x: 820, y: 0, z: 0),
        GalaxySystem(name: 'E', address: 5, x: 940, y: 0, z: 0),
      ];
      const route = NavRoute(
        stops: [
          RouteStop(system: 'E', address: 5, x: 940, y: 0, z: 0),
          RouteStop(system: 'D', address: 4, x: 820, y: 0, z: 0),
        ],
      );
      final camera = OrbitCamera(focus: (x: 400, y: 0, z: 0))..zoom(100, size);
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
      expect(
        calls.where((call) => call.memberName == #drawCircle),
        hasLength(7),
      );
    },
  );
}
