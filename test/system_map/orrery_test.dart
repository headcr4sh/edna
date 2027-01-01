import 'dart:math' as math;

import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _epoch = DateTime.utc(2026, 12, 14);
const _star = SystemBody(
  name: 'Test',
  kind: BodyKind.star,
  id: 0,
  isMainStar: true,
  subType: 'K',
);

SystemBody _satellite({bool dated = true, bool moon = false, double e = 0}) =>
    SystemBody(
      name: moon ? 'Test 3 a' : 'Test 3',
      kind: BodyKind.planet,
      id: moon ? 4 : 3,
      parents: [
        if (moon) const BodyParent('Planet', 3),
        const BodyParent('Star', 0),
      ],
      semiMajorAxisAu: moon ? 0.001 : 1,
      eccentricity: e,
      orbitalInclination: 0,
      argumentOfPeriapsis: 0,
      ascendingNode: dated ? 0 : null,
      meanAnomaly: dated ? 0 : null,
      anomalyEpoch: dated ? _epoch : null,
      orbitalPeriodDays: moon ? 1 : 365,
    );

SystemBody _cataloguePlanet({int id = 3, double? period = 4}) =>
    SystemBody.fromEdsm({
      'name': 'Test $id',
      'type': 'Planet',
      'bodyId': id,
      'parents': [
        {'Star': 0},
      ],
      'isLandable': true,
      'radius': 2000,
      'semiMajorAxis': 1,
      'orbitalPeriod': period,
      'rotationalPeriod': 1,
      'argOfPeriapsis': 0,
    })!;

void main() {
  test(
    'Kepler motion works backwards and through periapsis at high eccentricity',
    () {
      final orbit = KeplerOrbit.fromBody(_satellite(moon: true, e: .9999))!;
      OrbitPoint at(int hours) =>
          orbit.position(_epoch.add(Duration(hours: hours)))!;
      expect(at(0).x, closeTo(orbit.a * .0001, 1e-7));
      expect(at(12).x, closeTo(-orbit.a * 1.9999, 1e-7));
      expect(at(-6), at(18));
      final point = at(6);
      final angle = math.atan2(point.z / orbit.b, point.x / orbit.a + orbit.e);
      expect(angle - orbit.e * math.sin(angle), closeTo(math.pi / 2, 1e-10));
      for (final e in [-1.0, 1.0, double.nan]) {
        expect(KeplerOrbit.fromBody(_satellite(e: e)), isNull);
      }
    },
  );

  test(
    'missing phases yield paths only, moons stay in a local frame and gaps are not predicted',
    () {
      final planet = _satellite(dated: false);
      final moon = _satellite(moon: true);
      final model = OrreryModel(
        SystemMap(name: 'Test', bodies: [moon, planet, _star]),
      );
      final root = model.primary!;
      expect(model.bodies, hasLength(3));
      expect(root.positions(_epoch).keys, [root]);
      final node = model.match(planet)!;
      expect(node.orbit!.timed, isFalse);
      expect(node.orbit!.position(_epoch), isNull);
      expect(node.frame, node);
      expect(model.match(moon)!.frame, node);
      expect(node.positions(_epoch), hasLength(2));
      expect(root.span, planet.semiMajorAxisKm);
    },
  );

  test(
    'catalogue motion is repeatable and stays out of measured positions',
    () {
      final planet = _cataloguePlanet();
      final moon = _satellite(moon: true);
      final map = SystemMap(
        name: 'Test',
        address: 123,
        bodies: [_star, planet, moon],
      );
      final model = OrreryModel.forDisplay(map);
      final root = model.primary!;
      final node = model.match(planet)!;
      final start = root.positions(_epoch);
      expect(start, hasLength(3));
      expect(node.frame, same(root));
      expect(node.focus, same(node));
      expect(node.orbit!.timed, isFalse);
      expect(node.orbit!.e, 0);
      expect(root.span, greaterThan(node.orbit!.a));
      expect(
        start[model.match(moon)!]!.x,
        closeTo(start[node]!.x + moon.semiMajorAxisKm!, 1e-6),
      );
      final again = OrreryModel.forDisplay(map);
      expect(
        again.primary!.positions(_epoch)[again.match(planet)!],
        start[node],
      );
      expect(
        root.positions(_epoch.add(const Duration(days: 4)))[node],
        start[node],
      );
      final opposite = root.positions(
        _epoch.add(const Duration(days: 2)),
      )[node]!;
      expect(opposite.x, closeTo(-start[node]!.x, 1e-6));
      expect(opposite.z, closeTo(-start[node]!.z, 1e-6));
      final measured = OrreryModel(map);
      expect(
        measured.match(planet)!.frame,
        isNot(measured.match(_star)!.frame),
      );
      expect(
        SurfaceSun.forSpot(map, (body: planet, latitude: 0.0, longitude: 0.0)),
        isEmpty,
      );
      expect(planet.anomalyEpoch, isNull);
      expect(planet.meanAnomaly, isNull);
      expect(planet.ascendingNode, isNull);
    },
  );

  test(
    'a negative catalogue period runs backwards and a missing period stays undated',
    () {
      OrbitPoint? at(double? period, int days) {
        final planet = _cataloguePlanet(period: period);
        final model = OrreryModel.forDisplay(
          SystemMap(name: 'Test', bodies: [_star, planet]),
        );
        return model
            .match(planet)!
            .orbit!
            .position(_epoch.add(Duration(days: days)));
      }

      final difference = at(-4, 1)! - at(4, -1)!;
      expect(difference.dot(difference), lessThan(1e-12));
      expect(at(-4, 1), isNot(at(4, 1)));
      expect(at(0, 1), isNull);
      expect(at(null, 1), isNull);
    },
  );

  test(
    'catalogue binaries share a frame despite slightly different rounded periods',
    () {
      SystemBody star(int id) => SystemBody.fromEdsm({
        'name': id == 1 ? 'Test A' : 'Test B',
        'bodyId': id,
        'type': 'Star',
        'isMainStar': id == 1,
        'parents': [
          {'Null': 0},
        ],
        'semiMajorAxis': id == 1 ? 1 : 2,
        'orbitalEccentricity': .1,
        'orbitalInclination': 20,
        'argOfPeriapsis': id == 1 ? 10 : 190,
        'orbitalPeriod': id == 1 ? 12868403.422612268 : 12868403.422611112,
      })!;
      final model = OrreryModel(
        SystemMap(name: 'Test', bodies: [star(2), star(1)]),
      );
      expect(model.primary!.body.kind, BodyKind.barycentre);
      expect(model.primary!.span, greaterThan(0));
      expect(model.match(star(1))!.orbitSpan, model.primary!.span);
      expect(model.primary!.positions(_epoch), hasLength(1));
      final preview = OrreryModel.forDisplay(
        SystemMap(name: 'Test', bodies: [star(2), star(1)]),
      );
      final positions = preview.primary!.positions(_epoch);
      expect(positions, hasLength(3));
      final first = positions[preview.match(star(1))!]!;
      final second = positions[preview.match(star(2))!]!;
      final sum = first * 2 + second;
      expect(sum.dot(sum), lessThan(1e-10));
      expect(
        model.bodies.first.orbit!.p.dot(model.bodies.last.orbit!.p),
        closeTo(-1, 1e-12),
      );
    },
  );

  test('a catalogue pair without a shared orbit remains locally focusable', () {
    SystemBody member(int id) => SystemBody.fromEdsm({
      'name': 'Test $id',
      'type': 'Planet',
      'bodyId': id,
      'parents': [
        {'Null': 1},
        {'Star': 0},
      ],
      'semiMajorAxis': .001,
      'orbitalPeriod': 5,
      'argOfPeriapsis': id == 2 ? 0 : 180,
    })!;
    final model = OrreryModel.forDisplay(
      SystemMap(name: 'Test', bodies: [_star, member(2), member(4)]),
    );
    final first = model.match(member(2))!;
    final second = model.match(member(4))!;
    expect(first.frame, same(second.frame));
    expect(first.frame, isNot(model.match(_star)!.frame));
    expect(first.frame.positions(_epoch).keys, containsAll([first, second]));
    expect(first.focus, same(first));
  });

  testWidgets(
    'open Orrery, receive scans, visit a moon system, control time and return',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 550);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Future<void> show(List<SystemBody> bodies) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: EdnaTheme.darkTheme,
            home: Scaffold(
              body: SystemMapView(
                map: SystemMap(name: 'Test', bodies: bodies),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      OrreryScene scene() =>
          tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is OrreryScene,
                    ),
                  )
                  .painter!
              as OrreryScene;
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await show([_star]);
      await tap(find.byTooltip('Orrery'));
      final hint = find.text('Scan bodies to reveal their orbits.');
      expect(hint, findsNothing);
      await show([
        _star,
        const SystemBody(
          name: 'Test 3',
          kind: BodyKind.planet,
          id: 3,
          parents: [BodyParent('Star', 0)],
        ),
      ]);
      expect(hint, findsOneWidget);
      expect(tester.getCenter(hint).dy, lessThan(150));
      await show([_star, _satellite(dated: false)]);
      final incomplete = find.text('Orbit data incomplete');
      expect(incomplete, findsOneWidget);
      expect(hint, findsNothing);
      expect(tester.getCenter(incomplete).dy, lessThan(150));
      expect(scene().positions, hasLength(1));
      expect(scene().view.distance, greaterThan(1e8));
      await show([_star, _cataloguePlanet()]);
      final preview = find.text(
        'Dashed orbits use simulated starting positions.',
      );
      expect(preview, findsOneWidget);
      expect(incomplete, findsNothing);
      expect(scene().positions, hasLength(2));
      expect(scene().positions.keys.last.orbit!.timed, isFalse);
      await show([
        _star,
        _cataloguePlanet().merge(_satellite()),
        _satellite(moon: true),
      ]);
      expect(preview, findsNothing);
      expect(scene().positions.keys.elementAt(1).orbit!.timed, isTrue);

      expect(hint, findsNothing);
      expect(incomplete, findsNothing);
      expect(scene().positions, hasLength(3));
      final distance = scene().view.distance;
      await tap(find.byTooltip('Focus on a body'));
      await tap(find.text('Test 3'));
      expect(scene().selected, isNull);
      expect(scene().focused!.body.id, 3);
      expect(scene().positions[scene().focused], orbitOrigin);
      expect(scene().view.distance, lessThan(distance * .01));
      expect(find.byKey(const ValueKey('system-info')), findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);
      await tap(find.byTooltip('Fit system'));
      expect(scene().view.distance, closeTo(distance, .002 * distance));
      await tap(find.byTooltip('View from above'));
      expect(scene().view.elevation, closeTo(math.pi / 2, 1e-8));
      final stationary = scene();
      await tester.drag(find.byType(GalaxyNavigation), const Offset(24, -28));
      await tester.pumpAndSettle();
      expect(scene().view.elevation, lessThan(math.pi / 2));
      expect(scene().positions, same(stationary.positions));

      await tap(find.byTooltip('Time scale'));
      expect(find.text('Paused'), findsNothing);
      final before = scene().positions.values.last;
      await tester.tap(find.text('1 hour per second'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(scene().positions.values.last, isNot(before));
      await tap(find.byTooltip('Return to real time'));
      await tap(find.byTooltip('Fit system'));
      expect(scene().selected, isNull);
      await tap(find.byTooltip('System Map'));
      expect(find.byType(OrreryView), findsNothing);
      expect(find.byTooltip('Orrery'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
