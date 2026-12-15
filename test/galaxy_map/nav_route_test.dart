import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_service.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/status/route_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> stop(
  final String name,
  final int address,
  final double x,
  final String star,
) => {
  'StarSystem': name,
  'SystemAddress': address,
  'StarPos': [x, 0.0, 0.0],
  'StarClass': star,
};

Map<String, dynamic> plotted() => {
  'event': 'NavRoute',
  'timestamp': '2030-01-01T00:00:00Z',
};

final navRouteJson = {
  'Route': [
    stop('Sol', 1, 0, 'G'),
    stop('Alpha', 2, 10, 'M_RedGiant'),
    stop('Beta', 3, 20, 'DA'),
    stop('Gamma', 4, 30, 'N'),
    stop('Delta', 5, 40, 'TTS'),
    stop('Epsilon', 6, 50, 'K'),
  ],
};

void main() {
  test(
    'the route file is published and committed without a journal event',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_route');
      final journal = Directory('${dir.path}/journal')..createSync();
      final visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
      final service = GalaxyService(
        visited: visited,
        catalogue: StarCatalogue(systems: visited),
        journalDirectory: () => journal,
      );
      final session = SessionStorage()..clear();
      addTearDown(() async {
        service.stop();
        session.clear();
        await visited.close();
        dir.deleteSync(recursive: true);
      });

      Future<void> waitFor(final bool Function() condition) =>
          Future.doWhile(() async {
            if (condition()) return false;
            await Future<void>.delayed(const Duration(milliseconds: 10));
            return true;
          }).timeout(const Duration(seconds: 4));

      final initial = visited.cellChanges.stream.first;
      final file = File('${journal.path}/NavRoute.json')
        ..writeAsStringSync(jsonEncode(navRouteJson));
      service.start(session);
      expect(await initial, {galaxyCell(0, 0, 0), galaxyCell(20, 0, 0)});
      expect(session.navRoute.destination?.system, 'Epsilon');
      expect(await visited.all(), isEmpty);

      final replotted = visited.cellChanges.stream.first;
      file.writeAsStringSync(
        jsonEncode({
          'Route': [
            stop('Sol', 1, 0, 'G'),
            stop('New destination', 9, 60, 'K'),
          ],
        }),
      );
      await waitFor(
        () => session.navRoute.destination?.system == 'New destination',
      );
      expect(await replotted, {galaxyCell(60, 0, 0)});
      file.deleteSync();
      await waitFor(() => session.navRoute.stops.isEmpty);
    },
  );

  test('scoopable star classes: KGBFOAM and their giants', () {
    for (final c in ['K', 'G', 'B', 'F', 'O', 'A', 'M', 'M_RedGiant']) {
      expect(isScoopableStarClass(c), isTrue, reason: c);
    }
    for (final c in ['DA', 'N', 'H', 'TTS', 'Y', 'L', 'AeBe', 'C', null]) {
      expect(isScoopableStarClass(c), isFalse, reason: '$c');
    }
  });

  test('plot from NavRoute.json, jump along, leave, clear', () {
    final t = NavRouteTracker();
    expect(t.apply(plotted(), companion: navRouteJson), isTrue);
    var r = t.route;
    expect(r.stops, hasLength(6));
    expect(r.position, 0);
    expect(r.jumpsLeft, 5);
    expect(r.distanceLeft, closeTo(50, 0.001));
    expect(r.jumpsToScoopable, 0, reason: 'Alpha is a red giant');

    expect(
      t.apply({'event': 'FSDJump', 'StarSystem': 'Alpha', 'SystemAddress': 2}),
      isTrue,
    );
    r = t.route;
    expect(r.position, 1);
    expect(r.jumpsLeft, 4);
    // Beta (white dwarf), Gamma (neutron), Delta (T Tauri): three jumps.
    expect(r.jumpsToScoopable, 3);

    for (final (name, address) in [('Beta', 3), ('Gamma', 4)]) {
      t.apply({
        'event': 'FSDJump',
        'StarSystem': name,
        'SystemAddress': address,
      });
    }
    expect(t.route.position, 3);

    // A jump off the route.
    t.apply({'event': 'FSDJump', 'StarSystem': 'Nowhere', 'SystemAddress': 9});
    expect(t.route.position, -1);
    expect(t.route.jumpsLeft, 5);

    t.apply({'event': 'FSDJump', 'StarSystem': 'Epsilon', 'SystemAddress': 6});
    expect(t.route.arrived, isTrue);
    expect(t.route.jumpsLeft, 0);

    expect(t.apply({'event': 'NavRouteClear'}), isTrue);
    expect(t.route.isEmpty, isTrue);
    expect(t.apply({'event': 'NavRouteClear'}), isFalse);
  });

  test('a route in the event itself, and the trip to clients', () {
    final t = NavRouteTracker()..apply({...plotted(), ...navRouteJson});
    expect(t.route.stops.last.system, 'Epsilon');
    final back = NavRoute.tryFromJson(t.route.toJson())!;
    expect(back.toJson(), t.route.toJson());
    expect(back.stops[1].scoopable, isTrue);
    // A NavRoute event without a route changes nothing.
    expect(t.apply(plotted()), isFalse);
  });

  testWidgets('the route page warns of a stretch without fuel', (tester) async {
    final t = NavRouteTracker()
      ..apply(plotted(), companion: navRouteJson)
      ..apply({'event': 'FSDJump', 'StarSystem': 'Alpha', 'SystemAddress': 2});
    String? shown;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RouteView(route: t.route, onShowSystem: (s) => shown = s),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('route-scoop-warning')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-scoop-Epsilon')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-scoop-Beta')), findsNothing);
    expect(find.text('TO EPSILON'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('route-stop-Gamma')));
    expect(shown, 'Gamma');

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RouteView(route: NavRoute())),
      ),
    );
    expect(find.byKey(const ValueKey('route-empty')), findsOneWidget);
  });
}
