import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_path.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = Size(800, 600);

ViewProjection _view(double distance, {double elevation = math.pi / 2}) =>
    OrbitCamera(
      galacticBounds: false,
      pose: (
        focus: orbitOrigin,
        azimuth: 0.0,
        elevation: elevation,
        distance: distance,
      ),
    ).view(_size);

KeplerOrbit _orbit([double eccentricity = 0]) => KeplerOrbit.fromBody(
  SystemBody(
    id: 2,
    name: 'Test 2',
    kind: BodyKind.planet,
    semiMajorAxisAu: 1,
    eccentricity: eccentricity,
    orbitalInclination: 0,
    argumentOfPeriapsis: 0,
    ascendingNode: 0,
  ),
)!;

void main() {
  test('an undated orbit is pickable along the track, not in its interior', () {
    final orbit = _orbit();
    final view = _view(4 * orbit.a);
    final arc = OrreryPath(view, orbitOrigin, orbit);
    final point = view.project(orbit.at(.61), clipDepth: false)!;
    final normal = Offset.fromDirection(
      (point - _size.center(Offset.zero)).direction,
    );
    expect(orbit.timed, isFalse);
    expect(arc.distanceTo(point, 5), closeTo(0, .01));
    expect(arc.distanceTo(point + normal * 3, 5), closeTo(3, .01));
    expect(arc.distanceTo(point - normal * 4, 5), closeTo(4, .01));
    expect(arc.distanceTo(point + normal * 6, 5), double.infinity);
    expect(arc.distanceTo(_size.center(Offset.zero), 5), double.infinity);
  });

  test('projected arcs follow the inclined eccentric orbit', () {
    final orbit = _orbit(.72);
    final view = _view(2.3 * orbit.a, elevation: .45);
    final arc = OrreryPath(view, orbitOrigin, orbit);
    var tested = 0;
    for (var i = 0; i < 64; i++) {
      final point = view.project(orbit.at(i * math.pi / 32), clipDepth: false);
      if (point == null) continue;
      expect(arc.distanceTo(point, 4), closeTo(0, .01));
      tested++;
    }
    expect(tested, greaterThan(8));
  });

  test('an edge-on orbit clips behind the eye', () {
    final orbit = _orbit();
    final view = _view(orbit.a / 2, elevation: 0);
    final center = _size.center(Offset.zero);
    final arc = OrreryPath(view, orbitOrigin, orbit);
    expect(arc.distanceTo(center, 5), closeTo(0, .01));
    expect(arc.distanceTo(center.translate(65, -3), 5), closeTo(3, .01));
    final behind = OrreryPath(view, (x: 0, y: 0, z: -2 * orbit.a), orbit);
    expect(behind.path.computeMetrics(), isEmpty);
    expect(behind.distanceTo(center, 5), double.infinity);
  });

  test('a close-up of a distant planet retains only nearby orbit arcs', () {
    final orbit = _orbit();
    final view = _view(8000);
    final arc = OrreryPath(view, orbitOrigin - orbit.at(1.6), orbit);
    final center = _size.center(Offset.zero);
    expect(arc.distanceTo(center, 5), closeTo(0, .01));
    expect(arc.distanceTo(center.translate(0, 10), 5), double.infinity);
    expect(arc.path.getBounds().longestSide, lessThan(_size.width * 6));
  });
}
