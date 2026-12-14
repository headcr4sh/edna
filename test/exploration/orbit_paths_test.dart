import 'package:edna/exploration/orbit_paths.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

SystemBody _moon({
  double axis = 10000,
  double radius = 1,
  double e = 0,
  double tilt = 0,
  double peri = 0,
  double? node = 0,
}) => SystemBody.fromScan({
  'event': 'Scan',
  'BodyName': 'Moon',
  'PlanetClass': 'Rocky body',
  'Radius': radius * 1000,
  'SemiMajorAxis': axis * 1000,
  'Eccentricity': e,
  'OrbitalInclination': tilt,
  'Periapsis': peri,
  'AscendingNode': node,
})!;

void main() {
  test('missing or invalid elements and coincident paths are skipped', () {
    final moon = _moon();
    for (final other in [
      _moon(node: null, e: 0.1),
      _moon(tilt: double.nan, e: 0.1),
      _moon(radius: 0, e: 0.1),
      _moon(e: 1),
      _moon(node: 73, peri: 80),
    ]) {
      expect(possibleOrbitContact(moon, other), isFalse);
    }
  });

  test('the whole surface counts, including on an inclined orbit', () {
    final moon = _moon();
    expect(possibleOrbitContact(moon, _moon(axis: 10001.9, tilt: 18)), isTrue);
    expect(possibleOrbitContact(moon, _moon(axis: 10002.1, tilt: 18)), isFalse);
  });

  test('both paths must reach the same place in three dimensions', () {
    final moon = _moon();
    // At right angles only the nodes can meet the circle. An ellipse with
    // e = 0.5 reaches its semi-major axis 120 degrees from periapsis.
    final apart = _moon(e: 0.5, tilt: 90, node: 37);
    final crossing = _moon(e: 0.5, tilt: 90, node: 37, peri: 120);
    expect(possibleOrbitContact(moon, apart), isFalse);
    expect(possibleOrbitContact(moon, crossing), isTrue);
  });

  test('nested and crossing ellipses have overlapping radial ranges', () {
    final moon = _moon(e: 0.5);
    expect(possibleOrbitContact(moon, _moon(axis: 13000, e: 0.5)), isFalse);
    expect(
      possibleOrbitContact(moon, _moon(axis: 13000, e: 0.5, peri: 150)),
      isTrue,
    );
  });

  test('Reienadi 8 b and c have a possible encounter', () {
    final b = _moon(
      radius: 2691.152,
      axis: 471140.40851593,
      e: 0.002209,
      tilt: 0.09004,
      peri: 146.771497,
      node: 126.70297,
    );
    final c = _moon(
      radius: 2292.76625,
      axis: 475200.629234314,
      e: 0.000085,
      tilt: 1.040137,
      peri: 142.388407,
      node: -149.965044,
    );
    expect(possibleOrbitContact(b, c), isTrue);
    expect(possibleOrbitContact(c, b), isTrue);
  });

  test('Synuefai OE-A b5-0 8 g and h stay apart despite radial overlap', () {
    final g = _moon(
      radius: 1608.3845,
      axis: 2202848.792076111,
      e: 0.012594,
      tilt: -0.021434,
      peri: 319.43956,
      node: -70.80227,
    );
    final h = _moon(
      radius: 1716.761625,
      axis: 2236511.11125946,
      e: 0.020207,
      tilt: -0.055934,
      peri: 141.727201,
      node: 82.254513,
    );
    expect(possibleOrbitContact(g, h), isFalse);
  });
}
