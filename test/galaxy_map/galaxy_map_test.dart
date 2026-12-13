import 'package:edna/l10n/numbers.dart' show formatLightYears;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi;
import 'package:edna/navigation.dart' show appBarText, appBarSubtext;
import 'package:edna/network/response_cache.dart' show ResponseCache;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/status/galaxy_map_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edna/galaxy_map/system_lookup.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final lookup = SystemLookup(
  client: MockClient((request) async {
    if (request.url.path == '/api-v1/systems') {
      return http.Response(
        '[{"name":"Colonia","coords":{"x":-9530.5,"y":-910.28,"z":19808.1}}]',
        200,
      );
    }
    return http.Response(
      '{"name":"Alpha Centauri","information":{"allegiance":"Federation","population":1234567},"primaryStar":{"type":"G","isScoopable":true}}',
      200,
    );
  }),
);

void main() {
  _unknownLocation();
  _appBarInfo();
  _remoteSearch();
  _nearby();
  test('EDSM placeholder systems at the origin are dropped', () {
    expect(
      GalaxySystem.fromEdsm({
        'name': 'Nowhere',
        'coords': {'x': 0, 'y': 0, 'z': 0},
      }),
      isNull,
    );
    expect(
      GalaxySystem.fromEdsm({
        'name': 'Sol',
        'coords': {'x': 0, 'y': 0, 'z': 0},
      }),
      isNotNull,
    );
    expect(GalaxySystem.fromEdsm({'name': 'X'}), isNull);
  });

  test('GalaxyMap survives JSON', () {
    const map = GalaxyMap(
      current: GalaxySystem(name: 'A', x: 1, y: 2, z: 3, visits: 2),
      visited: [GalaxySystem(name: 'B', x: 4, y: 5, z: 6)],
      nearby: [GalaxySystem(name: 'C', x: 7, y: 8, z: 9)],
    );
    final back = GalaxyMap.tryFromJson(map.toJson())!;
    expect(back.current!.name, 'A');
    expect(back.current!.visits, 2);
    expect(back.visited.single.z, 6);
    expect(back.nearby.single.name, 'C');
  });

  test('scale bar lengths and labels', () {
    expect(niceDistance(130), 100);
    expect(niceDistance(260), 200);
    expect(niceDistance(7), 5);
    expect(formatLightYears(25000), '25 kly');
    expect(formatLightYears(5), '5.0 ly');
  });

  test('viewport zoom keeps the focus point fixed', () {
    const size = Size(400, 300);
    const view = GalaxyViewport(centerX: 10, centerZ: 20, pixelsPerLy: 2);
    const focus = Offset(300, 100);
    final before = view.toWorld(focus, size);
    final after = view.zoomed(3, focus, size).toWorld(focus, size);
    expect(after.$1, closeTo(before.$1, 1e-9));
    expect(after.$2, closeTo(before.$2, 1e-9));
  });

  testWidgets('the plotted route is drawn ahead of the player', (tester) async {
    const map = GalaxyMap(current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0));
    const route = NavRoute(
      stops: [
        RouteStop(system: 'Sol', x: 0, y: 0, z: 0, starClass: 'G'),
        RouteStop(system: 'Next', x: 5, y: 0, z: 5, starClass: 'DA'),
        RouteStop(system: 'Last', x: 9, y: 0, z: 2, starClass: 'K'),
        RouteStop(system: 'Nowhere'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxyMapView(map: map, route: route, lookup: lookup),
        ),
      ),
    );
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<GalaxyPainter>()
        .single;
    expect(painter.route, same(route));
    expect(tester.takeException(), isNull);
  });

  testWidgets('map page shows the current system and opens a card on tap', (
    tester,
  ) async {
    const map = GalaxyMap(
      current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
      visited: [GalaxySystem(name: 'Alpha Centauri', x: 3, y: 0, z: 3)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxyMapView(map: map, lookup: lookup),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('galaxy-search')), findsOneWidget);
    // Centred on Sol: the centre of the widget is the player.
    await tester.tapAt(tester.getCenter(find.byType(GalaxyMapView)));
    await tester.pump();
    expect(find.text('You are here'), findsOneWidget);
  });

  testWidgets('dragging pans the map', (tester) async {
    const map = GalaxyMap(current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxyMapView(map: map, lookup: lookup),
        ),
      ),
    );
    GalaxyViewport viewOf() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<GalaxyPainter>()
        .single
        .view;
    final before = viewOf();
    await tester.drag(find.byType(GalaxyMapView), const Offset(-100, 0));
    await tester.pump();
    final after = viewOf();
    expect(after.centerX, greaterThan(before.centerX));
    expect(after.pixelsPerLy, closeTo(before.pixelsPerLy, 1e-9));
  });

  testWidgets('search finds systems and selecting shows their details', (
    tester,
  ) async {
    const map = GalaxyMap(
      current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
      visited: [GalaxySystem(name: 'Alpha Centauri', x: 3, y: 0, z: 3)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxyMapView(map: map, lookup: lookup),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('galaxy-search')),
      'alpha',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('result-Alpha Centauri')));
    await tester.pumpAndSettle();
    expect(find.text('Allegiance'), findsOneWidget);
    expect(find.text('Federation'), findsOneWidget);
    expect(find.text('1,234,567'), findsOneWidget);

    // Remote matches follow once typing stopped.
    await tester.enterText(find.byKey(const ValueKey('galaxy-search')), 'colo');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('result-Colonia')), findsWidgets);
  });
}

void _unknownLocation() {
  testWidgets('the map works while the position of the pilot is unknown', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxyMapView(map: const GalaxyMap(), lookup: lookup),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('galaxy-search')), findsOneWidget);
  });
}

void _appBarInfo() {
  test('the app bar names the system and counts the visited of its sector', () {
    SessionStorage().galaxyMap = GalaxyMap(
      current: GalaxySystem(name: 'Eorld Byoi AB-C d1-2', x: 0, y: 0, z: 0),
      visited: [
        GalaxySystem(name: 'Eorld Byoi AB-C d1-2', x: 0, y: 0, z: 0),
        GalaxySystem(name: 'Eorld Byoi XY-Z a3-1', x: 1, y: 0, z: 0),
        GalaxySystem(name: 'Sol', x: 2, y: 0, z: 0),
      ],
    );
    expect(appBarText('galaxy_map'), 'Eorld Byoi AB-C d1-2');
    expect(appBarSubtext('galaxy_map'), '2 systems visited in Eorld Byoi');
  });
}

Future<void> _pumpMap(final WidgetTester tester, final SystemLookup lookup) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxyMapView(
            map: const GalaxyMap(
              current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
            ),
            lookup: lookup,
          ),
        ),
      ),
    );

void _remoteSearch() {
  testWidgets('systems the map does not know are found at EDSM', (
    tester,
  ) async {
    final asked = <String?>[];
    await _pumpMap(
      tester,
      SystemLookup(
        client: MockClient((request) async {
          asked.add(request.url.queryParameters['systemName']);
          return http.Response(
            '[{"name":"Shinrarta Dezhra",'
            '"coords":{"x":55.7,"y":17.6,"z":27.2}}]',
            200,
          );
        }),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('galaxy-search')),
      'Shinr',
    );
    await tester.pump();
    expect(find.text('Asking EDSM…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(asked, ['shinr']);
    expect(find.byKey(const ValueKey('result-Shinrarta Dezhra')), findsOne);
    expect(find.byKey(const ValueKey('search-note')), findsNothing);
  });

  testWidgets('the search says when EDSM cannot be reached', (tester) async {
    await _pumpMap(
      tester,
      SystemLookup(
        client: MockClient((request) async => http.Response('', 503)),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('galaxy-search')),
      'Shinr',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('EDSM cannot be reached right now.'), findsOneWidget);
  });
}

void _nearby() {
  test(
    'the systems around are the nearest, not the first EDSM lists',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_sphere');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cache = ResponseCache(
        file: () => File('${dir.path}/edsm.db'),
        maxAge: const Duration(days: 1),
      );
      addTearDown(cache.close);
      // EDSM sorts a sphere by x: the far left comes first.
      final systems = [
        for (var i = 0; i < 10; i++)
          {
            'name': 'S$i',
            'id': i,
            'id64': 9012345678901234 + i,
            'distance': (10 - i) * 10.0,
            'coords': {'x': -100.0 + i * 10, 'y': 0, 'z': 0},
            'primaryStar': {'type': 'Neutron Star'},
          },
      ];
      final api = EdsmApi(
        client: MockClient((request) async {
          expect(request.url.queryParameters['showId'], '1');
          expect(request.url.queryParameters['showPrimaryStar'], '1');
          return http.Response(jsonEncode(systems), 200);
        }),
        cache: cache,
      );
      final near = await api.nearby('Here', limit: 3);
      expect(near.map((s) => s.name), ['S9', 'S8', 'S7']);
      expect(near.first.address, 9012345678901243);
      expect(near.first.starClass, 'Neutron Star');
      // Only what is shown is kept, and read back the same.
      final again = await EdsmApi(
        client: MockClient((_) async => throw StateError('cached')),
        cache: cache,
      ).nearby('Here', limit: 3);
      expect(again.map((s) => s.name), ['S9', 'S8', 'S7']);
      expect(again.first.address, near.first.address);
      expect(again.first.starClass, near.first.starClass);
    },
  );
}
