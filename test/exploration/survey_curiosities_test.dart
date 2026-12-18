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

List<SurveyCuriosity> _find(
  List<SystemBody> bodies, {
  CuriosityOptions options = const CuriosityOptions(),
}) => surveyCuriosities(
  SystemMap(name: 'System', bodies: bodies),
  options: options,
);

void main() {
  test('signed periods, rapid spin and synchronous orbits', () {
    final results = _find([
      _scan(1, {'OrbitalPeriod': -86.4, 'RotationPeriod': 86.4}),
      _scan(2, {
        'OrbitalPeriod': 14400,
        'RotationPeriod': -3600,
        'Radius': 1000000,
        'SurfaceGravity': 1,
      }),
      _scan(3, {'OrbitalPeriod': 14401, 'RotationPeriod': 14401}),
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

  test('EDAstro periods include the cutoff in either direction', () {
    final results = _find([
      _scan(1, {'OrbitalPeriod': -14400, 'RotationPeriod': 14400}),
      _scan(2, {'OrbitalPeriod': 14401, 'RotationPeriod': -9525.326288}),
      _scan(3, {'OrbitalPeriod': -14400, 'RotationPeriod': 9525.326289}),
      _scan(4, {'OrbitalPeriod': 18000, 'RotationPeriod': 16200}),
    ]);
    expect(results.map((f) => (f.body.id, f.kind)), [
      (1, CuriosityKind.fastOrbitAndRotation),
      (3, CuriosityKind.fastOrbit),
      (2, CuriosityKind.fastRotation),
    ]);
  });

  test(
    'EDAstro radius and the two eccentricity lists have distinct limits',
    () {
      final bodies = [
        _scan(1, {'Eccentricity': 0.9989, 'Radius': 190000}),
        _scan(2, {'Eccentricity': 0.999, 'Radius': 189999}),
        _scan(3, {'Eccentricity': 0.9, 'Landable': true}),
        _scan(4, {'Eccentricity': 0.999, 'Landable': true}),
        _scan(5, {'Eccentricity': 0.899, 'Landable': true}),
      ];
      expect(_find(bodies).map((f) => (f.body.id, f.kind)), [
        (2, CuriosityKind.eccentric),
        (4, CuriosityKind.eccentric),
        (3, CuriosityKind.eccentricLandable),
        (2, CuriosityKind.tiny),
      ]);
      const options = CuriosityOptions(
        disabled: {CuriosityKind.eccentric, CuriosityKind.tiny},
        thresholds: {CuriosityKind.eccentricLandable: 0.95},
      );
      expect(_find(bodies, options: options).single.body.id, 4);
    },
  );

  test('changing filters updates a cached map and reuses equal selections', () {
    final map = SystemMap(
      name: 'System',
      bodies: [
        _scan(1, {'Radius': 300000, 'Eccentricity': 0.999}),
      ],
    );
    expect(surveyCuriosities(map).single.kind, CuriosityKind.eccentric);
    final limits = {CuriosityKind.tiny: 301.0};
    final disabled = {CuriosityKind.eccentric};
    final options = CuriosityOptions(disabled: disabled, thresholds: limits);
    final changed = surveyCuriosities(map, options: options);
    expect(changed.single.kind, CuriosityKind.tiny);
    final copy = CuriosityOptions(
      disabled: {...disabled},
      thresholds: {...limits},
    );
    expect(surveyCuriosities(map, options: copy), same(changed));
    limits[CuriosityKind.tiny] = 300;
    expect(surveyCuriosities(map, options: options), isEmpty);
    disabled.clear();
    expect(
      surveyCuriosities(map, options: options).single.kind,
      CuriosityKind.eccentric,
    );
    const off = CuriosityOptions(enabled: false);
    expect(surveyCuriosities(map, options: off), isEmpty);
    expect(surveyCuriosities(map).single.kind, CuriosityKind.eccentric);
  });

  test('hour limits and switches distinguish synchronous periods', () {
    final bodies = [
      _scan(1, {'OrbitalPeriod': -25200, 'RotationPeriod': 25200.5}),
      _scan(2, {'OrbitalPeriod': 25200, 'RotationPeriod': -3600}),
    ];
    const options = CuriosityOptions(
      thresholds: {
        CuriosityKind.fastOrbitAndRotation: 8,
        CuriosityKind.fastOrbit: 7,
        CuriosityKind.fastRotation: 1,
      },
    );
    final result = _find(bodies, options: options);
    expect(result.map((f) => f.kind), [
      CuriosityKind.fastOrbitAndRotation,
      CuriosityKind.fastOrbit,
      CuriosityKind.fastRotation,
    ]);
    expect(result.first.value, 25200);
    const separate = {
      CuriosityKind.fastOrbit: 8.0,
      CuriosityKind.fastRotation: 8.0,
    };
    for (final filters in const [
      CuriosityOptions(
        disabled: {CuriosityKind.fastOrbitAndRotation},
        thresholds: {...separate, CuriosityKind.fastOrbitAndRotation: 8},
      ),
      CuriosityOptions(thresholds: separate),
    ]) {
      final result = _find(bodies, options: filters);
      expect(result.map((f) => f.kind), [
        CuriosityKind.fastOrbit,
        CuriosityKind.fastRotation,
      ]);
      expect(result.every((f) => f.body == bodies.last), isTrue);
    }
  });

  test('custom planet thresholds compare scan values in display units', () {
    final body = _scan(1, {
      'Parents': [
        {'Planet': 2},
        {'Null': 3},
        {'Planet': 4},
      ],
      'Landable': true,
      'SurfaceGravity': 20,
      'SurfaceTemperature': 1100,
      'Radius': 300000,
      'RotationPeriod': 3600,
      'Eccentricity': 0.8,
      'AxialTilt': -89 * math.pi / 180,
      'Rings': [
        {'Name': 'System 1 A Ring', 'OuterRad': 800000000},
      ],
    });
    const options = CuriosityOptions(
      disabled: {CuriosityKind.ringedMoon, CuriosityKind.fastRotation},
      thresholds: {
        CuriosityKind.nestedMoon: 2,
        CuriosityKind.vastRings: 800000,
        CuriosityKind.highGravity: 2,
        CuriosityKind.hotSurface: 1100,
        CuriosityKind.tiny: 301,
        CuriosityKind.eccentric: 0.8,
        CuriosityKind.sideways: 1.1,
        CuriosityKind.extremeSpin: 0.04,
      },
    );
    final result = _find([body], options: options);
    expect(result.map((f) => f.kind), unorderedEquals(options.thresholds.keys));
    expect(
      result.singleWhere((f) => f.kind == CuriosityKind.nestedMoon).value,
      2,
    );
  });

  test('zero thresholds still require known measurements and a real moon', () {
    final body = _scan(1, {
      'Landable': true,
      'SurfaceGravity': 0,
      'SurfaceTemperature': 0,
      'Rings': [
        {'Name': 'System 1 A Ring'},
      ],
    });
    final options = CuriosityOptions(
      thresholds: {
        for (final kind in CuriosityKind.values)
          if (kind.defaultThreshold != null) kind: 0,
      },
    );
    expect(
      _find([
        body,
        _scan(2, {'Landable': true}),
      ], options: options),
      isEmpty,
    );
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
    const options = CuriosityOptions(
      thresholds: {CuriosityKind.closeApproach: 0},
    );
    expect(_find([host, moon(0.3)], options: options), isEmpty);
    expect(
      _find([host, moon(0.4)], options: options).single.kind,
      CuriosityKind.contact,
    );
    const noContact = CuriosityOptions(disabled: {CuriosityKind.contact});
    expect(_find([host, moon(0.4)], options: noContact), isEmpty);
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
      const noCrossing = CuriosityOptions(disabled: {CuriosityKind.crossing});
      expect(_find([a, moon(3, 1, 110000)], options: noCrossing), isEmpty);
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
    const options = CuriosityOptions(thresholds: {CuriosityKind.giantSky: 90});
    expect(_find([planet, star], options: options), isEmpty);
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
    final edge = _find([planet, moon(16588000, 0)]).single;
    expect(edge.kind, CuriosityKind.ringEdge);
    expect(edge.value, closeTo(88, 0.001));
    expect(_find([planet, moon(16589000, 0)]), isEmpty);
    const options = CuriosityOptions(thresholds: {CuriosityKind.ringEdge: 100});
    expect(_find([planet, moon(16589000, 0)], options: options), hasLength(1));
    expect(
      _find([planet, moon(10000000, 0.1)], options: options).single.kind,
      CuriosityKind.ringGap,
    );
  });

  test('Qiefoi KI-F b16-2 A 7 has a binary and a single moon in its gap', () {
    final planet = _scan(37, {
      'Rings': [
        {'Name': 'A 7 A Ring', 'InnerRad': 100900000, 'OuterRad': 195290000},
        {'Name': 'A 7 B Ring', 'InnerRad': 1153500000, 'OuterRad': 4557800000},
      ],
    });
    final centre = _scan(39, {
      'event': 'ScanBaryCentre',
      'SemiMajorAxis': 382974982.261658,
      'Eccentricity': 0.000014,
    });
    SystemBody moon(int id, double axis, double radius, double e) => _scan(id, {
      'Parents': [
        if (id == 40 || id == 41) {'Null': 39},
        {'Planet': 37},
        {'Star': 1},
        {'Null': 0},
      ],
      'SemiMajorAxis': axis,
      'Eccentricity': e,
      'Radius': radius,
    });
    final bodies = [
      moon(40, 2299073.517323, 997024.125, 0.157746),
      moon(41, 2626645.386219, 954027.3125, 0.157746),
      moon(42, 659611999.988556, 901552.625, 0.000607),
      moon(44, 7224099099.636078, 3346238, 0),
      planet,
    ];
    List<SurveyCuriosity> gaps(List<SystemBody> scans) =>
        _find(scans).where((f) => f.kind == CuriosityKind.ringGap).toList();
    expect(gaps(bodies).single.body.id, 42);
    final found = gaps([...bodies, centre]);
    expect(found.map((f) => f.body.id), [40, 41, 42]);
    expect(found.every((f) => f.other == planet), isTrue);
    expect(found[0].value, closeTo(184020.853, 0.001));
    expect(found[1].value, closeTo(183684.605, 0.001));
    expect(found[2].value, closeTo(463020.063, 0.001));
  });

  test('a binary moon must clear both rings even at its furthest offset', () {
    final planet = _scan(1, {
      'Rings': [
        {'Name': 'A Ring', 'InnerRad': 5000000, 'OuterRad': 8000000},
        {'Name': 'B Ring', 'InnerRad': 16000000, 'OuterRad': 20000000},
      ],
    });
    final centre = _scan(2, {
      'event': 'ScanBaryCentre',
      'SemiMajorAxis': 12000000,
      'Eccentricity': 0.125,
    });
    SystemBody moon(double e) => _scan(3, {
      'Parents': [
        {'Null': 2},
        {'Planet': 1},
      ],
      'SemiMajorAxis': 1500000,
      'Eccentricity': e,
      'Radius': 500000,
    });
    expect(
      _find([planet, centre, moon(0.2)]).single.value,
      closeTo(200, 0.001),
    );
    expect(_find([planet, centre, moon(0.4)]), isEmpty);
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
      'Radius': 188000,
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
        CuriosityKind.eccentricLandable,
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
