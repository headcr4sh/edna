import 'dart:math' as math;

import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

SystemBody _scan(int id, Map<String, Object?> data) => SystemBody.fromScan({
  'event': 'Scan',
  'BodyName': 'System $id',
  'BodyID': id,
  'PlanetClass': 'Rocky body',
  ...data,
})!;

List<SurveyCuriosity> _find(List<SystemBody> bodies) =>
    surveyCuriosities(SystemMap(name: 'System', bodies: bodies));

void main() {
  test('signed periods, rapid spin and synchronous orbits', () {
    final results = _find([
      _scan(1, {'OrbitalPeriod': -86.4, 'RotationPeriod': 86.4}),
      _scan(2, {
        'OrbitalPeriod': 21599,
        'RotationPeriod': -3600,
        'Radius': 1000000,
        'SurfaceGravity': 1,
      }),
      _scan(3, {'OrbitalPeriod': 21600, 'RotationPeriod': 21600}),
    ]);
    expect(results.map((f) => f.kind), [
      CuriosityKind.extremeSpin,
      CuriosityKind.fastOrbitAndRotation,
      CuriosityKind.fastOrbit,
      CuriosityKind.fastRotation,
    ]);
    expect(results.first.value, closeTo(3.046, 0.001));
    expect(results[1].value, closeTo(86.4, 0.001));
    expect(results.last.value, 3600);
  });

  test(
    'invalid values, stars, belts, ring scans and barycentres stay quiet',
    () {
      expect(
        _find([
          _scan(1, {
            'OrbitalPeriod': 0,
            'RotationPeriod': double.nan,
            'Radius': 0,
            'Eccentricity': 1,
            'Landable': false,
            'SurfaceGravity': 60,
            'SurfaceTemperature': 2200,
            'Rings': [
              {'Name': 'System 1 A Belt', 'OuterRad': 3000000000},
            ],
          }),
          _scan(2, {'StarType': 'N', 'RotationPeriod': 0.5}),
          _scan(3, {'BodyName': 'System 1 A Ring', 'OrbitalPeriod': 10}),
          _scan(4, {'event': 'ScanBaryCentre', 'OrbitalPeriod': 10}),
        ]),
        isEmpty,
      );
    },
  );

  test('periapsis subtracts both radii even if the moon was scanned first', () {
    final host = _scan(1, {'Radius': 6000000});
    SystemBody moon(double e) => _scan(2, {
      'Parents': [
        {'Planet': 1},
      ],
      'Radius': 500000,
      'SemiMajorAxis': 10000000,
      'Eccentricity': e,
    });
    expect(_find([moon(0.3)]), isEmpty);
    final close = _find([moon(0.3), host]).single;
    expect(close.kind, CuriosityKind.closeApproach);
    expect(close.value, closeTo(500, 0.001));
    expect(close.other, same(host));
    final contact = _find([host, moon(0.4)]).single;
    expect(contact.kind, CuriosityKind.contact);
    expect(contact.value, closeTo(500, 0.001));
  });

  test('a common barycentre alone does not make two bodies a binary', () {
    // Pleiades Sector KC-U b3-1 1 and 2, distances in journal metres.
    SystemBody member(
      int id,
      double axis,
      double radius,
      double peri, {
      double period = 27166.352868,
    }) => _scan(id, {
      'Parents': [
        {'Null': 6},
        {'Star': 0},
      ],
      'Radius': radius,
      'SemiMajorAxis': axis,
      'Eccentricity': 0.197349,
      'Periapsis': peri,
      'OrbitalPeriod': period,
    });
    final first = member(7, 1116205.215454, 444519.4375, 103.472431);
    final second = member(8, 688186.526299, 521011.5625, 283.472426);
    final extra = member(9, 300000, 501000, 103, period: 90000);
    final result = _find([second, extra, first]).single;
    expect(result.kind, CuriosityKind.closeApproach);
    expect(result.value, closeTo(482.77, 0.01));
    expect(_find([first, member(8, 688186, 521011, 103)]), isEmpty);
  });

  test(
    'only independent siblings can trigger a geometric contact candidate',
    () {
      SystemBody moon(
        int id,
        int parent,
        double period, {
        String type = 'Planet',
      }) => _scan(id, {
        'Parents': [
          {type: parent},
          {'Star': 0},
        ],
        'Radius': 500000,
        'SemiMajorAxis': 100000000 + id * 100000,
        'OrbitalInclination': 1,
        'AscendingNode': 2,
        'Periapsis': 3,
        'Eccentricity': 0,
        'OrbitalPeriod': period,
      });
      final a = moon(2, 1, 100000);
      expect(_find([a, moon(3, 5, 110000)]), isEmpty);
      expect(_find([a, moon(3, 1, 110000, type: 'Null')]), isEmpty);
      expect(_find([a, moon(3, 1, 100000)]), isEmpty);
      expect(
        _find([a, moon(3, 1, 110000)]).single.kind,
        CuriosityKind.crossing,
      );
      final inner = moon(2, 1, 100000, type: 'Null');
      expect(_find([inner, moon(3, 1, 0, type: 'Null')]), isEmpty);
      expect(
        _find([inner, moon(3, 1, 110000, type: 'Null')]).single.kind,
        CuriosityKind.crossing,
      );
    },
  );

  test('sky diameter uses stellar radius and the facing landable surface', () {
    final star = _scan(0, {'StarType': 'G', 'Radius': 695700000});
    final planet = _scan(1, {
      'Parents': [
        {'Star': 0},
      ],
      'Landable': true,
      'Radius': 1000000,
      'SemiMajorAxis': 1001000000,
      'Eccentricity': 0,
    });
    final result = _find([planet, star]).single;
    expect(result.kind, CuriosityKind.giantSky);
    expect(result.value, closeTo(2 * math.asin(0.6957) * 180 / math.pi, 0.001));
  });

  test('a ring gap must fit the whole moon throughout its orbit', () {
    final planet = _scan(1, {
      'Rings': [
        {'Name': 'System 1 B Ring', 'InnerRad': 13000000, 'OuterRad': 16000000},
        {'Name': 'System 1 A Ring', 'InnerRad': 5000000, 'OuterRad': 8000000},
      ],
    });
    SystemBody moon(int axis, double e) => _scan(2, {
      'Parents': [
        {'Planet': 1},
      ],
      'Radius': 500000,
      'SemiMajorAxis': axis,
      'Eccentricity': e,
    });
    final gap = _find([planet, moon(10000000, 0.1)]).single;
    expect(gap.kind, CuriosityKind.ringGap);
    expect(gap.value, closeTo(500, 0.001));
    expect(_find([planet, moon(10000000, 0.16)]), isEmpty);
    final edge = _find([planet, moon(16700000, 0)]).single;
    expect(edge.kind, CuriosityKind.ringEdge);
    expect(edge.value, closeTo(200, 0.001));
  });

  test('ringed worlds, nested moons and extreme landing conditions', () {
    const ring = {
      'Name': 'System 1 A Ring',
      'InnerRad': 1000000,
      'OuterRad': 1000000000,
    };
    final body = _scan(1, {
      'Parents': [
        {'Planet': 2},
        {'Null': 3},
        {'Planet': 4},
        {'Planet': 5},
      ],
      'Landable': true,
      'SurfaceGravity': 32,
      'SurfaceTemperature': 1500,
      'Radius': 248000,
      'Eccentricity': 0.9,
      'AxialTilt': -math.pi / 2,
      'Rings': [ring],
    });
    final result = _find([body]);
    expect(
      result.map((f) => f.kind),
      unorderedEquals([
        CuriosityKind.nestedMoon,
        CuriosityKind.ringedMoon,
        CuriosityKind.vastRings,
        CuriosityKind.highGravity,
        CuriosityKind.hotSurface,
        CuriosityKind.tiny,
        CuriosityKind.eccentric,
        CuriosityKind.sideways,
      ]),
    );
    for (final (type, kind) in [
      ('Earthlike body', CuriosityKind.ringedEarth),
      ('Earth-like world', CuriosityKind.ringedEarth),
      ('Water world', CuriosityKind.ringedWater),
      ('Ammonia world', CuriosityKind.ringedAmmonia),
    ]) {
      final world = _scan(1, {
        'PlanetClass': type,
        'Rings': [ring],
      });
      expect(_find([world]).map((f) => f.kind), contains(kind));
    }
  });
}
