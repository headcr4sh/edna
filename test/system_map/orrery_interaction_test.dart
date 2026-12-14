import 'dart:ui' show PointerDeviceKind;

import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

SystemBody _satellite(
  int id,
  double axis, {
  double phase = 0,
  bool timed = true,
}) => SystemBody(
  id: id,
  name: 'Test $id',
  kind: BodyKind.planet,
  radiusKm: 500,
  parents: const [BodyParent('Null', 0)],
  semiMajorAxisAu: axis,
  eccentricity: 0,
  orbitalInclination: 0,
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
            surveyBodies: const [],
            onBack: () {},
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
    expect(scene().hovered, (node: outer, orbit: true));
    await doubleClick(project(outer.orbit!.at(0)));
    expect(scene().selected, same(outer));
    expect(scene().positions, isNot(contains(outer)));
    expect(scene().positions[centre], orbitOrigin);
    expect(scene().view.distance, closeTo(overview, 1));
    await mouse.removePointer();

    await doubleClick(project(orbitOrigin));
    expect(scene().selected, same(centre));
    expect(find.text('Barycentre 0'), findsOneWidget);
    expect(scene().view.distance, lessThan(overview / 4));
    final binaryDistance = scene().view.distance;

    await doubleClick(project(scene().positions[inner]!));
    expect(scene().selected, same(inner));
    expect(scene().positions[inner], orbitOrigin);
    expect(scene().view.distance, closeTo(binaryDistance, 1));
    expect(find.byTooltip('Show orbit'), findsOneWidget);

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
    expect(scene().selected, same(inner));
    expect(scene().positions[centre], orbitOrigin);
    expect(scene().positions[inner], isNot(orbitOrigin));
    await tester.pumpWidget(const SizedBox());
  });
}
