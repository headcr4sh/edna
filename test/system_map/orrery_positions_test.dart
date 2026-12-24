import 'dart:math' as math;

import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

// Reduced Scan and ScanBaryCentre events in journal units (metres, seconds,
// angles in degrees except AxialTilt in radians).
SystemBody _scan(
  int id,
  String time, {
  String? star,
  String? planet,
  List<Map<String, int>>? parents,
  required (double, double) shape,
  required (double, double, double) orientation,
  required (double, double) phase,
  double? tilt,
  double? rotation,
}) {
  final (axis, e) = shape;
  final (inclination, periapsis, node) = orientation;
  final (anomaly, period) = phase;
  return SystemBody.fromScan({
    'BodyID': id,
    'timestamp': time,
    if (star == null && planet == null) 'event': 'ScanBaryCentre',
    'BodyName': '$id',
    'StarType': ?star,
    'PlanetClass': ?planet,
    'Parents': parents,
    'SemiMajorAxis': axis,
    'Eccentricity': e,
    'OrbitalInclination': inclination,
    'Periapsis': periapsis,
    'AscendingNode': node,
    'MeanAnomaly': anomaly,
    'OrbitalPeriod': period,
    'AxialTilt': tilt,
    'RotationPeriod': ?rotation,
  })!;
}

// Compare the first (arrival) star and the last body at the latter's scan
// time. The journal's DistanceFromArrivalLS is an independent measurement.
void _check(String system, List<SystemBody> bodies, double distanceLs) {
  final model = OrreryModel(SystemMap(name: system, bodies: bodies));
  final positions = model.primary!.positions(bodies.last.anomalyEpoch!);
  final delta =
      positions[model.match(bodies.last)]! -
      positions[model.match(bodies.first)]!;
  expect(math.sqrt(delta.dot(delta)) / 299792.458, closeTo(distanceLs, 0.001));
}

// Height of the arrival star above a surface observer's horizon, in degrees.
double _starAltitude(
  OrreryModel model,
  SystemBody body,
  DateTime time,
  double latitude,
  double longitude,
) {
  const rad = math.pi / 180;
  final node = model.match(body)!;
  final positions = model.primary!.positions(time);
  final light = positions[model.primary]! - positions[node]!;
  final axes = node.equator;
  final angle = rotationAngle(body.rotationPeriodDays, time) + longitude * rad;
  final radial = axes.p * math.sin(angle) - axes.q * math.cos(angle);
  final up =
      radial * math.cos(latitude * rad) +
      axes.normal * math.sin(latitude * rad);
  return math.asin(up.dot(light) / math.sqrt(light.dot(light))) / rad;
}

void main() {
  const centre = {'Null': 0};

  test('star B inherits both nested barycentre frames', () {
    const time = '2026-12-13T22:49:22Z';
    _check('Synuefe WL-T d4-7', [
      _scan(
        1,
        time,
        star: 'F',
        parents: [centre],
        shape: (139030641317.36755, 0.015725),
        orientation: (27.538956, 337.192919, -163.32892),
        phase: (234.498734, 71793099.6418),
      ),
      _scan(
        2,
        time,
        shape: (180739873647.68982, 0.015725),
        orientation: (27.538956, 157.192924, -163.32892),
        phase: (234.498734, 71793099.6418),
      ),
      _scan(
        3,
        time,
        shape: (5569377243.518829, 0.026548),
        orientation: (23.74742, 312.454903, 132.039147),
        phase: (92.015071, 2363639.175892),
      ),
      _scan(
        4,
        time,
        star: 'M',
        parents: [
          {'Null': 3},
          {'Null': 2},
          centre,
        ],
        shape: (416111022.233963, 0.011753),
        orientation: (-1.770832, 109.435695, -155.306341),
        phase: (16.062, 32195.503116),
      ),
    ], 1062.475377);
  });

  test('AB 1 orbits the binary centre in the frame of A', () {
    _check('Col 285 Sector OO-Q c5-11', [
      _scan(
        1,
        '2026-12-13T01:15:16Z',
        star: 'K',
        parents: [centre],
        shape: (150904649496.0785, 0.220407),
        orientation: (-18.847997, 247.689621, -139.081124),
        phase: (181.488587, 271765327.453613),
      ),
      _scan(
        2,
        '2026-12-13T01:15:30Z',
        star: 'M',
        parents: [centre],
        shape: (432786828279.49524, 0.220407),
        orientation: (-18.847997, 67.689627, -139.081124),
        phase: (181.488606, 271765327.453613),
      ),
      _scan(
        30,
        '2026-12-13T01:15:40Z',
        planet: 'Sudarsky class I gas giant',
        parents: [centre],
        shape: (933405566215.5151, 0.000612),
        orientation: (0.009782, 264.579419, -152.63295),
        phase: (118.33186, 548967885.971069),
      ),
    ], 3726.355253);
  });

  test('moon 5 a orbits relative to the tilted equator of planet 5', () {
    const time = '2026-12-12T23:01:16Z';
    const system = 'Lyncis Sector KM-W c1-10';
    const sun = {'Star': 0};
    final bodies = [
      const SystemBody(id: 0, name: system, kind: BodyKind.star),
      _scan(
        5,
        time,
        planet: 'Icy body',
        parents: [sun],
        tilt: 0.773539,
        shape: (447083520889.2822, 0.005881),
        orientation: (0.030523, 321.972095, 94.572288),
        phase: (288.169463, 216615867.614746),
      ),
      _scan(
        6,
        time,
        planet: 'Icy body',
        parents: [
          {'Planet': 5},
          sun,
        ],
        tilt: 0.036265,
        rotation: 13858069.089101,
        shape: (1536329209.804535, 0),
        orientation: (-38.919856, 275.468551, -93.592515),
        phase: (86.458714, 13329023.718834),
      ),
    ];
    _check(system, bodies, 1491.672674);

    // Ian Bell Institute was sunlit. Four days later the terminator gave
    // us a measurement of the point directly below the star.
    final model = OrreryModel(SystemMap(name: system, bodies: bodies));
    expect(
      _starAltitude(
        model,
        bodies.last,
        DateTime.utc(2026, 12, 20, 22, 25, 33),
        79.635040,
        -74.385559,
      ),
      greaterThan(0),
    );
    expect(
      _starAltitude(
        model,
        bodies.last,
        DateTime.utc(2026, 12, 24, 2, 38, 31),
        18,
        -80.1,
      ),
      closeTo(90, .5),
    );
  });

  test('a fast rotator follows both measured subsolar points', () {
    const system = 'Lyncis Sector WJ-R b4-1';
    final planet = _scan(
      6,
      '2026-12-19T16:07:59Z',
      planet: 'Icy body',
      parents: [
        {'Star': 0},
      ],
      tilt: .467255,
      rotation: 51970.509553,
      shape: (117087477445.60242, .000688),
      orientation: (.001817, 98.684711, 38.053081),
      phase: (67.077207, 41200067.400932),
    );
    final model = OrreryModel(
      SystemMap(
        name: system,
        bodies: [
          const SystemBody(id: 0, name: system, kind: BodyKind.star),
          planet,
        ],
      ),
    );
    for (final (time, lat, lon) in [
      (DateTime.utc(2026, 12, 24, 4, 53, 28), -25.222, -17.351),
      (DateTime.utc(2026, 12, 24, 4, 58, 20), -25.228, -19.362),
    ]) {
      expect(_starAltitude(model, planet, time, lat, lon), closeTo(90, .5));
    }
  });
}
