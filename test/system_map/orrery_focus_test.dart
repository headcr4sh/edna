import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

SystemBody _member(
  int id,
  BodyParent parent,
  double axisKm, {
  double period = 10,
  double radiusKm = 100,
  BodyKind kind = BodyKind.planet,
  bool dated = true,
}) => SystemBody(
  id: id,
  name: 'Test $id',
  kind: kind,
  parents: [parent],
  radiusKm: kind == BodyKind.planet ? radiusKm : null,
  solarRadii: kind == BodyKind.star ? radiusKm / 695700 : null,
  semiMajorAxisAu: axisKm / 149597870.7,
  eccentricity: 0,
  orbitalInclination: 0,
  argumentOfPeriapsis: 0,
  ascendingNode: 0,
  orbitalPeriodDays: period,
  meanAnomaly: 0,
  anomalyEpoch: dated ? DateTime.utc(2026) : null,
);

OrreryModel _model(List<SystemBody> bodies) =>
    OrreryModel(SystemMap(name: 'Test', bodies: bodies));

void main() {
  const centre = BodyParent('Null', 0);

  test('a moon keeps its own focus while an undated path uses its parent', () {
    final planet = _member(3, const BodyParent('Star', 1), 1e8);
    final moon = _member(4, const BodyParent('Planet', 3), 5000);
    final undated = _member(
      5,
      const BodyParent('Planet', 3),
      7000,
      dated: false,
    );
    final model = _model([planet, moon, undated]);
    final parent = model.match(planet)!;
    final leaf = model.match(moon)!;
    expect(leaf.focus, same(leaf));
    expect(leaf.focusSpan, closeTo(5100, .001));
    expect(parent.focus, same(parent));
    expect(parent.focusSpan, closeTo(7000, .001));
    expect(model.match(undated)!.focus, same(parent));
    expect(model.barycentres, isEmpty);
  });

  test('a referenced centre survives a scan and frames its two planets', () {
    final near = _member(1, centre, 2000, radiusKm: 1200);
    final far = _member(2, centre, 3000, period: 10.000001, radiusKm: 2400);
    final outer = _member(3, centre, 700000, period: 500);
    final members = [near, far, outer];
    final model = _model(members);
    final binary = model.barycentres.single;
    expect(model.bodies, hasLength(3));
    expect(binary.visible, isFalse);
    expect(binary.isBarycentre, isTrue);
    expect(binary.focus, same(binary));
    expect(binary.focusSpan, closeTo(5400, .001));
    expect(model.match(near)!.orbitSpan, closeTo(5400, .001));
    expect(binary.span, closeTo(700100, .001));
    expect(binary.positions(DateTime.utc(2026)), contains(binary));
    final scanned = _model([
      const SystemBody(id: 0, name: 'Barycentre 0', kind: BodyKind.barycentre),
      ...members,
    ]);
    expect(scanned.match(binary.body), same(scanned.barycentres.single));
  });

  test('a nested binary contributes both stars but no distant planets', () {
    const pair = BodyParent('Null', 2);
    final model = _model([
      _member(1, centre, 100000, kind: BodyKind.star),
      _member(2, centre, 200000, kind: BodyKind.barycentre),
      _member(3, pair, 10000, period: 1, kind: BodyKind.star),
      _member(4, pair, 20000, period: 1, kind: BodyKind.star, radiusKm: 2000),
      _member(5, pair, 90000, period: 8),
      _member(6, centre, 5000000, period: 200),
    ]);
    expect(model.barycentres, hasLength(2));
    expect(model.barycentres.first.focusSpan, closeTo(222000, .001));
    expect(model.barycentres.last.focusSpan, closeTo(22000, .001));
    expect(model.primary!.span, closeTo(5000100, .001));
  });
}
