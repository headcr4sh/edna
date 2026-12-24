import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

SystemBody _satellite(
  int id,
  double axis, {
  String? name,
  double phase = 0,
  double inclination = 0,
  bool timed = true,
}) => SystemBody(
  id: id,
  name: name ?? 'Test $id',
  kind: BodyKind.planet,
  radiusKm: 500,
  parents: const [BodyParent('Null', 0)],
  semiMajorAxisAu: axis,
  eccentricity: 0,
  orbitalInclination: inclination,
  argumentOfPeriapsis: 0,
  ascendingNode: 0,
  meanAnomaly: phase,
  anomalyEpoch: timed ? DateTime.now().toUtc() : null,
  orbitalPeriodDays: id == 3 ? 100 : 1,
);

void main() {
  final painting = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is OrreryScene,
  );

  Future<void> show(
    WidgetTester tester, {
    bool scanned = false,
    String? name,
    EdgeInsets padding = EdgeInsets.zero,
    double width = 800,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: EdnaTheme.darkTheme,
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: OrreryView(
            map: SystemMap(
              name: 'Test',
              bodies: [
                _satellite(1, .001, name: name),
                _satellite(2, .002, phase: 180),
                if (scanned) _satellite(3, .01, phase: 90, inclination: -45),
              ],
            ),
            padding: padding,
            controlsPadding: const EdgeInsets.only(top: 48, bottom: 80),
          ),
        ),
      ),
    ),
  );

  testWidgets('body picker fits long names on one line above the toolbar', (
    tester,
  ) async {
    const name = 'Col 359 Sector CH-K c9-15 ABC 12 a b c d e';
    await show(tester, name: name);
    final button = find.byTooltip('Focus on a body');
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final rows = find.byType(MenuItemButton);
    final openingTop = tester.getTopLeft(rows.first).dy;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(rows.first).dy, lessThan(openingTop));
    expect(
      tester.getBottomLeft(rows.last).dy,
      lessThan(tester.getTopLeft(button).dy),
    );
    final label = find.descendant(of: rows.first, matching: find.text(name));
    final box = tester.renderObject<RenderBox>(label);
    expect(
      box.size.width,
      greaterThanOrEqualTo(box.getMaxIntrinsicWidth(double.infinity)),
    );
    expect(tester.getSize(rows.first).height, tester.getSize(rows.last).height);
  });

  testWidgets('overlay changes and scans animate the fitted overview', (
    tester,
  ) async {
    await show(tester);
    OrreryScene scene() =>
        tester.widget<CustomPaint>(painting).painter! as OrreryScene;
    final initial = scene().view;
    expect(initial.size, const Size(800, 600));
    final menu = find.byIcon(Icons.travel_explore);
    final fit = find.byIcon(Icons.center_focus_strong);
    expect(tester.getCenter(menu).dy, tester.getCenter(fit).dy);
    expect(tester.getCenter(fit).dx, lessThan(tester.getCenter(menu).dx));
    expect(tester.getCenter(menu).dy, 600 - 80 - 12 - 24);
    expect(
      tester.getCenter(menu).dy,
      tester.getCenter(find.byIcon(Icons.schedule)).dy,
    );
    expect(tester.getBottomLeft(find.byIcon(Icons.schedule)).dy, lessThan(520));

    await show(tester, padding: const EdgeInsets.only(top: 120));
    await tester.pump();
    expect(scene().view.center, initial.center);
    await tester.pump(const Duration(milliseconds: 250));
    expect(scene().view.center.dy, closeTo(330, .001));
    await tester.pumpAndSettle();
    final measured = scene().view;
    expect(measured.size, initial.size);
    expect(measured.center, const Offset(400, 360));

    await show(tester, scanned: true, padding: const EdgeInsets.only(top: 120));
    await tester.pump();
    expect(scene().view.distance, measured.distance);
    await tester.pump(const Duration(milliseconds: 250));
    final moving = scene().view.distance;
    expect(moving, greaterThan(measured.distance));
    await tester.pumpAndSettle();
    expect(scene().view.distance, greaterThan(moving));

    await show(tester, width: 480);
    await tester.pumpAndSettle();
    expect(tester.getCenter(menu).dy, tester.getCenter(fit).dy);
    expect(tester.getCenter(fit).dx, lessThan(tester.getCenter(menu).dx));
    await tester.pumpWidget(const SizedBox());
  });

  for (final action in ['orbit', 'zoom', 'pan', 'focus']) {
    testWidgets('manual $action suspends scan and padding refits until reset', (
      tester,
    ) async {
      await show(tester);
      final camera = tester
          .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
          .camera;
      const size = Size(800, 600);
      final initial = camera.distance;
      switch (action) {
        case 'orbit':
          camera.rotate(.1, .2);
        case 'zoom':
          camera.zoom(.7, size, animate: true);
        case 'pan':
          camera.move(50, 0, 0);
        case 'focus':
          await tester.tap(find.byTooltip('Focus on a body'));
          await tester.pumpAndSettle();
          expect(find.byType(MenuItemButton), findsNWidgets(2));
          expect(find.text('Barycentre 0'), findsNothing);
          await tester.tap(find.text('Test 1'));
          await tester.pumpAndSettle();
      }
      final pose = camera.pose;
      await show(
        tester,
        scanned: true,
        padding: const EdgeInsets.only(bottom: 120),
      );
      await tester.pumpAndSettle();
      if (action == 'zoom') {
        expect(camera.distance, closeTo(initial * .7, .001));
      } else {
        expect(camera.pose, pose);
      }
      expect(camera.view(size).center, const Offset(400, 300));
      if (action == 'orbit') {
        await tester.sendKeyEvent(LogicalKeyboardKey.home);
      } else {
        await tester.tap(find.byTooltip('Fit system'));
      }
      await tester.pumpAndSettle();
      expect(camera.view(size).center, const Offset(400, 240));
      expect(camera.distance, greaterThan(initial));
      // The -45° orbit's upward normal points towards the negative Z axis.
      expect(camera.pose.azimuth, closeTo(0, 1e-10));
      expect(camera.elevation, .74);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final width in [800.0, 480.0]) {
    testWidgets('double click toggles orbit and half-viewport disc at $width', (
      tester,
    ) async {
      await show(tester, width: width, padding: const EdgeInsets.only(top: 80));
      OrreryScene scene() =>
          tester.widget<CustomPaint>(painting).painter! as OrreryScene;
      final planet = scene().positions.keys.singleWhere((n) => n.body.id == 1);
      OrreryDisc disc() => OrreryDisc.project(
        scene().view,
        scene().positions[planet]!,
        planet.body,
      )!;
      Future<void> doubleClick() async {
        final point = tester.getTopLeft(painting) + disc().center;
        await tester.tapAt(point);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(point);
        await tester.pumpAndSettle();
        expect(scene().positions[planet], orbitOrigin);
        expect(scene().selected, isNull);
      }

      await doubleClick();
      final orbit = scene().view;
      final diameter = orbit.size.shortestSide / 2;
      expect(disc().radius * 2, lessThan(diameter));
      await doubleClick();
      expect(disc().center, orbit.center);
      expect(disc().radius * 2, closeTo(diameter, .01));
      await doubleClick();
      expect(scene().view.distance, orbit.distance);

      final camera = tester
          .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
          .camera;
      camera.zoom(.8, orbit.size);
      await tester.pump();
      await doubleClick();
      expect(scene().view.distance, orbit.distance);
    });
  }

  testWidgets('follow a moving leaf, frame its orbit and focus the binary', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: OrreryView(
            map: SystemMap(
              name: 'Test',
              bodies: [
                _satellite(1, .001),
                _satellite(2, .002, phase: 180),
                _satellite(3, .01, phase: 90, timed: false),
              ],
            ),
          ),
        ),
      ),
    );
    OrreryScene scene() =>
        tester.widget<CustomPaint>(painting).painter! as OrreryScene;
    Offset project(OrbitPoint p) =>
        tester.getTopLeft(painting) +
        scene().view.project(p, clipDepth: false)!;
    final centre = scene().positions.keys.singleWhere(
      (node) => node.isBarycentre,
    );
    final inner = centre.children.singleWhere((node) => node.body.id == 1);
    final outer = centre.children.singleWhere((node) => node.body.id == 3);
    final overview = scene().view.distance;
    Future<void> doubleClick(Offset p) async {
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(p);
      await tester.pumpAndSettle();
    }

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(project(outer.orbit!.at(0)));
    await tester.pump();
    expect(scene().hovered, (node: outer, orbit: true, ring: null));
    await doubleClick(project(outer.orbit!.at(0)));
    expect(scene().focused, same(outer));
    expect(scene().selected, isNull);
    expect(scene().positions, isNot(contains(outer)));
    expect(scene().positions[centre], orbitOrigin);
    expect(scene().view.distance, closeTo(overview, 1));
    await mouse.moveTo(project(orbitOrigin));
    await tester.pump();
    expect(scene().hovered, isNull);
    await mouse.removePointer();
    await doubleClick(project(orbitOrigin));
    expect(scene().selected, isNull);
    expect(find.text('Barycentre 0'), findsNothing);
    expect(scene().view.distance, closeTo(overview, 1));

    await doubleClick(project(inner.orbit!.at(math.pi / 2)));
    expect(scene().focused, same(inner));
    expect(scene().selected, isNull);
    expect(scene().positions[centre], orbitOrigin);
    expect(scene().view.distance, lessThan(overview / 4));
    final binaryDistance = scene().view.distance;

    await doubleClick(project(scene().positions[inner]!));
    expect(scene().focused, same(inner));
    expect(scene().selected, isNull);
    expect(scene().positions[inner], orbitOrigin);
    expect(scene().view.distance, closeTo(binaryDistance, 1));
    expect(find.byTooltip('Show orbit'), findsNothing);
    expect(find.byTooltip('Focus on a body'), findsOneWidget);

    await tester.tap(find.byTooltip('Time scale'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hour per second'));
    await tester.pump();
    final previous = scene().positions[centre];
    await tester.pump(const Duration(seconds: 2));
    expect(scene().positions[inner], orbitOrigin);
    expect(scene().positions[centre], isNot(previous));
    await tester.tap(find.byTooltip('Return to real time'));
    await tester.pumpAndSettle();

    final point = project(scene().positions[centre]! + inner.orbit!.at(1.57));
    await doubleClick(point);
    expect(scene().focused, same(inner));
    expect(scene().selected, isNull);
    expect(scene().positions[centre], orbitOrigin);
    expect(scene().positions[inner], isNot(orbitOrigin));
    await tester.pumpWidget(const SizedBox());
  });
}
