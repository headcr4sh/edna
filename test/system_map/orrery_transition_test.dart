import 'dart:math' as math;

import 'package:edna/app_settings.dart' show EdnaAppSettings, TradeLinkMode;
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/belt_glyph.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        PointerScrollEvent,
        kBackMouseButton,
        kForwardMouseButton;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _star = SystemBody(name: 'Test A', id: 0, kind: BodyKind.star);
SystemBody _planet(int id) => SystemBody(
  name: 'Test A $id',
  id: id,
  kind: BodyKind.planet,
  parents: const [BodyParent('Star', 0)],
  semiMajorAxisAu: id.toDouble(),
  orbitalPeriodDays: 200,
  eccentricity: .45,
  orbitalInclination: 12,
  ascendingNode: 90,
  argumentOfPeriapsis: 35,
  anomalyEpoch: DateTime.utc(2026),
  meanAnomaly: 20,
);

final _canvas = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is OrreryScene,
);
OrreryScene _scene(WidgetTester tester) =>
    tester.widget<CustomPaint>(_canvas).painter! as OrreryScene;

double _screenWidth(WidgetTester tester, Finder glyph) =>
    tester.getTopRight(glyph).dx - tester.getTopLeft(glyph).dx;

void main() {
  final details = find.byKey(const ValueKey('orbit-body-details'));
  Future<void> showSystem(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: SystemBodiesPanel(
        map: SystemMap(name: 'Test', bodies: [_star, _planet(1), _planet(5)]),
      ),
    ),
  );
  Future<void> mouseButton(WidgetTester tester, int button) async {
    await tester.tapAt(
      const Offset(720, 100),
      buttons: button,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('trade links follow the mode and share one visibility toggle', (
    tester,
  ) async {
    final settings = await EdnaAppSettings().initialize();
    addTearDown(() => settings.tradeLinkMode = TradeLinkMode.focus);
    final panel = MaterialApp(
      home: SystemBodiesPanel(
        colonising: true,
        map: SystemMap(
          name: 'Test',
          bodies: [_star, _planet(1)],
          stations: [
            SystemStation.fromJson({
              'name': 'Dock',
              'market_id': 1,
              'parent_body_id': 0,
              'station_type': 'Dodec',
            }),
            SystemStation.fromJson({
              'name': 'Bar',
              'market_id': 2,
              'parent_body_id': 1,
              'station_type': 'Installation',
              'subtype': 'Space Bar',
            }),
            SystemStation.fromJson({
              'name': 'Farm',
              'market_id': 3,
              'parent_body_id': 1,
              'station_type': 'Installation',
              'subtype': 'Space Farm',
            }),
          ],
        ),
      ),
    );
    await tester.pumpWidget(panel);
    await tester.pump();
    final flow = find.byKey(const ValueKey('trade-flow'));
    expect(find.byTooltip('Trade links · Focus'), findsOneWidget);
    expect(flow, findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(find.text('Dock').first));
    await tester.pump();
    expect(flow, findsOneWidget);
    await mouse.removePointer();
    await tester.pump();
    expect(flow, findsNothing);
    await tester.tap(find.text('Bar').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(seconds: 1));
    expect(flow, findsOneWidget);
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(_scene(tester).tradeCurves.single.strong, isFalse);
    await tester.tap(find.byTooltip('Trade links · Focus'));
    await tester.pump();
    expect(_scene(tester).tradeCurves, hasLength(2));
    await tester.tap(find.byTooltip('Trade links · All'));
    await tester.pump();
    expect(_scene(tester).tradeCurves, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(panel);
    await tester.pump();
    expect(find.byTooltip('Trade links · Off'), findsOneWidget);
    await tester.tap(find.byTooltip('Trade links · Off'));
    await tester.pump();
    expect(settings.tradeLinkMode, TradeLinkMode.focus);
  });

  testWidgets(
    'location and destination pins follow the bodies into the Orrery',
    (tester) async {
      const snapshot = ValueKey('navigation-pins');
      final bodies = [_star, _planet(1), _planet(5)];
      Future<void> show(int? destination, {bool nearby = true}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: snapshot,
              child: SurveyView(
                survey: const SystemSurvey(
                  system: 'Test',
                  address: 123,
                  honked: true,
                  bodyCount: 3,
                ),
                systemMap: SystemMap(
                  name: 'Test',
                  address: 123,
                  approachedBody: nearby ? (id: 1, name: null) : null,
                  bodies: bodies,
                ),
                status: Status.fromServer(
                  online: true,
                  flags: 0,
                  flags2: 0,
                  guiFocus: 0,
                  extra: {
                    if (destination != null)
                      'Destination': {'System': 123, 'Body': destination},
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> check({
        bool hasTarget = true,
        bool hasCurrent = true,
        Offset? center,
      }) async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(snapshot),
        );
        final counts = await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final data = (await image.toByteData())!;
            var cyan = 0, orange = 0;
            Offset? left, right;
            for (var i = 0; i < data.lengthInBytes; i += 4) {
              final rgba = data.getUint32(i);
              if (rgba == 0x43E8EEFF) {
                cyan++;
                final x = (i ~/ 4) % image.width, y = i ~/ (4 * image.width);
                final pixel = Offset(x + .5, y + .5);
                if (left == null || pixel.dx < left.dx) left = pixel;
                if (right == null || pixel.dx > right.dx) right = pixel;
              }
              if (rgba == 0xFFB61FFF) orange++;
            }
            return (cyan, orange, left, right);
          } finally {
            image.dispose();
          }
        });
        expect(counts!.$1, hasCurrent ? greaterThan(60) : isZero);
        expect(counts.$2, hasTarget ? greaterThan(60) : isZero);
        if (center != null) {
          // Check both shoulders, allowing for antialiasing at the edges.
          final left = counts.$3!, right = counts.$4!;
          expect((left.dx + right.dx) / 2, closeTo(center.dx, 1));
          expect(right.dx - left.dx + 1, closeTo(32 * .75, 3));
          for (final shoulder in [left, right]) {
            expect(shoulder.dy, closeTo(center.dy - 5 - 47 * .75, 2));
          }
        }
      }

      await show(5);
      final planet = _glyph('planet-1');
      await check(center: tester.getCenter(planet));
      await _wheel(tester, tester.getCenter(planet));
      await check(center: tester.getCenter(planet));
      await show(1); // The approach pin takes precedence in both views.
      await check(hasTarget: false);
      await mouseButton(tester, kForwardMouseButton);
      await check(hasTarget: false);
      await show(1, nearby: false);
      await check(hasCurrent: false);
      await show(null, nearby: false);
      await check(hasCurrent: false, hasTarget: false);
    },
  );

  testWidgets('double click focuses a planet during the mode transition', (
    tester,
  ) async {
    await showSystem(tester);
    final planet = _glyph('planet-1');
    final point = tester.getCenter(planet);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pump();
    final preview = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('orbit-body-hover')),
    );
    expect((preview.painter as BodyBrackets).color, EdnaTheme.orange);
    await tester.pump(const Duration(milliseconds: 80));
    expect(details, findsNothing);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pump();
    final camera = tester
        .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
        .camera;
    final overview = camera.distance;
    expect(_scene(tester).focused?.body.id, 1);
    expect(_scene(tester).selected, isNull);
    expect(camera.centering, isTrue);
    await tester.pump(const Duration(milliseconds: 250));
    expect(_scene(tester).progress, inExclusiveRange(0, 1));
    expect(camera.distance, lessThan(overview));
    expect(details, findsNothing);
    await tester.pump(const Duration(milliseconds: 320));
    expect(_glyph('planet-5'), findsNothing);
    await tester.pumpAndSettle();
    final scene = _scene(tester);
    expect(camera.centering, isFalse);
    expect(scene.positions[scene.focused], orbitOrigin);
    expect(scene.selected, isNull);
    expect(details, findsNothing);

    await mouseButton(tester, kBackMouseButton);
    expect(planet, findsOneWidget);
    await mouseButton(tester, kForwardMouseButton);
    expect(_scene(tester).selected, isNull);
    expect(_scene(tester).view.distance, closeTo(overview, 1));
  });

  testWidgets(
    'a single click selects a body and retains its details across view changes',
    (tester) async {
      await showSystem(tester);
      await mouseButton(tester, kForwardMouseButton);
      final scene = _scene(tester);
      final node = scene.positions.keys.singleWhere(
        (node) => node.body.id == 1,
      );
      final point = scene.view.project(
        scene.positions[node]!,
        clipDepth: false,
      )!;
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(_scene(tester).selected?.body.id, 1);
      expect(details, findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      expect(details, findsNothing);
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.getRect(details).right, greaterThan(scene.view.size.width));
      await tester.pumpAndSettle();
      expect(tester.getRect(details).right, scene.view.size.width);
      expect(_scene(tester).view.distance, scene.view.distance);
      expect(_scene(tester).selected?.body.id, 1);
      await mouseButton(tester, kBackMouseButton);
      expect(details, findsOneWidget);
      expect(find.byType(OrreryView), findsNothing);
      expect(find.byKey(const ValueKey('orbit-body-hover')), findsOneWidget);
      await mouseButton(tester, kForwardMouseButton);
      expect(_scene(tester).selected?.body.id, 1);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      expect(_scene(tester).selected, isNull);
    },
  );

  testWidgets('belt tiles follow their star and focus the selected band', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const belt = BodyRing(
      name: 'Test C A Belt',
      isBelt: true,
      type: 'Metal Rich',
      innerRadiusKm: 578020,
      outerRadiusKm: 1740100,
      massMt: 8.4632e13,
      clusters: [
        BeltCluster(
          id: 11,
          name: 'Test C A Belt Cluster 1',
          distanceLs: 3897.408062,
        ),
      ],
    );
    const outer = BodyRing(
      name: 'Test C B Belt',
      isBelt: true,
      innerRadiusKm: 4e7,
      outerRadiusKm: 5e7,
    );
    const star = SystemBody(
      id: 4,
      name: 'Test C',
      kind: BodyKind.star,
      radiusKm: 383896,
      axialTilt: 41,
      rings: [outer, belt],
    );
    final map = SystemMap(
      name: 'Test',
      reserveLevel: 'Major',
      bodies: const [
        _star,
        star,
        SystemBody(
          name: 'Test C 2',
          id: 14,
          kind: BodyKind.planet,
          parents: [BodyParent('Star', 4)],
          semiMajorAxisAu: .12,
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp(home: SystemBodiesPanel(map: map)));
    final icon = find.byType(BeltGlyph);
    expect(icon, findsNWidgets(2));
    final first = tester.getCenter(icon.first);
    final host = tester.getCenter(_glyph('star-4'));
    final planet = tester.getCenter(_glyph('planet-14'));
    final missing = tester.getCenter(find.text('C 1'));
    expect(first.dy, closeTo(host.dy, .001));
    expect(first.dx, inExclusiveRange(host.dx, missing.dx));
    expect(missing.dx, lessThan(planet.dx));
    expect(tester.getCenter(icon.last).dx, greaterThan(planet.dx));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: first);
    addTearDown(mouse.removePointer);
    await tester.pump();
    Color brackets() =>
        (tester
                    .widget<CustomPaint>(
                      find.byKey(const ValueKey('orbit-body-hover')),
                    )
                    .painter
                as BodyBrackets)
            .color;
    expect(brackets(), Colors.white);
    await tester.tapAt(first);
    await tester.pump();
    expect(brackets(), EdnaTheme.orange);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text(belt.name), findsOneWidget);
    expect(find.text('Resource reserves'), findsOneWidget);
    expect(find.text('Major'), findsOneWidget);
    expect(find.text('84,632,000,000,000 Mt'), findsOneWidget);
    expect(find.text('1,162,080 km'), findsOneWidget);
    expect(find.text('Cluster 1'), findsOneWidget);
    expect(find.text('3,897.4081 ls'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tapAt(first);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(first);
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    final scene = _scene(tester);
    expect(scene.focused?.body, star);
    expect(scene.view.distance, lessThan(outer.innerRadiusKm!));
    expect(scene.selected, isNull);
    final point = scene.view.project(
      scene.focused!.equator.p * -1200000,
      clipDepth: false,
    )!;
    expect(scene.pick(point)?.ring, belt);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text(belt.name), findsOneWidget);
    await tester.tap(find.byTooltip('System Map'));
    await tester.pumpAndSettle();
    expect(brackets(), EdnaTheme.orange);
  });

  testWidgets('a shared belt stays between the stars without inventing radii', (
    tester,
  ) async {
    const belt = BodyRing(
      name: 'Test AB A Belt',
      isBelt: true,
      clusters: [BeltCluster(id: 6, name: 'Test AB A Belt Cluster 2')],
    );
    final map = SystemMap(
      name: 'Test',
      bodies: const [
        SystemBody(
          id: 0,
          name: 'Barycentre 0',
          kind: BodyKind.barycentre,
          rings: [belt],
        ),
        SystemBody(
          id: 1,
          name: 'Test A',
          kind: BodyKind.star,
          parents: [BodyParent('Null', 0)],
        ),
        SystemBody(
          id: 2,
          name: 'Test B',
          kind: BodyKind.star,
          parents: [BodyParent('Null', 0)],
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp(home: SystemBodiesPanel(map: map)));
    final icon = find.byType(BeltGlyph);
    final a = tester.getCenter(_glyph('star-1'));
    final b = tester.getCenter(_glyph('star-2'));
    expect(tester.getCenter(icon).dx, greaterThan(a.dx));
    expect(tester.getCenter(icon).dy, inExclusiveRange(a.dy, b.dy));
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.text('Cluster 2'), findsOneWidget);
    expect(find.text('Inner radius'), findsNothing);
    expect(map.knownBodies, 2);
  });

  testWidgets('the stellar glow adds no space before a station or planet', (
    tester,
  ) async {
    for (final station in [false, true]) {
      double? previousGap;
      for (final radius in [1.0, 3.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: SystemBodiesPanel(
              map: SystemMap(
                name: 'Test',
                bodies: [
                  SystemBody(
                    name: 'Test A',
                    id: 0,
                    kind: BodyKind.star,
                    solarRadii: radius,
                  ),
                  _planet(1),
                ],
                stations: [
                  if (station)
                    SystemStation.fromJson({
                      'name': 'Dock',
                      'market_id': 1,
                      'parent_body_id': 0,
                      'station_type': 'Outpost',
                    }),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final star = _glyph('star-0');
        final first = station
            ? find.byKey(const ValueKey('orbit-station-1'))
            : _glyph('planet-1');
        final size = tester.getSize(star).height;
        final zoom = _screenWidth(tester, star) / size;
        final gap =
            (tester.getCenter(first).dx - tester.getCenter(star).dx) / zoom -
            BodyGlyph.discRadius(BodyKind.star, size);
        expect(gap, isPositive);
        if (previousGap != null) expect(gap, closeTo(previousGap, .01));
        previousGap = gap;
      }
    }
  });

  testWidgets('a numbered star shows individually selectable rings', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const inner = BodyRing(name: 'Test A 1 A Ring', type: 'Metallic');
    const outer = BodyRing(name: 'Test A 1 B Ring', type: 'Metal Rich');
    const dwarf = SystemBody(
      id: 1,
      name: 'Test A 1',
      kind: BodyKind.star,
      subType: 'Y (Brown dwarf) Star',
      parents: [BodyParent('Star', 0)],
      rings: [inner, outer],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Test', bodies: const [_star, dwarf]),
        ),
      ),
    );
    final glyph = _glyph('star-1');
    final size = tester.getSize(glyph);
    final radius = BodyGlyph.discRadius(BodyKind.star, size.height);
    expect(size.width, closeTo(4.4 * radius, .01));
    // At the minor axis only the near arc can intercept a tap on the star.
    const tilt = -13.5 * math.pi / 180;
    final near = Offset.fromDirection(tilt + math.pi / 2, .19 * radius);
    expect(BodyGlyph.pickRing(near, dwarf, size.height), inner);
    expect(BodyGlyph.pickRing(-near, dwarf, size.height), isNull);
    for (final (ring, fraction) in [(inner, .36), (outer, .45)]) {
      await tester.tapAt(
        tester.getCenter(glyph) +
            Offset.fromDirection(tilt, _screenWidth(tester, glyph) * fraction),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(tester.widget<BodyGlyph>(glyph).highlightedRing?.name, ring.name);
      expect(find.text(ring.name), findsOneWidget);
    }
  });

  testWidgets(
    'pick rings in either view and use the map below the short card',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const a = BodyRing(
        name: 'Test 1 A Ring',
        type: 'Icy',
        massMt: 123,
        innerRadiusKm: 11000,
        outerRadiusKm: 15000,
      );
      const b = BodyRing(
        name: 'Test 1 B Ring',
        type: 'Rocky',
        innerRadiusKm: 19000,
        outerRadiusKm: 22000,
      );
      Future<void> show(List<BodyRing> rings) => tester.pumpWidget(
        MaterialApp(
          home: SystemBodiesPanel(
            showSurveyProgress: true,
            map: SystemMap(
              name: 'Test',
              bodies: [
                SystemBody(
                  id: 1,
                  name: 'Test 1',
                  kind: BodyKind.planet,
                  radiusKm: 6000,
                  rings: rings,
                ),
              ],
            ),
          ),
        ),
      );
      await show([b, a]);
      final glyph = _glyph('planet-1');
      // Halfway across the first of two schematic bands.
      final point =
          tester.getCenter(glyph) +
          Offset.fromDirection(
            -13.5 * math.pi / 180,
            _screenWidth(tester, glyph) * .35,
          );
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(tester.widget<BodyGlyph>(glyph).highlightedRing, a);
      expect(find.text(a.name), findsOneWidget);
      expect(find.text(b.name), findsNothing);
      expect(find.text('123 Mt'), findsOneWidget);
      expect(find.text('Inner radius'), findsOneWidget);
      expect(find.text('Outer radius'), findsOneWidget);
      expect(find.text('PHYSICAL PROPERTIES'), findsNothing);
      final rect = tester.getRect(details);
      expect(rect.centerRight, const Offset(1280, 360));
      expect(rect.height, lessThan(350));
      expect(find.byKey(const ValueKey('orbit-body-hover')), findsNothing);
      await tester.tap(find.byTooltip('Orrery'));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedRing, a);
      Offset project(double x) => _scene(
        tester,
      ).view.project((x: x, y: 0.0, z: 0.0), clipDepth: false)!;
      await tester.tapAt(project(-20500));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_scene(tester).selectedRing, b);
      expect(find.text(a.name), findsOneWidget);
      await tester.tapAt(project(-20500));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedRing, a);
      expect(find.text(a.name), findsOneWidget);
      await tester.tapAt(project(-20500));
      // A scan during the double-click window must not swallow a single click.
      await tester.pump(const Duration(milliseconds: 80));
      await show([
        a.merge(const BodyRing(name: 'Test 1 A Ring', mapped: true)),
        b,
      ]);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedRing, b);
      expect(find.text(b.name), findsOneWidget);
      expect(find.text(a.name), findsNothing);
      expect(find.text('123 Mt'), findsNothing);
      final updated = b.merge(
        const BodyRing(name: 'Test 1 B Ring', mapped: true),
      );
      await show([a, updated]);
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedRing, updated);
      expect(find.text('Mapped'), findsOneWidget);

      final distance = _scene(tester).view.distance;
      await _wheel(tester, const Offset(1100, 620));
      expect(_scene(tester).view.distance, lessThan(distance));
      expect(find.text(b.name), findsOneWidget);
      await tester.tapAt(project(0));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedRing, isNull);
      expect(_scene(tester).selected?.body.name, 'Test 1');
      expect(find.text('PHYSICAL PROPERTIES'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(_scene(tester).selected, isNull);
      expect(details, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('double click moves the camera without replacing open details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await showSystem(tester);
    await tester.tap(_glyph('star-0'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final title = find.descendant(of: details, matching: find.text(_star.name));
    expect(title, findsOneWidget);

    Future<void> doubleClick(Offset p) async {
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 80));
      expect(title, findsOneWidget);
      await tester.tapAt(p);
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      expect(_scene(tester).selected?.body.id, _star.id);
      expect(_scene(tester).focused?.body.id, 1);
    }

    await doubleClick(tester.getCenter(_glyph('planet-1')));
    await tester.tap(find.byTooltip('Fit system'));
    await tester.pumpAndSettle();
    final scene = _scene(tester);
    final node = scene.positions.keys.singleWhere((node) => node.body.id == 1);
    await doubleClick(
      scene.view.project(scene.positions[node]!, clipDepth: false)!,
    );
    expect(_scene(tester).positions[node], orbitOrigin);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(_scene(tester).selected, isNull);
    expect(_scene(tester).positions[node], orbitOrigin);
    expect(details, findsNothing);
  });

  testWidgets('Orrery cancels pending details on double click or mode change', (
    tester,
  ) async {
    await showSystem(tester);
    await mouseButton(tester, kForwardMouseButton);
    final scene = _scene(tester);
    final node = scene.positions.keys.singleWhere((node) => node.body.id == 1);
    final point = scene.view.project(scene.positions[node]!, clipDepth: false)!;
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_scene(tester).positions[node], orbitOrigin);
    expect(_scene(tester).selected, isNull);
    expect(details, findsNothing);

    await tester.tapAt(
      _scene(tester).view.center,
      kind: PointerDeviceKind.mouse,
    );
    await mouseButton(tester, kBackMouseButton);
    expect(details, findsNothing);
    expect(find.byType(OrreryView), findsNothing);
  });

  testWidgets('both survey lists can focus and refocus without selecting', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SurveyView(
            survey: SystemSurvey(
              system: 'Test',
              honked: true,
              bodyCount: 3,
              bodies: [
                for (final id in [1, 5])
                  SurveyBody(id: id, name: 'Test A $id', scanned: true, bio: 1),
              ],
            ),
            systemMap: SystemMap(
              name: 'Test',
              bodies: [_star, _planet(1), _planet(5)],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mapping = find.byKey(const ValueKey('survey-map-1'));
    final bio = find.byKey(const ValueKey('survey-bio-5'));

    Future<void> doubleClick(Finder row) async {
      await tester.tap(row, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 80));
      expect(details, findsNothing);
      await tester.tap(row, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      expect(_scene(tester).selected, isNull);
    }

    await doubleClick(mapping);
    expect(_scene(tester).focused?.body.id, 1);
    await doubleClick(bio);
    final scene = _scene(tester);
    expect(scene.focused?.body.id, 5);
    expect(scene.positions[scene.focused], orbitOrigin);
    await tester.tap(find.byTooltip('Fit system'));
    await tester.pumpAndSettle();
    expect(_scene(tester).focused, isNull);
    await doubleClick(bio);
    expect(_scene(tester).focused?.body.id, 5);

    await tester.tap(mapping);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final title = find.descendant(of: details, matching: find.text('Test A 1'));
    expect(title, findsOneWidget);
    for (final row in [mapping, bio]) {
      await tester.tap(row);
      await tester.pump(const Duration(milliseconds: 80));
      expect(title, findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      expect(_scene(tester).selected?.body.id, 1);
      expect(_scene(tester).focused?.body.id, row == mapping ? 1 : 5);
    }
  });

  testWidgets('Explore moves the same body and label in both directions', (
    tester,
  ) async {
    const survey = SystemSurvey(
      system: 'Test',
      bodyCount: 1,
      bodies: [SurveyBody(id: 0, name: 'Test A', star: true, scanned: true)],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: const Scaffold(
          body: SurveyView(
            survey: survey,
            systemMap: SystemMap(name: 'Test', bodies: [_star]),
          ),
        ),
      ),
    );
    final diagram = find.byType(SystemOrbits);
    final glyph = find.descendant(
      of: diagram,
      matching: find.byType(BodyGlyph),
    );
    await tester.dragFrom(
      const Offset(290, 350),
      const Offset(-160, 40),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    final origin = tester.getCenter(glyph) - tester.getTopLeft(diagram);
    final caption = find.descendant(of: diagram, matching: find.text('A'));
    final labelTop = tester.getTopLeft(caption).dy - tester.getCenter(glyph).dy;
    final radius = BodyGlyph.discRadius(
      BodyKind.star,
      _screenWidth(tester, glyph),
    );
    final viewport = tester.getSize(diagram);
    expect(viewport, const Size(800, 600));
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pump();
    expect(
      _scene(tester).diagram[_star]!.center,
      offsetMoreOrLessEquals(origin),
    );
    expect(_scene(tester).diagram[_star]!.radius, closeTo(radius, .001));
    const padding = BodyBrackets.diagramStroke;
    expect(
      _scene(tester).diagram[_star]!.brackets.width,
      closeTo(2 * (radius + padding), .001),
    );
    expect(_scene(tester).diagram[_star]!.dimmed, isFalse);

    Offset label(OrreryScene scene) {
      final canvas = TestRecordingCanvas();
      scene.paint(canvas, scene.view.size);
      return canvas.invocations
              .singleWhere((c) => c.invocation.memberName == #drawParagraph)
              .invocation
              .positionalArguments
              .last
          as Offset;
    }

    final below = label(_scene(tester)) - origin;
    expect(below.dx, lessThan(0));
    expect(below.dy, closeTo(labelTop, .001));
    await tester.pump(const Duration(milliseconds: 330));
    final mid = _scene(tester);
    final t = mid.progress;
    expect(t, inExclusiveRange(.2, .8));
    expect(tester.getSize(diagram), viewport);
    expect(mid.view.size, viewport);
    final disc = OrreryDisc.project(mid.view, orbitOrigin, _star)!;
    final moving = Offset.lerp(origin, disc.center, t)!;
    expect(mid.pick(moving)?.node.body, same(_star));
    expect(mid.pick(origin), isNull);
    expect(mid.pick(disc.center), isNull);
    final sliding = label(mid) - moving;
    expect(glyph, findsNothing);
    expect(find.byKey(const ValueKey('survey-hero')), findsOneWidget);
    await tester.pumpAndSettle();
    final end = _scene(tester);
    expect(end.progress, 1);
    expect(end.view.size, mid.view.size);
    final right = label(end) - disc.center;
    expect(right.dx, greaterThan(disc.radius));
    expect(right.dy, lessThan(0));
    expect(sliding.dx, inExclusiveRange(below.dx, right.dx));
    expect(sliding.dy, inExclusiveRange(right.dy, below.dy));

    await tester.tap(find.byTooltip('System Map'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 330));
    expect(_scene(tester).pick(moving)?.node.body, same(_star));
    await tester.pumpAndSettle();
    expect(tester.getCenter(glyph) - tester.getTopLeft(diagram), origin);
    expect(find.byType(OrreryView), findsNothing);
  });

  testWidgets('connections and orbits fade only at the ends of the move', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Test', bodies: [_star, _planet(1)]),
        ),
      ),
    );
    final diagram = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.child is Stack,
    );
    double lineAlpha(Finder view) {
      final canvas = TestRecordingCanvas();
      tester
          .widget<CustomPaint>(view)
          .painter!
          .paint(canvas, tester.getSize(view));
      for (final call in canvas.invocations) {
        if (call.invocation.memberName != #drawPath) continue;
        final pen = call.invocation.positionalArguments.last as Paint;
        // The grid uses a gradient and the two body glyphs use fills.
        if (pen.style == PaintingStyle.stroke && pen.shader == null) {
          return pen.color.a;
        }
      }
      return 0;
    }

    for (final (mode, from, to) in [
      ('Orrery', diagram, _canvas),
      ('System Map', _canvas, diagram),
    ]) {
      final start = lineAlpha(from);
      await tester.tap(find.byTooltip(mode));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(lineAlpha(from), inExclusiveRange(0, start));
      await tester.pump(const Duration(milliseconds: 60));
      expect(lineAlpha(from), 0);
      await tester.pump(const Duration(milliseconds: 460));
      expect(lineAlpha(to), 0);
      await tester.pump(const Duration(milliseconds: 60));
      final incoming = lineAlpha(to);
      await tester.pumpAndSettle();
      expect(incoming, inExclusiveRange(0, lineAlpha(to)));
    }
  });

  testWidgets('Orrery tools slide between Fit and Exploration options', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SurveyView(
          survey: const SystemSurvey(
            system: 'Test',
            address: 123,
            honked: true,
            bodyCount: 2,
          ),
          systemMap: SystemMap(
            name: 'Test',
            address: 123,
            bodies: [_star, _planet(1)],
          ),
        ),
      ),
    );
    Offset center(String name) => tester.getCenter(find.byTooltip(name));
    final fit = center('Fit system');
    final options = center('Exploration options');
    final copy = center('Copy name');
    final slot = copy - fit;
    for (final mode in ['Orrery', 'System Map']) {
      await tester.tap(find.byTooltip(mode));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      expect(center('Fit system'), fit);
      expect(
        center('Exploration options').dx,
        inExclusiveRange(options.dx, options.dx + 2 * slot.dx),
      );
      await tester.pumpAndSettle();
      expect(center('Fit system'), fit);
      if (mode == 'Orrery') {
        expect(center('View from above'), copy);
        expect(center('Focus on a body'), copy + slot);
        expect(center('Copy name'), copy + slot * 2);
        expect(center('Exploration options'), options + slot * 2);
      } else {
        expect(center('Exploration options'), options);
      }
    }
  });

  testWidgets('bottom map controls stay above the left targets in both views', (
    tester,
  ) async {
    const right = ValueKey('right');
    const left = ValueKey('left');
    const summary = ValueKey('header');
    final map = find.byTooltip('System Map');
    final orrery = find.byTooltip('Orrery');
    final fit = find.byTooltip('Fit system');
    await tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Test', bodies: [_star, _planet(1)]),
          topLeft: const SizedBox(
            key: summary,
            width: double.infinity,
            height: 160,
          ),
          bottomLeft: const SizedBox(key: left, width: 110, height: 132),
          bottomRight: const SizedBox(key: right, width: 140, height: 72),
        ),
      ),
    );
    expect(find.text('System Map'), findsNothing);
    expect(find.text('Orrery'), findsNothing);
    Color? iconColor(IconData icon) =>
        tester.widget<Icon>(find.byIcon(icon)).color;
    expect(iconColor(Icons.account_tree_outlined), Colors.white);
    expect(iconColor(Icons.blur_circular), isNull);
    expect(
      tester.getRect(find.byKey(left)),
      const Rect.fromLTWH(12, 456, 110, 132),
    );
    expect(
      tester.getRect(find.byKey(right)),
      const Rect.fromLTWH(648, 516, 140, 72),
    );
    expect(
      tester.widget<SystemOrbits>(find.byType(SystemOrbits)).dimmedAreas,
      unorderedEquals([
        tester.getRect(find.byKey(summary)),
        tester.getRect(find.byKey(left)),
        tester.getRect(find.byKey(right)),
      ]),
    );
    final location = tester.getCenter(orrery);
    final fitLocation = tester.getCenter(fit);
    expect(tester.getCenter(map), const Offset(36, 420));
    expect(tester.getCenter(map).dy, location.dy);
    expect(tester.getCenter(map).dx, lessThan(location.dx));
    expect(
      tester.getTopLeft(fit).dx,
      greaterThan(tester.getTopRight(orrery).dx),
    );
    await tester.tap(orrery);
    await tester.pumpAndSettle();
    expect(iconColor(Icons.account_tree_outlined), isNull);
    expect(iconColor(Icons.blur_circular), Colors.white);
    expect(tester.getCenter(orrery), location);
    expect(tester.getCenter(fit), fitLocation);
    expect(find.byIcon(Icons.info_outline), findsNothing);
    final last = find.byTooltip('Focus on a body');
    final clock = find.byTooltip('Time scale');
    expect(tester.getCenter(last).dy, location.dy);
    expect(tester.getCenter(last).dx, greaterThan(fitLocation.dx));
    expect(tester.getCenter(clock).dy, location.dy);
    expect(tester.getCenter(clock).dx, greaterThan(tester.getCenter(last).dx));

    tester.view.physicalSize = const Size(360, 350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(_scene(tester).view.size.height, 350);
    expect(
      tester.widget<OrreryView>(find.byType(OrreryView)).padding.vertical,
      closeTo(350 * .8, .01),
    );
    expect(
      tester.getTopLeft(map).dy,
      greaterThan(tester.getBottomLeft(find.byKey(summary)).dy),
    );
    expect(tester.getCenter(last).dy, tester.getCenter(clock).dy);
    expect(
      tester.getBottomLeft(last).dy,
      lessThan(tester.getTopLeft(find.byKey(right)).dy),
    );
    await tester.tap(clock);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 day per second'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final resume = find.byTooltip('Return to real time');
    expect(tester.getTopRight(resume).dx, lessThanOrEqualTo(360 - 12));
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(resume, findsNothing);
    await tester.tap(map);
    await tester.pumpAndSettle();
    expect(find.byType(OrreryView), findsNothing);
  });

  testWidgets(
    'a tall right list leaves both cameras, toolbar and prediction in place',
    (tester) async {
      const prediction = ValueKey('prediction');
      const right = ValueKey('right');
      Future<void> show(double height, {bool left = true}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SystemBodiesPanel(
              map: SystemMap(name: 'Test', bodies: [_star, _planet(1)]),
              notice: const SizedBox(key: prediction, width: 180, height: 75),
              bottomLeft: left ? const SizedBox(width: 180, height: 64) : null,
              bottomRight: SizedBox(key: right, width: 360, height: height),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      final mode = find.byTooltip('System Map');
      final notice = find.byKey(prediction);
      await show(40);
      final initial = tester.getRect(mode);
      final bounds = tester.getRect(notice);
      final star = _glyph('star-0');
      final starCenter = tester.getCenter(star);
      expect(bounds.bottom, initial.top - 12);
      await show(300);
      expect(tester.getRect(mode), initial);
      expect(tester.getRect(notice), bounds);
      expect(tester.getCenter(star), starCenter);
      await tester.tap(find.byTooltip('Orrery'));
      await tester.pumpAndSettle();
      expect(tester.getRect(mode), initial);
      expect(tester.getRect(notice), bounds);
      expect(
        tester.getTopRight(find.byTooltip('Time scale')).dx,
        lessThan(tester.getTopLeft(find.byKey(right)).dx),
      );
      final view = _scene(tester).view;
      await show(40);
      expect(_scene(tester).view.center, view.center);
      expect(_scene(tester).view.distance, view.distance);
      await show(300, left: false);
      final orbits = tester.widget<SystemOrbits>(find.byType(SystemOrbits));
      expect(orbits.dimmedAreas, [tester.getRect(find.byKey(right))]);
      expect(view.center.dy, 300 - (64 + 12) / 2);
      expect(_scene(tester).view.center, const Offset(400, 300));
      expect(tester.getBottomLeft(mode).dy, 600 - 12);
      expect(tester.getBottomLeft(notice).dy, tester.getTopLeft(mode).dy - 12);
    },
  );

  testWidgets('survey lists dim the bodies but leave the grid intact', (
    tester,
  ) async {
    const snapshot = ValueKey('map');
    const area = Rect.fromLTWH(40, 100, 440, 300);
    for (final orrery in [false, true]) {
      Future<List<int>> pixels(bool dim) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RepaintBoundary(
                key: snapshot,
                child: ColoredBox(
                  color: Colors.black,
                  child: SystemOrbits(
                    system: 'Test',
                    bodies: const [_star],
                    orrery: orrery,
                    dimmedAreas: dim ? const [area] : const [],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final center = orrery
            ? _scene(tester).view.center
            : tester.getCenter(_glyph('star-0'));
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(snapshot),
        );
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final data = (await image.toByteData())!;
            return [
              data.getUint8(
                4 * (center.dy.floor() * image.width + center.dx.floor()),
              ),
              // Sample blue grid lines behind the left portion of the same list.
              for (var x = 64; x < 220; x++)
                data.getUint8(4 * (300 * image.width + x) + 2),
            ];
          } finally {
            image.dispose();
          }
        }))!;
      }

      final clear = await pixels(false);
      final dimmed = await pixels(true);
      expect(dimmed.first, inExclusiveRange(0, clear.first ~/ 2));
      expect(clear.skip(1).any((pixel) => pixel > 0), isTrue);
      expect(dimmed.skip(1), orderedEquals(clear.skip(1)));
    }
  });

  testWidgets('side labels clear the previous moon column at every zoom', (
    tester,
  ) async {
    const name = 'Long named moon';
    final bodies = [
      _star,
      _planet(1),
      _planet(2),
      for (final (id, parent, label) in [
        (3, 1, 'Inner'),
        (4, 2, name),
        (5, 2, 'Outer'),
      ])
        SystemBody(
          id: id,
          name: label,
          kind: BodyKind.planet,
          parents: [BodyParent('Planet', parent), const BodyParent('Star', 0)],
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Test', bodies: bodies),
        ),
      ),
    );
    final label = find.text(name);
    final moon = _glyph('planet-4');
    final anchor = tester.getCenter(moon);
    final width = _screenWidth(tester, label);
    final diameter = _screenWidth(tester, moon);
    final diagram = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.child is Stack,
    );
    void check() {
      final canvas = TestRecordingCanvas();
      final size = tester.getSize(diagram);
      tester.widget<CustomPaint>(diagram).painter!.paint(canvas, size);
      final path = canvas.invocations.singleWhere(
        (call) => call.invocation.memberName == #drawPath,
      );
      final paint = path.invocation.positionalArguments.last as Paint;
      final scale = _screenWidth(tester, diagram) / size.width;
      expect(paint.strokeWidth * scale, closeTo(OrreryScene.orbitWidth, .001));
      expect(_screenWidth(tester, label), closeTo(width, .01));
      expect(tester.getCenter(moon), offsetMoreOrLessEquals(anchor));
      expect(
        tester.getTopLeft(label).dx,
        greaterThan(tester.getTopRight(_glyph('planet-3')).dx),
      );
      final edge =
          anchor.dx -
          BodyGlyph.discRadius(BodyKind.planet, _screenWidth(tester, moon));
      expect(
        edge - tester.getTopRight(label).dx,
        closeTo(3 * BodyBrackets.diagramStroke, .01),
      );
    }

    check();
    await _wheel(tester, anchor);
    expect(_screenWidth(tester, moon), greaterThan(diameter));
    check();
  });

  testWidgets('fit a long row, zoom around the cursor, reverse and reset', (
    tester,
  ) async {
    const padding = EdgeInsets.fromLTRB(12, 88, 12, 26);
    // Measure the real labels, since the square test glyphs cannot fit.
    await tester.runAsync(
      () => (FontLoader(
        EdnaTheme.bodyFontFamily,
      )..addFont(rootBundle.load('assets/fonts/Sintony-Regular.ttf'))).load(),
    );
    final bodies = [_star, for (var i = 1; i <= 25; i++) _planet(i)];
    await tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Test', bodies: bodies),
          contentPadding: padding,
        ),
      ),
    );
    final star = _glyph('star-0'), last = _glyph('planet-25');
    final start = tester.getCenter(star);
    final end = tester.getCenter(last);
    expect(start.dx, greaterThan(padding.left));
    expect(end.dx, lessThan(800 - padding.right));
    expect(end.dx - start.dx, greaterThan(650));
    expect(
      end.dy,
      lessThan(tester.getTopLeft(find.byTooltip('Fit system')).dy),
    );
    expect(find.byType(Scrollbar), findsNothing);
    expect(_screenWidth(tester, star), lessThan(tester.getSize(star).width));
    await _wheel(tester, const Offset(400, 300));
    final before = tester.getCenter(star);
    expect(before.dx, lessThan(0));
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    final mid = _scene(tester);
    expect(mid.diagram[_star]!.center, offsetMoreOrLessEquals(before));
    expect(mid.view.size, const Size(800, 600));
    await tester.tap(find.byTooltip('System Map'));
    await tester.pump();
    expect(_scene(tester).progress, closeTo(mid.progress, .001));
    await tester.pumpAndSettle();
    expect(tester.getCenter(star), offsetMoreOrLessEquals(before));
    await tester.tap(find.byTooltip('Fit system'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(star), offsetMoreOrLessEquals(start));
  });

  testWidgets('only the default view follows new scans and overlay heights', (
    tester,
  ) async {
    Future<void> show(
      int planets, {
      double? left,
      double? right,
      double header = 110,
    }) => tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(
            name: 'Test',
            bodies: [_star, for (var i = 1; i <= planets; i++) _planet(i)],
          ),
          topLeft: SizedBox(height: header, width: 200),
          contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          bottomLeft: left == null ? null : SizedBox(width: 120, height: left),
          bottomRight: right == null
              ? null
              : SizedBox(
                  key: const ValueKey('right'),
                  width: 180,
                  height: right,
                ),
        ),
      ),
    );
    final star = _glyph('star-0');
    Offset center() => tester.getCenter(star);
    await show(0);
    final start = center();
    expect(start.dx, closeTo(400, .01));
    expect(_screenWidth(tester, star), 2 * tester.getSize(star).width);
    SystemOrbits diagram() =>
        tester.widget<SystemOrbits>(find.byType(SystemOrbits));
    expect(diagram().padding.bottom, 28);
    expect(diagram().dimmedAreas, [const Rect.fromLTWH(12, 12, 200, 110)]);
    final fit = find.byTooltip('Fit system');
    expect(tester.getCenter(fit).dy, 600 - 12 - 24);
    await show(0, left: 90);
    expect(diagram().padding.bottom, 28 + 12 + 90);
    expect(tester.getCenter(fit).dy, 600 - 12 - 24 - 102);
    expect(center(), start);
    await tester.pump(const Duration(milliseconds: 160));
    expect(center().dy, inExclusiveRange(start.dy - 51, start.dy));
    await tester.pumpAndSettle();
    expect(center().dy, closeTo(start.dy - 51, .01));

    // Both overlays dim their own areas, but only the left one affects fit.
    final leftPadding = diagram().padding;
    await show(0, left: 90, right: 900);
    await tester.pumpAndSettle();
    expect(diagram().padding, leftPadding);
    expect(_screenWidth(tester, star), 2 * tester.getSize(star).width);
    final panel = find.byKey(const ValueKey('right'));
    expect(tester.getBottomRight(panel), const Offset(788, 588));
    expect(tester.getTopLeft(panel).dy, lessThan(tester.getTopLeft(fit).dy));
    expect(tester.getCenter(fit).dy, 600 - 12 - 24 - 102);

    await show(0, left: 900);
    await tester.pumpAndSettle();
    final map = diagram();
    expect(600 - map.padding.vertical, closeTo(600 * .2, .01));
    // The fixed-size label and star fit together at the maximum zoom.
    final radius = BodyGlyph.discRadius(
      BodyKind.star,
      _screenWidth(tester, star),
    );
    final label = find.descendant(
      of: find.byKey(const ValueKey('orbit-body-star-0')),
      matching: find.byType(Text),
    );
    final topGap = center().dy - radius - map.padding.top;
    final bottomGap = 600 - map.padding.bottom - tester.getBottomLeft(label).dy;
    expect(topGap, greaterThanOrEqualTo(-.01));
    expect(topGap, closeTo(bottomGap, .01));
    expect(_screenWidth(tester, star), 2 * tester.getSize(star).width);

    await show(0, left: 90, right: 40);
    await tester.pumpAndSettle();
    expect(tester.getSize(panel).height, 40);
    expect(tester.getBottomRight(panel), const Offset(788, 588));
    expect(center().dy, closeTo(start.dy - 51, .01));
    await show(0, header: 160);
    await tester.pumpAndSettle();
    expect(center().dy, closeTo(start.dy + 25, .01));
    await show(2);
    await tester.pumpAndSettle();
    expect(center().dx, lessThan(start.dx));
    await tester.dragFrom(
      const Offset(280, 300),
      const Offset(-80, 35),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    final panned = center();
    await show(2, right: 140);
    await tester.pumpAndSettle();
    expect(tester.getCenter(fit).dy, 600 - 12 - 24);
    expect(center(), offsetMoreOrLessEquals(panned));
    await _wheel(tester, const Offset(420, 270));
    final manual = center();
    await show(14, left: 80, right: 40);
    await tester.pumpAndSettle();
    expect(center(), offsetMoreOrLessEquals(manual));
    await tester.tap(find.byTooltip('Fit system'));
    await tester.pumpAndSettle();
    expect(center().dx, lessThan(manual.dx));
    await show(0);
    await tester.pumpAndSettle();
    expect(center(), offsetMoreOrLessEquals(start));
  });

  testWidgets('partial scans stay honest on the same canvas', (tester) async {
    const unknown = SystemBody(
      id: 2,
      name: 'Test A 2',
      kind: BodyKind.planet,
      parents: [BodyParent('Star', 0)],
    );
    final planet = _planet(1);
    await tester.pumpWidget(
      MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Test', bodies: [_star, planet, unknown]),
          showSurveyProgress: true,
          surveyBodies: const [
            SurveyBody(id: 1, name: 'Test A 1', mapped: true),
          ],
        ),
      ),
    );
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final scene = _scene(tester);
    expect(scene.movingBodies, unorderedEquals([_star, planet]));
    expect(scene.diagram[_star]!.dimmed, isFalse);
    expect(scene.diagram[planet]!.labelStyle.color, EdnaTheme.ok);
    expect(find.byKey(const ValueKey('orbit-body-planet-2')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('orbit-body-planet-2')), findsNothing);
    expect(tester.getSize(_canvas), const Size(800, 600));
  });
}

Finder _glyph(String key) => find.descendant(
  of: find.byKey(ValueKey('orbit-body-$key')),
  matching: find.byType(BodyGlyph),
);

Future<void> _wheel(WidgetTester tester, Offset position) async {
  await tester.sendEventToBinding(
    PointerScrollEvent(position: position, scrollDelta: const Offset(0, -320)),
  );
  await tester.pumpAndSettle();
}
