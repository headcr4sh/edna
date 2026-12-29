import 'dart:math' as math;

import 'package:edna/galaxy_map/galactic_centre.dart' show galacticCentre;
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('render targets follow the viewport even above 2K', () {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    final view = camera.view(const Size(1920, 1080));
    final frame = GalaxyFrame(
      view: view,
      grid: GalaxyGrid(view),
      dpr: 2,
      seconds: 0,
      systems: [],
    );
    expect((frame.width, frame.height), (3840, 2160));
  });

  test('overview uses the edmap zoom transition', () {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    GalaxyFrame frame(final double distance) {
      const size = Size(1280, 720);
      camera.zoom(distance / camera.distance, size);
      final view = camera.view(size);
      return GalaxyFrame(
        view: view,
        grid: GalaxyGrid(view),
        dpr: 1,
        seconds: 0,
        systems: [],
      );
    }

    expect(frame(6250).overviewOpacity, closeTo(1, 1e-10));
    expect(frame(3350).overviewOpacity, closeTo(0.5, 1e-10));
    expect(frame(450).overviewOpacity, closeTo(0, 1e-10));
  });

  test('top view fits centred bounds with ten pixels of padding', () {
    const minX = -42213.8125, maxX = 40503.8125;
    const minZ = -23405.0, maxZ = 65630.15625;
    const centre = (x: (minX + maxX) / 2, y: 0.0, z: (minZ + maxZ) / 2);
    const elsewhere = (x: -40000.0, y: 4000.0, z: 65000.0);
    final camera = OrbitCamera(focus: centre);
    final moved = OrbitCamera(focus: elsewhere);
    addTearDown(camera.dispose);
    addTearDown(moved.dispose);
    for (final size in [const Size(1280, 720), const Size(540, 960)]) {
      camera.topView(size, animate: false);
      moved.zoom(double.infinity, size);
      expect(moved.focus, elsewhere);
      expect(moved.distance, camera.distance);
      moved.zoom(2, size);
      expect(moved.distance, camera.distance);
      final view = camera.view(size);
      final topLeft = view.project((x: minX, y: 0, z: maxZ))!;
      final bottomRight = view.project((x: maxX, y: 0, z: minZ))!;
      final projected = Rect.fromPoints(topLeft, bottomRight);
      expect(projected.center.dx, closeTo(size.width / 2, 0.0001));
      expect(projected.center.dy, closeTo(size.height / 2, 0.0001));
      expect(projected.longestSide, closeTo(size.shortestSide - 20, 0.0001));
    }
  });

  test('projection, grid picking and cell clipping agree away from Sol', () {
    const colonia = (x: -9530.5, y: -910.28125, z: 19808.125);
    const size = Size(1280, 720);
    final camera = OrbitCamera(focus: systemFocus(colonia));
    addTearDown(camera.dispose);
    final initial = camera.view(size);
    final star = initial.project(colonia)!;
    // Reference coordinates measured with edmap's OrbitCamera.
    expect(star.dx, closeTo(640, 1e-4));
    expect(star.dy, closeTo(345.293803, 1e-4));
    final frustum = initial.frustum;
    expect(frustum.contains(colonia.x, colonia.y, colonia.z), isTrue);
    expect(frustum.intersects(colonia, colonia), isTrue);
    expect(frustum.low.x, closeTo(-9564.750027, 1e-5));
    expect(frustum.high.z, closeTo(19848.276911, 1e-5));
    expect(frustum.intersects(frustum.low, frustum.low), isFalse);

    camera.rotate(-0.15, 0.2);
    camera.move(2, 3, -4);
    camera.zoom(0.9, size);
    final view = camera.view(size);
    final moved = view.project(colonia)!;
    expect(moved.dx, closeTo(533.010160, 1e-4));
    expect(moved.dy, closeTo(318.827448, 1e-4));
    expect(initial.project(colonia), star);
    const cursor = Offset(500, 300);
    final grid = camera.gridPoint(cursor, size)!;
    expect((view.project(grid)! - cursor).distance, lessThan(0.001));
  });

  test(
    'changing aim or zoom during a follow animation keeps its destination',
    () {
      const size = Size(1280, 720);
      const first = (x: 150.0, y: 20.0, z: 5.0);
      const second = (x: 250.0, y: 40.0, z: 10.0);
      final camera = OrbitCamera();
      addTearDown(camera.dispose);
      camera.centerOn(first, follow: true);
      camera.advanceFocus(0.2);
      camera.rotate(0.2, 0.1);
      camera.move(0, 0, 0); // A horizontal right-button drag also sends this.
      expect(camera.following, isTrue);
      expect(camera.focus, first);
      camera.centerOn(second, follow: true);
      camera.advanceFocus(0.2);
      camera.zoom(1.5, size);
      expect(camera.following, isTrue);
      expect(camera.focus, second);
      camera.centerOn(first);
      expect(camera.following, isFalse);
    },
  );

  test('route framing fits bends and elevation at both aspect ratios', () {
    const points = [
      (x: 4000.0, y: 120.0, z: 6000.0),
      (x: 4250.0, y: -430.0, z: 5300.0),
      (x: 5800.0, y: 850.0, z: 4850.0),
      (x: 5520.0, y: 180.0, z: 5400.0),
    ];
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    for (final size in [const Size(1280, 720), const Size(540, 960)]) {
      final area = Rect.fromLTRB(24, 64, size.width - 72, size.height - 24);
      camera.fitRoute(size, area, points, animate: false);
      final view = camera.view(size);
      const tolerance = 0.001;
      final projected = points.map((p) => view.project(p)!).toList();
      expect(projected.every(area.inflate(tolerance).contains), isTrue);
      final left = projected.map((p) => p.dx).reduce(math.min);
      final right = projected.map((p) => p.dx).reduce(math.max);
      final top = projected.map((p) => p.dy).reduce(math.min);
      final bottom = projected.map((p) => p.dy).reduce(math.max);
      expect(
        math.max((right - left) / area.width, (bottom - top) / area.height),
        closeTo(1, tolerance),
      );
    }
  });

  test('route framing can face the galactic centre from either side', () {
    final centre = galacticCentre.position;
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    for (final (size, span) in const [
      (Size(1280, 720), (x: 160.0, y: 0.0, z: 0.0)),
      (Size(540, 960), (x: 0.0, y: 80.0, z: 80.0)),
    ]) {
      final area = (Offset.zero & size).deflate(24);
      for (final side in [-1, 1]) {
        final start = (x: centre.x, y: centre.y, z: centre.z + side * 500);
        final end = (
          x: start.x + span.x,
          y: start.y + span.y,
          z: start.z + span.z,
        );
        for (final points in [
          [start, end],
          [end, start],
        ]) {
          camera.fitRoute(
            size,
            area,
            points,
            lookTowards: centre,
            animate: false,
          );
          expect((camera.focus.z - camera.position.z) * side, lessThan(0));
          final view = camera.view(size);
          final projected = points
              .map((point) => view.project(point)!)
              .toList();
          expect(projected.every(area.inflate(.001).contains), isTrue);
          final frame = Rect.fromPoints(projected.first, projected.last);
          expect(frame.longestSide, closeTo(area.longestSide, .001));
        }
      }
    }
  });

  test('wheel bursts retain every detent and reverse without overshoot', () {
    const size = Size(1280, 720);
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    const target = (x: 150.0, y: 20.0, z: 5.0);
    camera.centerOn(target, follow: true, animate: false);
    camera.zoom(2, size, animate: true);
    camera.advanceFocus(.025);
    final first = camera.distance;
    expect(first, greaterThan(24));
    expect(first, lessThan(48));
    camera.zoom(2, size, animate: true);
    camera.zoom(2, size, animate: true);
    expect(camera.distance, first);
    camera.advanceFocus(.025);
    expect(camera.distance, greaterThan(first));
    camera.advanceFocus(.3);
    expect(camera.distance, 192);
    expect(camera.animating, isFalse);

    camera.zoom(2, size, animate: true);
    camera.advanceFocus(.025);
    final turn = camera.distance;
    camera.zoom(.25, size, animate: true);
    expect(camera.distance, turn);
    for (var i = 0; i < 30; i++) {
      final before = camera.distance;
      camera.advanceFocus(.016);
      expect(camera.distance, inInclusiveRange(96, before));
    }
    expect(camera.distance, 96);
    expect(camera.focus, target);
    expect(camera.following, isTrue);
  });

  test('wheel zoom respects limits and yields to direct camera controls', () {
    const size = Size(1280, 720);
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    camera.topView(size, animate: false);
    final max = camera.distance;
    camera.resetView(animate: false);
    camera.zoom(double.infinity, size, animate: true);
    camera.advanceFocus(.4);
    expect(camera.distance, max);
    camera.zoom(.000001, size, animate: true);
    camera.advanceFocus(.4);
    expect(camera.distance, 5);
    camera.zoom(2, size, animate: true);
    camera.zoom(1.5, size);
    camera.advanceFocus(.5);
    expect(camera.distance, 7.5);
    camera.zoom(2, size, animate: true);
    camera.resetView();
    camera.advanceFocus(.5);
    expect(camera.distance, 24);
    expect(camera.animating, isFalse);
  });

  testWidgets('wheel input respects reduced motion', (tester) async {
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: GalaxyNavigation(
          camera: camera,
          onChanged: () {},
          onHover: (_) {},
          onSelect: (_, _, _) {},
          onClear: () {},
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(300, 240),
        scrollDelta: Offset(0, 100),
      ),
    );
    expect(camera.distance, closeTo(24 * math.exp(.14), 1e-9));
    expect(camera.animating, isFalse);
  });

  testWidgets(
    'map gestures distinguish picking, orbiting and vertical travel',
    (tester) async {
      final camera = OrbitCamera();
      addTearDown(camera.dispose);
      final taps = <(bool, bool)>[];
      var cleared = false;
      await tester.pumpWidget(
        GalaxyNavigation(
          camera: camera,
          onChanged: () {},
          onHover: (_) {},
          onSelect: (point, center, nearest) => taps.add((center, nearest)),
          onClear: () => cleared = true,
          child: const SizedBox.expand(),
        ),
      );
      await tester.pump();
      const cursor = Offset(300, 240);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tapAt(cursor);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tapAt(cursor);
      expect(taps, [(false, true), (true, false)]);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(cursor);
      await mouse.moveBy(const Offset(20, 10));
      await mouse.up();
      expect(camera.elevation, closeTo(0.71, 1e-9));
      final beforeMiddleDrag = camera.pose;
      await tester.dragFrom(
        cursor,
        const Offset(30, 45),
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      expect(camera.pose, beforeMiddleDrag);
      final secondary = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await secondary.down(cursor);
      await secondary.moveBy(const Offset(0, 15));
      await secondary.up();
      expect(
        camera.focus.y,
        closeTo(15 * 48 / (camera.focalLength * 600), 1e-9),
      );
      expect(taps, hasLength(2));
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: cursor,
          scrollDelta: Offset(0, -100),
        ),
      );
      expect(camera.distance, 24);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 25));
      expect(camera.distance, lessThan(24));
      expect(camera.distance, greaterThan(24 * math.exp(-0.14)));
      await tester.pumpAndSettle();
      expect(camera.distance, closeTo(24 * math.exp(-0.14), 1e-9));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
      expect(camera.focus.z, isPositive);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(cleared, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      final homeDistance = camera.distance;
      expect(camera.focus, (x: 15.0, y: 0.0, z: 25895.0));
      camera.topView(
        tester.getSize(find.byType(GalaxyNavigation)),
        animate: false,
      );
      expect(camera.distance, homeDistance);

      camera.centerOn((x: 1, y: 0, z: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final firstStep = 15 - camera.focus.x;
      expect(firstStep, isPositive);
      await tester.pump(const Duration(milliseconds: 50));
      expect(15 - camera.focus.x, greaterThan(2 * firstStep));
      // Most of the distance is covered halfway through the flight.
      await tester.pump(const Duration(milliseconds: 150));
      expect(camera.focus.x, inExclusiveRange(3, 5));
      await tester.pump(const Duration(milliseconds: 200));
      expect(camera.focus.x - 1, inExclusiveRange(0, firstStep));
      await tester.pump(const Duration(milliseconds: 50));
      expect(camera.focus.x, 1);
      expect(camera.centering, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
