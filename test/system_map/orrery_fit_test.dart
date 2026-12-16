import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const radius = 150000000.0;
  const padding = EdgeInsets.fromLTRB(12, 72, 36, 24);
  test('the overview opens the largest drawable orbital plane', () {
    final camera = OrbitCamera(galacticBounds: false);
    addTearDown(camera.dispose);
    for (final inclination in [0.0, -48.0, 90.0, 135.0, 180.0]) {
      final model = OrreryModel(
        SystemMap(
          name: 'Test',
          bodies: [
            const SystemBody(id: 0, name: 'Test', kind: BodyKind.star),
            for (var id = 1; id <= 3; id++)
              SystemBody(
                id: id,
                name: 'Test $id',
                kind: BodyKind.planet,
                // The last path has no known centre as body 2 is undated.
                parents: [
                  id == 3
                      ? const BodyParent('Planet', 2)
                      : const BodyParent('Star', 0),
                ],
                semiMajorAxisAu: id.toDouble(),
                eccentricity: 0,
                ascendingNode: 123,
                orbitalInclination: id == 2 ? inclination : 17,
                argumentOfPeriapsis: 91,
              ),
          ],
        ),
      );
      if (inclination == 0 || inclination == 180) {
        expect(model.overviewAzimuth, -.32);
        continue;
      }
      camera.fitSphere(
        orbitOrigin,
        model.primary!.span,
        const Size(800, 600),
        azimuth: model.overviewAzimuth,
        elevation: .74,
        animate: false,
      );
      final normal = model.primary!.children.last.orbit!.normal;
      final tilt = math.acos(normal.y.abs());
      expect(
        normal.dot(camera.position).abs() / camera.distance,
        closeTo(math.sin(camera.elevation + tilt), 1e-10),
      );
    }
  });

  test('a change of centre alone glides across the full viewport', () {
    const size = Size(900, 600);
    final camera = OrbitCamera(galacticBounds: false);
    addTearDown(camera.dispose);
    void fit(EdgeInsets insets, {bool animate = true}) => camera.fitSphere(
      orbitOrigin,
      radius,
      size,
      azimuth: 0,
      elevation: .74,
      animate: animate,
      padding: insets,
    );
    fit(const EdgeInsets.only(top: 120), animate: false);
    final pose = camera.pose;
    fit(const EdgeInsets.only(bottom: 120));
    expect(camera.centering, isTrue);
    expect(camera.view(size).center, const Offset(450, 360));
    camera.advanceFocus(.25);
    expect(camera.view(size).center, const Offset(450, 300));
    expect(camera.view(size).size, size);
    // Another scan inside the same bounds must not restart the transition.
    fit(const EdgeInsets.only(bottom: 120));
    camera.advanceFocus(.25);
    expect(camera.view(size).center, const Offset(450, 240));
    expect(camera.pose, pose);
  });

  for (final size in [const Size(920, 420), const Size(360, 630)]) {
    test('the complete sphere fits the padded Orrery at $size', () {
      final camera = OrbitCamera(galacticBounds: false);
      addTearDown(camera.dispose);
      camera.fitSphere(
        orbitOrigin,
        radius,
        size,
        azimuth: 0,
        elevation: 0,
        animate: false,
        padding: padding,
      );
      final view = camera.view(size);
      final area = padding.deflateRect(Offset.zero & size);
      expect(view.project(orbitOrigin), area.center);

      // With the eye on the negative Z axis, the silhouette lies slightly
      // in front of the sphere's equator. Check all four tangent points.
      final z = -radius * radius / view.distance;
      final r = math.sqrt(radius * radius - z * z);
      for (final axis in [
        const Offset(1, 0),
        const Offset(-1, 0),
        const Offset(0, 1),
        const Offset(0, -1),
      ]) {
        final limb = view.project((x: axis.dx * r, y: -axis.dy * r, z: z));
        expect(
          limb,
          offsetMoreOrLessEquals(
            area.center + axis * (area.shortestSide / 2),
            epsilon: .001,
          ),
        );
      }

      camera.rotate(.5, .7);
      camera.zoom(.1, size);
      final closer = camera.view(size);
      expect(closer.project(orbitOrigin), area.center);
      final cursor = area.center + const Offset(22, 16);
      final grid = camera.gridPoint(cursor, size)!;
      expect(
        closer.project(grid),
        offsetMoreOrLessEquals(cursor, epsilon: .001),
      );
    });
  }

  test('tilted eccentric orbits and their moons fit at every phase', () {
    const size = Size(900, 460);
    final map = SystemMap(
      name: 'Test',
      bodies: [
        const SystemBody(id: 0, name: 'Test', kind: BodyKind.star),
        for (final moon in [false, true])
          SystemBody(
            id: moon ? 2 : 1,
            name: moon ? 'Test 1 a' : 'Test 1',
            kind: BodyKind.planet,
            parents: [
              moon
                  ? const BodyParent('Planet', 1)
                  : const BodyParent('Star', 0),
            ],
            semiMajorAxisAu: moon ? .05 : 1,
            eccentricity: moon ? .3 : .65,
            orbitalInclination: moon ? 50 : 8,
            ascendingNode: 0,
            argumentOfPeriapsis: 0,
            orbitalPeriodDays: moon ? 9 : 180,
            meanAnomaly: 0,
            anomalyEpoch: DateTime.utc(2026),
          ),
      ],
    );
    final root = OrreryModel(map).primary!;
    final camera = OrbitCamera(galacticBounds: false);
    addTearDown(camera.dispose);
    camera.fitSphere(
      orbitOrigin,
      root.span,
      size,
      azimuth: 0,
      elevation: .74,
      animate: false,
      padding: padding,
      extent: root.extent,
    );
    final area = padding.deflateRect(Offset.zero & size);
    final view = camera.view(size);
    final planet = root.children.single;
    final moon = planet.children.single;
    var closest = double.infinity;
    for (var i = 0; i < 180; i++) {
      final parent = planet.orbit!.at(i * math.pi / 90);
      for (var j = 0; j < 90; j++) {
        final position = parent + moon.orbit!.at(j * math.pi / 45);
        final p = view.project(position, clipDepth: false)!;
        closest = math.min(
          closest,
          [
            p.dx - area.left,
            area.right - p.dx,
            p.dy - area.top,
            area.bottom - p.dy,
          ].reduce(math.min),
        );
      }
    }
    expect(closest, inInclusiveRange(-.001, .1));
  });

  test('the overview and body focus include measured rings and belts', () {
    final planet = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      parents: const [BodyParent('Star', 0)],
      radiusKm: 50000,
      semiMajorAxisAu: 1,
      eccentricity: 0,
      orbitalInclination: 12,
      axialTilt: 18,
      ascendingNode: 0,
      argumentOfPeriapsis: 0,
      orbitalPeriodDays: 180,
      meanAnomaly: 0,
      anomalyEpoch: DateTime.utc(2026),
      rings: const [
        BodyRing(name: 'B Ring', innerRadiusKm: 90000, outerRadiusKm: 140000),
        BodyRing(name: 'A Ring', innerRadiusKm: 65000, outerRadiusKm: 80000),
        BodyRing(name: 'C Ring', outerRadiusKm: 200000),
        BodyRing(
          name: 'Belt',
          innerRadiusKm: 250000,
          outerRadiusKm: 300000,
          isBelt: true,
        ),
      ],
    );
    final root = OrreryModel(
      SystemMap(
        name: 'Test',
        bodies: [
          const SystemBody(id: 0, name: 'Test', kind: BodyKind.star),
          planet,
        ],
      ),
    ).primary!;
    final node = root.children.single;
    expect(node.focusSpan, 300000);
    expect(node.orbitSpan, planet.semiMajorAxisKm! + 300000);
    expect(root.span, node.orbitSpan);
    expect(root.extent(OrbitAxes.reference.p), closeTo(root.span, .001));
    // Orbital inclination plus axial tilt places the equator at 30 degrees.
    expect(node.extent(OrbitAxes.reference.normal), closeTo(150000, .001));
    expect(node.extent(node.equator.normal), closeTo(50000, .001));
  });

  test('oversized insets fall back to the original framing', () {
    final camera = OrbitCamera(galacticBounds: false);
    addTearDown(camera.dispose);
    const size = Size(400, 60);
    void fit(EdgeInsets? insets) => camera.fitSphere(
      orbitOrigin,
      radius,
      size,
      azimuth: 0,
      elevation: 0,
      animate: false,
      padding: insets,
    );
    fit(null);
    final original = camera.distance;
    fit(padding);
    expect(camera.distance, original);
    expect(camera.view(size).center, size.center(Offset.zero));
    fit(EdgeInsets.zero);
    expect(camera.distance, lessThan(original));
  });
}
