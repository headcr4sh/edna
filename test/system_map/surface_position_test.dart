import 'dart:math' as math;

import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/surface_details.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final epoch = DateTime.utc(2026);
const sun = SystemBody(id: 0, name: 'Test', kind: BodyKind.star, solarRadii: 1);
SystemBody planet(
  double? rotation, {
  double year = 2,
  double tilt = 0,
  double eccentricity = 0,
}) => SystemBody(
  id: 1,
  name: 'Test 1',
  kind: BodyKind.planet,
  landable: true,
  radiusKm: 6000,
  parents: const [BodyParent('Star', 0)],
  semiMajorAxisAu: 1,
  axialTilt: tilt,
  eccentricity: eccentricity,
  orbitalInclination: 0,
  argumentOfPeriapsis: 0,
  ascendingNode: 0,
  meanAnomaly: 0,
  anomalyEpoch: epoch,
  orbitalPeriodDays: year,
  rotationPeriodDays: rotation,
);

SurfaceSpot noon(SystemBody body) => (
  body: body,
  latitude: 0.0,
  longitude:
      -90 - rotationAngle(body.rotationPeriodDays, epoch) * 180 / math.pi,
);

void main() {
  SurfaceSun sky(double rotation) {
    final body = planet(rotation);
    return SurfaceSun.forSpot(
      SystemMap(name: 'Test', bodies: [sun, body]),
      noon(body),
    ).single;
  }

  test('rise and set follow a solar day, including retrograde motion', () {
    for (final rotation in [1.0, -1.0]) {
      final source = sky(rotation);
      final day = Duration(
        seconds: (86400 / (1 / rotation - .5).abs()).round(),
      );
      expect(source.at(epoch)!.elevation, closeTo(90, .00001));
      final events = source.events(epoch);
      expect(
        events.set!.difference(epoch.add(day ~/ 4)).inSeconds.abs(),
        lessThanOrEqualTo(2),
      );
      expect(
        events.rise!.difference(epoch.add(day * 3 ~/ 4)).inSeconds.abs(),
        lessThanOrEqualTo(2),
      );
      expect(
        source.at(events.rise!)!.azimuth,
        closeTo(rotation > 0 ? 90 : 270, .01),
      );
    }
  });

  test(
    'synchronous rotation and missing rotation produce no invented events',
    () {
      final events = sky(2).events(epoch);
      expect(events.rise, isNull);
      expect(events.set, isNull);
      expect(events.until, isNull);
      final p = planet(null);
      expect(
        SurfaceSun.forSpot(SystemMap(name: 'Test', bodies: [sun, p]), noon(p)),
        isEmpty,
      );
    },
  );

  test('a slow solar day can put both events years away', () {
    // One extra spin per 1,000 orbits, each lasting two days.
    final source = sky(2000 / 1001);
    final events = source.events(epoch);
    expect(events.until, isNull);
    expect(events.set!.difference(epoch).inSeconds, closeTo(500 * 86400, 1));
    expect(events.rise!.difference(epoch).inSeconds, closeTo(1500 * 86400, 1));
  });

  test(
    'synchronous eccentric orbits can have permanent day and twilight crossings',
    () {
      final body = planet(240, year: 240, eccentricity: .2, tilt: 12);
      final map = SystemMap(name: 'Test', bodies: [sun, body]);
      final day = noon(body);
      SurfaceSun at(double offset) => SurfaceSun.forSpot(map, (
        body: body,
        latitude: 0.0,
        longitude: day.longitude + offset,
      )).single;
      for (final offset in [0.0, 180.0]) {
        final events = at(offset).events(epoch);
        expect(events.rise, isNull);
        expect(events.set, isNull);
        expect(events.until, isNull);
      }
      final dusk = at(95);
      final events = dusk.events(epoch);
      expect(events.rise, isNotNull);
      expect(events.set!.difference(epoch).inDays, greaterThan(30));
      for (final (t, sign) in [(events.rise!, 1), (events.set!, -1)]) {
        const dt = Duration(seconds: 2);
        expect(dusk.at(t.subtract(dt))!.elevation * sign, lessThan(0));
        expect(dusk.at(t.add(dt))!.elevation * sign, greaterThan(0));
      }
    },
  );

  test('an unfinished search on a nearly synchronous orbit is not Never', () {
    final body = planet(2.000001, year: 2, eccentricity: .1);
    final source = SurfaceSun.forSpot(
      SystemMap(name: 'Test', bodies: [sun, body]),
      noon(body),
    ).single;
    final events = source.events(epoch);
    expect(events.until, isNotNull);
    expect(events.until!.isAfter(epoch), isTrue);
    expect(events.rise, isNull);
    expect(events.set, isNull);
  });

  test('a tilted pole has seasons even with a very fast spin', () {
    final body = planet(.01, year: 400, tilt: 25);
    final polar = SurfaceSun.forSpot(
      SystemMap(name: 'Test', bodies: [sun, body]),
      (body: body, latitude: 90.0, longitude: 0.0),
    ).single;
    final events = polar.events(epoch.add(const Duration(days: 2)));
    expect(events.rise!.difference(epoch).inSeconds, closeTo(200 * 86400, 1));
    expect(events.set!.difference(epoch).inSeconds, closeTo(400 * 86400, 1));
  });

  test('the search can skip thousands of rotations during polar night', () {
    final body = planet(.01, year: 400, tilt: 25);
    final sky = SurfaceSun.forSpot(
      SystemMap(name: 'Test', bodies: [sun, body]),
      (body: body, latitude: 80.0, longitude: 0.0),
    ).single;
    final start = epoch.add(const Duration(days: 100));
    expect(sky.at(start)!.elevation, isNegative);
    final events = sky.events(start);
    expect(events.rise!.difference(start).inDays, inInclusiveRange(72, 74));
    expect(events.set!.isAfter(events.rise!), isTrue);
    expect(events.set!.difference(events.rise!).inSeconds, lessThan(864));
  });

  test('a moon locked to its planet can still see the sun rise and set', () {
    final parent = planet(1, year: 400);
    final moon = SystemBody(
      id: 2,
      name: 'Test 1 a',
      kind: BodyKind.planet,
      parents: const [BodyParent('Planet', 1)],
      semiMajorAxisAu: .001,
      eccentricity: 0,
      orbitalInclination: 0,
      argumentOfPeriapsis: 0,
      ascendingNode: 0,
      meanAnomaly: 0,
      anomalyEpoch: epoch,
      orbitalPeriodDays: 5,
      rotationPeriodDays: 5,
    );
    final sky = SurfaceSun.forSpot(
      SystemMap(name: 'Test', bodies: [sun, parent, moon]),
      noon(moon),
    ).single;
    final events = sky.events(epoch);
    expect(events.set!.difference(epoch).inDays, 1);
    expect(events.rise!.difference(epoch).inDays, 3);
  });

  testWidgets('a constant solar elevation shows Never for both events', (
    tester,
  ) async {
    final body = planet(2);
    final clock = ValueNotifier(epoch);
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SurfaceDetails(
            map: SystemMap(name: 'Test', bodies: [sun, body]),
            spot: noon(body),
            clock: clock,
          ),
        ),
      ),
    );
    expect(find.text('Never'), findsNWidgets(2));
  });

  test(
    'each positioned star has its own horizon, black holes are excluded',
    () {
      final body = planet(1);
      SystemBody companion(int id, String type) => SystemBody(
        id: id,
        name: 'Test $id',
        kind: BodyKind.star,
        subType: type,
        parents: const [BodyParent('Star', 0)],
        semiMajorAxisAu: 20,
        eccentricity: 0,
        orbitalInclination: 0,
        argumentOfPeriapsis: 0,
        ascendingNode: 0,
        meanAnomaly: 0,
        anomalyEpoch: epoch,
        orbitalPeriodDays: 1000,
      );
      final stars = SurfaceSun.forSpot(
        SystemMap(
          name: 'Test',
          bodies: [sun, body, companion(2, 'K'), companion(3, 'Black Hole')],
        ),
        noon(body),
      ).toList();
      expect(stars, hasLength(2));
      expect(stars.first.at(epoch)!.elevation, closeTo(90, .001));
      expect(stars.last.at(epoch)!.elevation, closeTo(-90, .001));
      final distant = stars.last.events(epoch);
      expect(distant.rise!.isBefore(distant.set!), isTrue);
      expect(stars.last.at(distant.rise!)!.elevation, closeTo(0, .01));
    },
  );

  testWidgets(
    'open a surface bookmark, select another position and use its menu',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final p = planet(1);
      final session = SessionStorage();
      final old = session.bookmarks;
      addTearDown(() => session.bookmarksPart.bookmarks = old);
      session.bookmarksPart.bookmarks = const [
        Bookmark(
          id: 'a',
          systemAddress: '123',
          body: 'Test 1',
          bodyId: 1,
          latitude: 20,
          longitude: 10,
          customName: 'Hill',
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: EdnaTheme.darkTheme,
          home: Scaffold(
            body: SystemBodiesPanel(
              map: SystemMap(name: 'Test', address: 123, bodies: [sun, p]),
              bodyRequest: const BodyRequest(
                'Test 1',
                bodyId: 1,
                position: (latitude: 20, longitude: 10),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SURFACE POSITION'), findsOneWidget);
      expect(find.text('Radius'), findsOneWidget);
      expect(find.byKey(const ValueKey('body-bookmark')), findsOneWidget);
      expect(find.text('Time'), findsNothing);
      expect(find.text('Sunrise'), findsOneWidget);
      expect(find.text('Sunset'), findsOneWidget);
      final scene = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<OrreryScene>()
          .first;
      final center = scene.view.center;
      expect(find.byType(FacilityMarker), findsOneWidget);
      final pin = tester.widget<FacilityMarker>(find.byType(FacilityMarker));
      expect(pin.pin!.name, 'Hill');
      final sprite = await tester.runAsync(pin.spriteImage);
      sprite!.dispose();
      await tester.tapAt(
        center + const Offset(45, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final selected = tester
          .widget<SurfaceDetails>(find.byType(SurfaceDetails))
          .spot;
      expect(selected.longitude, isNot(closeTo(10, .1)));
      expect(find.byType(FacilityMarker), findsNWidgets(2));
      Future<void> checkMenu(Offset where, List<String> expected) async {
        await tester.tapAt(
          where,
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        final labels = find.descendant(
          of: find.byType(PopupMenuItem<VoidCallback>),
          matching: find.byType(Text),
        );
        expect(
          tester.widgetList<Text>(labels).map((text) => text.data),
          expected,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
      }

      await checkMenu(center, ['Copy coordinates', 'Remove Bookmark']);
      await checkMenu(center + const Offset(45, 0), [
        'Copy coordinates',
        'Add Bookmark',
      ]);
      await checkMenu(center - const Offset(45, 0), [
        'Focus in Orrery',
        'Copy name',
        'Add Bookmark',
      ]);
      await tester.tapAt(center, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SurfaceDetails>(find.byType(SurfaceDetails))
            .spot
            .longitude,
        closeTo(10, .1),
      );
      final point = center + const Offset(-45, 0);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SurfaceDetails>(find.byType(SurfaceDetails))
            .spot
            .longitude,
        closeTo(10, .1),
      );
    },
  );
}
