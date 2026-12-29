import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BuildSlots planet(
    double? radius, {
    bool landable = true,
    double temperature = 300,
    String? atmosphere,
    String? volcanism,
  }) => predictBuildSlots(
    SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      radiusKm: radius,
      landable: landable,
      temperatureK: temperature,
      atmosphere: atmosphere,
      volcanism: volcanism,
    ),
  );

  test('only stars, planets and moons have orbital slots', () {
    for (final (kind, name, count) in [
      (BodyKind.star, 'Test', 2),
      (BodyKind.planet, 'Test 1 a', 1),
      (BodyKind.barycentre, 'Test AB', 0),
      (BodyKind.planet, 'Test 1 A Ring', 0),
      (BodyKind.planet, 'Test A Belt Cluster 1', 0),
    ]) {
      final body = SystemBody(id: 1, name: name, kind: kind);
      expect(predictBuildSlots(body), (orbit: count, surface: 0));
    }
  });

  test('surface slots require a landable, cool body with a known radius', () {
    expect(planet(2000, landable: false), (orbit: 1, surface: 0));
    expect(planet(null).surface, 0);
    expect(planet(0).surface, 0);
    expect(planet(2000, temperature: 700).surface, 2);
    expect(planet(2000, temperature: 701), (orbit: 1, surface: 0));
  });

  test('surface estimates use radius, atmosphere and volcanism', () {
    expect(planet(1499).surface, 1);
    expect(planet(1500).surface, 2);
    expect(planet(3600).surface, 3);
    expect(planet(5900).surface, 4);
    expect(planet(4604, atmosphere: 'Thin argon-rich').surface, 5);
    expect(
      planet(3230, atmosphere: 'None', volcanism: 'No volcanism').surface,
      2,
    );
    expect(
      planet(
        6000,
        atmosphere: 'Thin argon',
        volcanism: 'Water geysers',
      ).surface,
      7,
    );
  });
}
