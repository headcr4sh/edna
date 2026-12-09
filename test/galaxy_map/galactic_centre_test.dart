import 'package:edna/galaxy_map/galactic_centre.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/status/galaxy_map_page.dart';
import 'package:edna/status/route_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

// Sagittarius A*.
const _cx = 25.21875, _cy = -20.90625, _cz = 25899.96875;

void main() {
  test('distances to Sagittarius A*, and which way a jump leads', () {
    expect(distanceToCentre(_cx, _cy, _cz), 0);
    expect(distanceToCentre(0, 0, 0), closeTo(25900, 1));
    // From Sol, away from the centre (negative z) is outward.
    expect(centreDelta(0, 0, 0, 0, 0, -40), closeTo(40, 0.01));
    expect(centreDelta(0, 0, 0, 0, 0, 40), closeTo(-40, 0.01));
    expect(CentreHeading.of(40, jump: 40), CentreHeading.outward);
    expect(CentreHeading.of(-40, jump: 40), CentreHeading.inward);
    // Sideways - along the rim - is neither.
    final sideways = centreDelta(0, 0, 0, 40, 0, 0);
    expect(CentreHeading.of(sideways, jump: 40), CentreHeading.along);
    expect(CentreHeading.of(0.5), CentreHeading.along);
  });

  testWidgets('the route shows each jump out or in, and the whole way', (
    tester,
  ) async {
    const route = NavRoute(
      stops: [
        RouteStop(system: 'Start', x: 0, y: 0, z: 0, starClass: 'K'),
        RouteStop(system: 'Out', x: 0, y: 0, z: -40, starClass: 'M'),
        RouteStop(system: 'In', x: 0, y: 0, z: -10, starClass: 'G'),
        RouteStop(system: 'Rim', x: 0, y: 0, z: -100),
      ],
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RouteView(route: route)),
      ),
    );
    Text chip(String system) => tester.widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('route-centre-$system')),
        matching: find.byType(Text),
      ),
    );
    expect(find.byKey(const ValueKey('route-centre-Start')), findsNothing);
    expect(chip('Out').data, '▲ 40 ly');
    expect(chip('In').data, '▼ 30 ly');
    expect(chip('Rim').data, '▲ 90 ly');
    expect(find.byKey(const ValueKey('route-centre')), findsOneWidget);
    expect(
      find.textContaining('25,900 ly now, 26,000 ly at the end'),
      findsOneWidget,
    );
  });

  testWidgets('the card of a system says whether it leads out and is in '
      'reach', (tester) async {
    const map = GalaxyMap(
      current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
      visited: [GalaxySystem(name: 'Outer', x: 0, y: 0, z: -30)],
      nearby: [
        GalaxySystem(name: 'Outer', x: 0, y: 0, z: -30),
        GalaxySystem(name: 'Inner', x: 0, y: 0, z: 30),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: GalaxyMapView(map: map, jumpRange: 42)),
      ),
    );
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<GalaxyPainter>()
        .single;
    expect(painter.jumpRange, 42);
    await tester.enterText(find.byKey(const ValueKey('galaxy-search')), 'out');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('result-Outer')));
    await tester.pump();
    expect(find.byKey(const ValueKey('card-centre')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('card-centre')),
        matching: find.text('▲ 30 ly'),
      ),
      findsOneWidget,
    );
    expect(find.text('in jump range'), findsOneWidget);
  });
}
