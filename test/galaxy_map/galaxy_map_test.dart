import 'dart:async' show Completer;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' show PointerDeviceKind;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/data/remote_data.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi;
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/hyperspace_tracker.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart' show galaxyCell;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/nav_route_service.dart';
import 'package:edna/galaxy_map/star_buffer.dart';
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/bookmark_colors.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:edna/galaxy_map/view/saved_view.dart' show galaxyMapCenter;
import 'package:edna/galaxy_map/view/search.dart';
import 'package:edna/l10n/numbers.dart' show formatLightYears;
import 'package:edna/navigation.dart'
    show
        EdnaAppBarTitle,
        appBarSubtext,
        appBarAlias,
        appBarText,
        galaxyMapFocus,
        pageRequest,
        systemMapFocus;
import 'package:edna/network/protocol.dart';
import 'package:edna/network/response_cache.dart' show ResponseCache;
import 'package:edna/network/websocket_server.dart' show WebsocketServer;
import 'package:edna/pilot_activity.dart';
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournal, PlayerJournalEventRecord;
import 'package:edna/status/bookmarks_page.dart'
    show BookmarkButton, showBookmark;
import 'package:edna/status/galaxy_map_page.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/status/system_map_page.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import '../mock_preferences.dart';
import 'package:edna/preferences.dart' show forgetPreferences;

GalaxyAnnotations _annotations(final WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<GalaxyAnnotations>()
    .single;

void main() {
  setUpAll(PlayerJournal.new);
  setUp(() async {
    // Keep these map tests independent of the nebula catalogue and atlas.
    mockPreferences({
      'galaxy.layers': ['route'],
    });
    await EdnaAppSettings().initialize();
  });
  tearDown(() => NavRouteService.instance.publish(const NavRoute()));
  _appBarInfo();
  _nearby();
  _hyperspace();
  testWidgets('the HUD map listens for route updates on its own', (
    tester,
  ) async {
    final catalogue = GalaxyStars(
      data: RemoteData(persist: false, direct: (_, _) async => {'rows': []}),
    );
    const here = GalaxySystem(name: 'Sol', address: 1, x: 0, y: 0, z: 0);
    const stops = [
      RouteStop(system: 'Sol', address: 1, x: 0, y: 0, z: 0),
      RouteStop(system: 'Next', address: 2, x: 4, y: 0, z: 0),
    ];
    final session = SessionStorage()..clear();
    session.routePart.setFile(stops);
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyMapView(
          hud: GalaxyMapHud.orbit,
          catalogue: catalogue,
          current: here,
          surface: ({required frame, required onError}) =>
              const SizedBox.expand(),
        ),
      ),
    );
    expect(_annotations(tester).route.stops, stops);

    final service = NavRouteService.instance;
    service.applySnapshot(const NavRoute(stops: stops, position: 1).toJson());
    await tester.pump();
    expect(_annotations(tester).route.position, 1);

    service.applySnapshot(null);
    await tester.pump();
    expect(_annotations(tester).route.stops, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    service.publish(const NavRoute(stops: stops));
    expect(tester.takeException(), isNull);
  });
  testWidgets('the hyperspace HUD fits only when the panel opens', (
    tester,
  ) async {
    const here = GalaxySystem(name: 'Sol', address: 1, x: 0, y: 0, z: 0);
    const destination = RouteStop(
      system: 'Next',
      address: 2,
      x: 12,
      y: 1,
      z: 4,
    );
    const far = RouteStop(system: 'Far', address: 3, x: -800, y: 50, z: 150);
    const route = NavRoute(
      stops: [
        RouteStop(system: 'Sol', address: 1, x: 0, y: 0, z: 0),
        destination,
        far,
      ],
    );
    const size = Size(640, 400);
    final start = DateTime.utc(2026, 12, 20);
    final catalogue = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, query) async => query.containsKey('addresses')
            ? [
                [2, 'Next', 12, 1, 4, 'G'],
              ]
            : {'rows': []},
      ),
    );
    Future<void> show({
      List<RouteStop> itinerary = const [],
      bool arrived = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.fromSize(
            size: size,
            child: GalaxyMapView(
              hud: GalaxyMapHud.hyperspace,
              current: arrived ? destination.galaxySystem : here,
              catalogue: catalogue,
              jump: arrived
                  ? null
                  : HyperspaceLeg(
                      startedAt: start,
                      destination: destination.system,
                      destinationAddress: destination.address,
                      itinerary: itinerary,
                    ),
              now: () => start.add(hyperspaceCountdownDuration),
              surface: ({required frame, required onError}) =>
                  const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    final service = NavRouteService.instance;
    service.publish(route);
    await show();
    await tester.pump();
    final initial = _annotations(tester);
    final flight = initial.jump!;
    expect(flight.position, here.position);

    final fitted = initial.view;
    final safeArea = (Offset.zero & size).deflate(20);
    expect(fitted.size, size);
    expect(fitted.focus, isNot(systemFocus(here.position)));
    expect(fitted.focus.z, greaterThan(fitted.frustum.eye.z));
    expect(safeArea.contains(fitted.project(here.position)!), isTrue);
    expect(
      safeArea.contains(fitted.project(far.position!, clipDepth: false)!),
      isTrue,
    );
    await tester.pump(const Duration(seconds: 3));
    expect(_annotations(tester).view, same(fitted));
    expect(flight.position, isNot(here.position));

    final beforeClear = flight.progress;
    // The game can clear the final plotted leg well before FSDJump.
    service.applySnapshot(null);
    await tester.pump();
    expect(service.route.value.isEmpty, isTrue);
    final duringFlight = _annotations(tester);
    expect(duringFlight.route.destination, far);
    expect(duringFlight.view, same(fitted));
    expect(duringFlight.jump, same(flight));
    await tester.pump(const Duration(seconds: 3));
    expect(flight.progress, greaterThan(beforeClear));

    await show(arrived: true);
    final arrival = _annotations(tester);
    expect(arrival.jump, isNull);
    expect(arrival.route.isEmpty, isTrue);
    expect(arrival.view, same(fitted));
    expect(arrival.current?.position, destination.position);
    expect(arrival.selectionMarker, fitted.project(destination.position!));

    // The cockpit may only open once the route has already been cleared.
    await tester.pumpWidget(const SizedBox.shrink());
    await show(itinerary: const [destination, far]);
    final openedInFlight = _annotations(tester);
    expect(openedInFlight.route.destination, far);
    expect(openedInFlight.view.matrix, orderedEquals(fitted.matrix));

    // A route received after opening updates the map but leaves Follow on.
    await tester.pumpWidget(const SizedBox.shrink());
    await show();
    await tester.pump();
    final following = _annotations(tester).view;
    expect(following.focus, systemFocus(here.position));
    service.publish(route);
    await tester.pump();
    expect(_annotations(tester).route.destination, far);
    expect(_annotations(tester).view, same(following));
    await tester.pump(const Duration(seconds: 3));
    final moving = _annotations(tester);
    expect(moving.view.focus, isNot(following.focus));
    expect(moving.view.focus, systemFocus(moving.jump!.position));
    expect(moving.view.distance, following.distance);
  });
  testWidgets('System Map opens the system and body asked for', (tester) async {
    final session = SessionStorage()..clear();
    addTearDown(session.clear);
    session.bookmarksPart.bookmarks = const [
      Bookmark(id: '1', systemAddress: '2', customName: 'Home'),
    ];
    addTearDown(() => session.bookmarksPart.bookmarks = const []);
    const earth = SystemBody(id: 3, name: 'Earth', kind: BodyKind.planet);
    const next = SystemBody(id: 1, name: 'Next 1', kind: BodyKind.planet);
    final here = SystemMap(
      name: 'Sol',
      address: 1,
      bodies: const [earth],
      stations: [
        SystemStation.fromJson({
          'market_id': 77,
          'name': 'New name',
          'station_type': 'Installation',
        }),
        SystemStation.fromJson({
          'market_id': 78,
          'name': 'Village',
          'station_type': 'OnFootSettlement',
        }),
      ],
    );
    session.setSystemMap(here);
    final data = RemoteData.instance;
    final previous = data.remote;
    addTearDown(() => data.remote = previous);
    data.remote = (kind, params) async => switch (kind) {
      DataKind.systemScans => {
        'map': const SystemMap(
          name: 'Next',
          address: 2,
          bodies: [next],
        ).toJson(),
      },
      DataKind.edsmBodies => null,
      _ =>
        '$params'.contains('99') || params['prefix'] == 'oMe'
            ? []
            : [
                ['2', 'Next', 4, 0, 0, null],
              ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const EdnaAppBarTitle(page: 'system_map')),
          body: const SystemMapPage(),
        ),
      ),
    );
    SystemMap map() =>
        tester.widget<SystemMapView>(find.byType(SystemMapView)).map;
    addTearDown(() {
      pageRequest.value = null;
      galaxyMapFocus.value = null;
    });
    showBookmark(
      const Bookmark(id: 'system:1', systemAddress: '1', system: 'Sol'),
    );
    expect(pageRequest.value, 'galaxy_map');
    expect(galaxyMapFocus.value?.address, '1');
    final open = find.byKey(const ValueKey('body-bookmark'));
    Future<void> ask(String name, String address, String? body) async {
      systemMapFocus.value = (
        name: name,
        address: address,
        body: body,
        bodyId: null,
        marketId: null,
        position: null,
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    expect(open, findsNothing);
    await ask('Sol', '1', 'Earth');
    expect(map(), same(here));
    expect(open, findsOneWidget);
    showBookmark(
      const Bookmark(
        id: 'market:77',
        system: 'Sol',
        systemAddress: '1',
        station: 'Old name',
        marketId: 77,
        type: BookmarkKind.station,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final station = tester.widget<BookmarkButton>(open).targets.single;
    expect(station.kind, BookmarkKind.station);
    expect(station.params['marketId'], 77);
    expect(station.label, 'New name');
    expect(pageRequest.value, 'system_map');
    showBookmark(
      const Bookmark(
        id: 'market:78',
        system: 'Sol',
        systemAddress: '1',
        station: 'Village',
        marketId: 78,
        type: BookmarkKind.settlement,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester.widget<BookmarkButton>(open).targets.single.kind,
      BookmarkKind.settlement,
    );
    showBookmark(
      const Bookmark(
        id: 'body:1:3',
        system: 'Sol',
        systemAddress: '1',
        body: 'Earth',
        bodyId: 3,
        type: BookmarkKind.body,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester.widget<BookmarkButton>(open).targets.single.kind,
      BookmarkKind.body,
    );
    await ask('Next', '2', 'Next 1');
    expect(map().address, 2);
    expect(
      find.descendant(
        of: find.byType(EdnaAppBarTitle),
        matching: find.text('NEXT'),
      ),
      findsOneWidget,
    );
    expect(open, findsOneWidget);
    // Unknown: said so, and the page stays where it was.
    await ask('Nowhere', '99', null);
    expect(map().address, 2);
    expect(find.textContaining('Nowhere'), findsOneWidget);
    // Back home, without a body.
    await ask('Sol', '1', null);
    expect(map(), same(here));
    expect(open, findsNothing);
    expect(systemMapFocus.value, isNull);
    final current = find.byTooltip('Current system');
    expect(
      tester.getCenter(current).dx,
      lessThan(tester.getRect(find.byType(GalaxySearch)).left),
    );
    bool currentEnabled() =>
        tester
            .widget<SystemSearchBar>(find.byType(SystemSearchBar))
            .onCurrent !=
        null;
    expect(currentEnabled(), isFalse);
    await tester.enterText(find.byType(TextField), 'oMe');
    await tester.pump(const Duration(milliseconds: 170));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next (Home)'));
    await tester.pumpAndSettle();
    expect(map().address, 2);
    expect(currentEnabled(), isTrue);
    await tester.tap(current);
    await tester.pumpAndSettle();
    expect(currentEnabled(), isFalse);
    expect(map(), same(here));

    ScaffoldMessenger.of(
      tester.element(find.byType(SystemMapPage)),
    ).removeCurrentSnackBar();
    // Both FSDJump and CarrierJump publish a partial live map before the
    // stored bodies arrive. Neither update should replace the mounted view.
    await ask('Next', '2', 'Next 1');
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final camera = tester.state(find.byType(OrreryView));
    final panel = tester.element(open);
    const loading = SystemMap(name: 'Next', address: 2, loadingScans: true);
    session.setSystemMap(SystemMap.tryFromJson(loading.toJson()));
    await tester.pump();
    expect(map().bodies.single.name, 'Next 1');
    expect(tester.element(open), same(panel));
    expect(tester.state(find.byType(OrreryView)), same(camera));
    const arrived = SystemMap(
      name: 'Next',
      address: 2,
      bodies: [next],
      edsm: EdsmStatus.ok,
    );
    session.setSystemMap(arrived);
    await tester.pump();
    expect(map(), same(arrived));
    expect(currentEnabled(), isFalse);
    expect(tester.element(open), same(panel));
    expect(tester.state(find.byType(OrreryView)), same(camera));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('System Map follows the Galaxy selection until it is cleared', (
    tester,
  ) async {
    final session = SessionStorage()..clear();
    addTearDown(session.clear);
    const here = SystemMap(name: 'Sol', address: 1);
    const target = SystemMap(
      name: 'Next',
      address: 2,
      edsm: EdsmStatus.ok,
      bodies: [
        SystemBody(id: 0, name: 'Next', kind: BodyKind.star, knownToEdsm: true),
      ],
    );
    session.setSystemMap(here);
    final data = RemoteData.instance;
    final previous = data.remote;
    addTearDown(() => data.remote = previous);
    var requests = 0;
    var reads = 0;
    data.remote = (kind, params) async {
      if (params['cacheOnly'] == true) {
        expect(kind, DataKind.edsmBodies);
        expect(params['name'], 'Next');
        return target.toJson();
      }
      expect(params, {'name': 'Next', 'address': '2'});
      if (kind == DataKind.systemScans) {
        reads++;
        if (reads == 1) return null;
        return {
          'map': const SystemMap(
            name: 'Next',
            address: 2,
            allBodiesFound: true,
            bodies: [
              SystemBody(
                id: 0,
                name: 'Next',
                kind: BodyKind.star,
                scannedByPlayer: true,
                solarMasses: 1.3,
              ),
              SystemBody(id: 1, name: 'Next 1', kind: BodyKind.planet),
            ],
          ).toJson(),
          'survey': {'system': 'Next', 'address': 2, 'honked': true},
        };
      }
      expect(kind, DataKind.edsmBodies);
      requests++;
      return SystemMap(
        name: target.name,
        address: target.address,
        edsm: target.edsm,
        bodies: [
          ...target.bodies,
          SystemBody.fromEdsm({
            'id': 75,
            'name': 'Next Test Body',
            'type': 'Star',
          })!,
        ],
      ).toJson();
    };
    const stop = RouteStop(system: 'Next', address: 2, x: 4, y: 0, z: 0);
    final catalogue = GalaxyStars(
      data: RemoteData(persist: false, direct: (_, _) async => {'rows': []}),
    );
    NavRouteService.instance.publish(
      const NavRoute(
        stops: [
          RouteStop(system: 'Sol', address: 1, x: 0, y: 0, z: 0),
          stop,
        ],
      ),
    );
    Future<void> show({required bool galaxy}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: EdnaAppBarTitle(
                page: galaxy ? 'galaxy_map' : 'system_map',
              ),
            ),
            body: galaxy
                ? GalaxyMapView(
                    key: const PageStorageKey('map'),
                    current: const GalaxySystem(
                      name: 'Sol',
                      address: 1,
                      x: 0,
                      y: 0,
                      z: 0,
                    ),
                    catalogue: catalogue,
                    surface: ({required frame, required onError}) =>
                        const SizedBox.expand(),
                  )
                : const SystemMapPage(),
          ),
        ),
      );
      await tester.pump();
    }

    SystemMap map() =>
        tester.widget<SystemMapView>(find.byType(SystemMapView)).map;
    Finder title(String name) => find.descendant(
      of: find.byType(EdnaAppBarTitle),
      matching: find.text(name),
    );
    await show(galaxy: false);
    expect(map(), same(here));
    addTearDown(() => galaxyMapCenter.value = null);
    await show(galaxy: true);
    final orbit = tester
        .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
        .camera;
    final boxel = galaxyMapCenter.value!.boxel;
    expect(boxel.procedural, startsWith('Wregoe '));
    expect(
      title('${boxel.name}  (${boxel.procedural})'.toUpperCase()),
      findsOneWidget,
    );
    expect(title('0 / 0 / 0'), findsOneWidget);
    // The title follows the camera, not the commander.
    final focus = orbit.focus;
    orbit.centerOn(
      systemFocus((x: 25.2, y: -20.9, z: 25899.9)),
      animate: false,
    );
    await tester.pump();
    await tester.pump();
    expect(galaxyMapCenter.value!.boxel.name, startsWith('Stuemeae '));
    expect(title('25 / -21 / 25,900'), findsOneWidget);
    // Zoomed out, only the sector is left.
    final pose = orbit.pose;
    orbit.topView(_annotations(tester).view.size, animate: false);
    await tester.pump();
    await tester.pump();
    expect(title('STUEMEAE'), findsOneWidget);
    orbit.resetView(animate: false);
    expect(orbit.pose, pose);
    orbit.centerOn(focus, animate: false);
    await tester.pump();
    final point = _annotations(tester).view.project(stop.position!)!;
    await tester.tapAt(
      tester.getTopLeft(find.byType(GalaxyNavigation)) + point,
    );
    await tester.pump();
    expect(_annotations(tester).selected?.address, 2);
    expect(requests, 0);
    await show(galaxy: false);
    await tester.pump();
    expect(title('SYSTEM MAP'), findsNothing);
    expect(title('NEXT'), findsOneWidget);
    expect(map().address, 2);
    expect(session.systemMap, same(here));
    expect(map().knownBodies, 2);
    expect(requests, 1);
    EdnaAppSettings().pilotActivity = PilotActivity.exploration;
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(map().knownBodies, 2);
    expect(requests, 1);
    final edit = GalaxyCellsMessage.tryDecode(
      const GalaxyCellsMessage({}, edsmSystem: 'next').encode(),
    )!;
    GalaxyCellChanges.remote.publishEdsmChange(edit.edsmSystem!);
    await tester.pump();
    await tester.pump();
    expect(map().bodies.single.name, 'Next');
    // Same name, different address. Telemetry must not start a second request.
    session.setSystemMap(const SystemMap(name: 'Next', address: 3));
    await tester.pump();
    expect(map().address, 2);
    GalaxyCellChanges.remote.publishScans({3});
    await tester.pump();
    expect(reads, 1);
    final update = GalaxyCellsMessage.tryDecode(
      const GalaxyCellsMessage({}, scans: {2, 9007199254740993}).encode(),
    )!;
    expect(update.scans, {2, 9007199254740993});
    GalaxyCellChanges.remote.publishScans(update.scans);
    await tester.pump();
    await tester.pump();
    expect(reads, 2);
    expect(map().allBodiesFound, isTrue);
    expect(map().knownBodies, 2);
    expect(map().bodies.first.scannedByPlayer, isTrue);
    expect(map().bodies.first.knownToEdsm, isTrue);
    expect(map().bodies.first.solarMasses, 1.3);
    expect(
      tester.widget<SystemMapView>(find.byType(SystemMapView)).survey.honked,
      isTrue,
    );
    expect(session.systemMap!.address, 3);
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pump();
    expect(tester.widget<OrreryView>(find.byType(OrreryView)).map.address, 2);
    // The journal takes precedence on arrival even after a rename.
    const arrival = SystemMap(
      name: 'Renamed',
      address: 2,
      allBodiesFound: true,
    );
    session.setSystemMap(arrival);
    await tester.pump();
    expect(map(), same(arrival));
    expect(title('RENAMED'), findsOneWidget);
    await show(galaxy: true);
    expect(_annotations(tester).selected?.address, 2);
    await tester.tapAt(const Offset(90, 240));
    await tester.pump();
    expect(_annotations(tester).selected, isNull);
    session.setSystemMap(here);
    await show(galaxy: false);
    expect(map(), same(here));
    expect(title('SOL'), findsOneWidget);
    expect(requests, 1);
  });
  test(
    'the live position reaches clients before the map catalogue updates',
    () {
      final session = SessionStorage()..clear();
      addTearDown(session.clear);
      const previous = GalaxySystem(
        name: 'Departure',
        address: 1,
        x: 0,
        y: 0,
        z: 0,
      );
      session.setGalaxyMap(const GalaxyMap(current: previous));
      session.jumpLog.apply(
        PlayerJournalEventRecord.fromJson({
          'event': 'CarrierJump',
          'timestamp': '2026-12-13T10:00:00Z',
          'StarSystem': 'Arrival',
          'SystemAddress': 2,
          'StarPos': [30, 2, 0],
        }),
      );
      final state = GameStateMessage.tryDecode(
        WebsocketServer().currentGameState().encode(),
      )!;

      session.applyServerState(state);
      expect(session.jumpLog.current, isNull);
      expect(session.galaxyMap?.current?.name, 'Departure');
      expect(session.currentGalaxySystem?.name, 'Arrival');
      session.applyServerState(null);
      expect(session.currentGalaxySystem, isNull);
    },
  );
  testWidgets('search shows the matching alias but selects the current name', (
    tester,
  ) async {
    const alias = 'Ceeckia ZQ-L c24-0';
    const system = [81973396946, 'Beagle Point', -1111, -134, 65269, null];
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async => [
        [...system, if (params['prefix'] == 'Ceeckia') alias],
      ],
    );
    GalaxySystem? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalaxySearch(
            catalogue: GalaxyStars(data: data),
            onSelected: (system) => selected = system,
          ),
        ),
      ),
    );
    Future<void> search(final String prefix) async {
      await tester.enterText(find.byType(TextField), prefix);
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pumpAndSettle();
    }

    await search('Bea');
    expect(find.text('Beagle Point'), findsOneWidget);
    await search('Ceeckia');
    await tester.tap(find.text('Beagle Point ($alias)'));
    await tester.pump(const Duration(milliseconds: 160));
    expect(selected?.name, 'Beagle Point');
    expect(selected?.address, 81973396946);
  });
  testWidgets(
    'search and camera controls preserve the view across navigation',
    (tester) async {
      const current = GalaxySystem(name: 'Sol', address: 1, x: 0, y: 0, z: 0);
      final searches = <String>[];
      final catalogue = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (kind, params) async {
            if (params['prefix'] case final String prefix) {
              searches.add(prefix);
              return [
                [2, 'Okinura', 22, 5, 37, 'F'],
              ];
            }
            if (params.containsKey('cells')) {
              return {'rows': []};
            }
            return [];
          },
        ),
      );
      final bucket = PageStorageBucket();
      Future<void> show({bool visible = true, GalaxySystem player = current}) =>
          tester.pumpWidget(
            MaterialApp(
              home: PageStorage(
                bucket: bucket,
                child: visible
                    ? GalaxyMapView(
                        key: const PageStorageKey('map'),
                        catalogue: catalogue,
                        current: player,
                        surface: ({required frame, required onError}) =>
                            const SizedBox.expand(),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          );
      OrbitCamera camera() =>
          tester.widget<GalaxyNavigation>(find.byType(GalaxyNavigation)).camera;
      Future<void> finishAnimation() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));
      }

      await show();
      camera().rotate(0.5, 0.1);
      camera().zoom(2, _annotations(tester).view.size);
      final before = camera().pose;
      await tester.enterText(find.byType(TextField), 'Oki');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 160));
      await finishAnimation();
      expect(searches, ['Oki']);
      expect(camera().focus, (x: 22.0, y: 4.5, z: 37.0));
      expect(camera().pose.azimuth, before.azimuth);
      expect(camera().elevation, before.elevation);
      expect(camera().distance, before.distance);

      // Reusing a suggestion after panning must fly back even though the
      // selected star and the contents of the search field haven't changed.
      final destination = camera().pose;
      final suggestion = find.widgetWithText(InkWell, 'Okinura');
      for (final byKeyboard in [false, true]) {
        await tester.dragFrom(const Offset(300, 240), const Offset(80, 0));
        await tester.pump();
        expect(camera().focus, isNot(destination.focus));
        await tester.tap(find.byType(TextField));
        await tester.pump();
        expect(suggestion, findsOneWidget);
        if (byKeyboard) {
          await tester.testTextInput.receiveAction(TextInputAction.search);
        } else {
          await tester.tap(suggestion);
        }
        await tester.pump(const Duration(milliseconds: 160));
        await finishAnimation();
        expect(camera().pose, destination);
        expect(suggestion, findsNothing);
      }
      expect(searches, ['Oki']);

      await tester.tap(find.byTooltip('Zoom Out'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(camera().distance, greaterThan(before.distance));
      expect(camera().centering, isTrue);
      await tester.pump(const Duration(milliseconds: 250));
      final top = camera().pose;
      expect(top.focus, (x: 22.0, y: 4.5, z: 37.0));
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(300, 240),
          scrollDelta: Offset(0, 100),
        ),
      );
      await tester.pump();
      expect(camera().pose, top);
      await show(visible: false);
      const newPosition = GalaxySystem(
        name: 'New position',
        x: 11,
        y: 2,
        z: 13,
      );
      await show(player: newPosition);
      expect(camera().pose, top);
      await tester.tap(find.byTooltip('Zoom In'));
      await finishAnimation();
      expect(camera().pose.focus, top.focus);
      expect(camera().distance, 24);
      expect(camera().elevation, 0.64);
      await tester.tap(find.byTooltip('Current system'));
      await finishAnimation();
      expect(camera().focus, systemFocus(newPosition.position));
      expect(camera().following, isTrue);
    },
  );
  testWidgets(
    'the player marker moves separately from the camera until followed',
    (tester) async {
      const departure = GalaxySystem(
        name: 'Departure',
        address: 1,
        x: 0,
        y: 0,
        z: 0,
      );
      const arrival = GalaxySystem(
        name: 'Arrival',
        address: 2,
        x: 35,
        y: 1,
        z: 5,
      );
      const next = GalaxySystem(name: 'Next', address: 3, x: 60, y: 2, z: 30);
      const finalStop = GalaxySystem(
        name: 'Final',
        address: 4,
        x: 80,
        y: 7,
        z: 50,
      );
      final catalogue = GalaxyStars(
        data: RemoteData(persist: false, direct: (_, _) async => {'rows': []}),
      );
      final bucket = PageStorageBucket();
      Future<void> show(final GalaxySystem? player) => tester.pumpWidget(
        MaterialApp(
          home: PageStorage(
            bucket: bucket,
            child: player == null
                ? const SizedBox.shrink()
                : GalaxyMapView(
                    key: const PageStorageKey('follow'),
                    current: player,
                    catalogue: catalogue,
                    surface: ({required frame, required onError}) =>
                        const SizedBox.expand(),
                  ),
          ),
        ),
      );
      OrbitCamera camera() =>
          tester.widget<GalaxyNavigation>(find.byType(GalaxyNavigation)).camera;
      Future<void> finishAnimation() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await show(departure);
      await tester.tap(find.byTooltip('Zoom Out'));
      await finishAnimation();
      final before = camera().pose;
      expect(_annotations(tester).selected, isNull);
      final oldPoint = _annotations(tester).playerMarker;
      await show(arrival);
      expect(camera().pose, before);
      final overlay = _annotations(tester);
      final marker = overlay.playerMarker!;
      expect(marker, isNot(oldPoint));
      expect(
        overlay.view.depth(arrival.position),
        greaterThan(overlay.view.frustum.far),
      );
      expect(overlay.stars, isEmpty);
      final markerWidget = tester.widget<GalaxyPositionMarker>(
        find.byKey(const ValueKey('galaxy-player-marker')),
      );
      expect(markerWidget.color, galaxyPlayerColor);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(250, 230));
      await mouse.moveTo(marker);
      await tester.pump();
      expect(_annotations(tester).hovered, arrival);
      await tester.tapAt(marker);
      await tester.pump();
      expect(_annotations(tester).selected, arrival);
      expect(_annotations(tester).selectionMarker, marker);
      expect(_annotations(tester).playerMarker, isNull);
      expect(camera().following, isFalse);
      Color? currentColor() =>
          tester.widget<Icon>(find.byIcon(Icons.my_location)).color;
      expect(currentColor(), EdnaTheme.orange);
      expect(camera().pose, before);

      await tester.tap(find.byTooltip('Current system'));
      await finishAnimation();
      expect(camera().following, isTrue);
      expect(camera().focus, systemFocus(arrival.position));
      expect(currentColor(), Colors.white);
      await tester.tap(find.byTooltip('Zoom In'));
      await finishAnimation();
      camera().rotate(0.5, 0.1);
      camera().zoom(2, _annotations(tester).view.size);
      final orientation = camera().pose;
      await show(next);
      await finishAnimation();
      expect(camera().focus, systemFocus(next.position));
      expect(camera().pose.azimuth, orientation.azimuth);
      expect(camera().elevation, orientation.elevation);
      expect(camera().distance, orientation.distance);
      expect(camera().following, isTrue);

      await show(null);
      await show(finalStop);
      expect(camera().focus, systemFocus(finalStop.position));
      expect(camera().following, isTrue);
      camera().move(12, 0, 0);
      final manual = camera().pose;
      await tester.pump();
      expect(currentColor(), EdnaTheme.orange);
      expect(camera().following, isFalse);
      await show(next);
      await finishAnimation();
      expect(camera().pose, manual);
      await mouse.removePointer();
    },
  );

  testWidgets(
    'remaining route frames and selects stars outside the catalogue',
    (tester) async {
      const route = NavRoute(
        position: 1,
        stops: [
          RouteStop(system: 'Flown', x: -12000, y: 0, z: -7000),
          RouteStop(system: 'Current', x: 120, y: 25, z: 50),
          RouteStop(system: 'Next', x: 240, y: 30, z: 60),
          RouteStop(system: 'Destination', x: 440, y: 30, z: 20),
        ],
      );
      final catalogue = GalaxyStars(
        data: RemoteData(persist: false, direct: (_, _) async => {'rows': []}),
      );
      NavRouteService.instance.publish(route);
      await tester.pumpWidget(
        MaterialApp(
          home: GalaxyMapView(
            catalogue: catalogue,
            surface: ({required frame, required onError}) =>
                const SizedBox.expand(),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Fit Remaining Route'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final overlay = _annotations(tester);
      final view = overlay.view;
      expect(view.distance, lessThan(1000));
      expect(view.project(route.stops.first.position!), isNull);
      final waypoint = view.project(route.stops[2].position!)!;
      expect(
        view.depth(route.stops[2].position!),
        greaterThan(view.frustum.far),
      );
      expect(overlay.stars, isEmpty);
      await tester.tapAt(waypoint);
      await tester.pump();
      expect(_annotations(tester).selected?.name, 'Next');
    },
  );

  testWidgets(
    'an empty layer selection and the history period survive a restart',
    (tester) async {
      const sol = RouteStop(system: 'Sol', x: 0, y: 0, z: 0);
      const first = NavRoute(
        stops: [
          sol,
          RouteStop(system: 'Next', x: 5, y: 1, z: 0),
        ],
      );
      const second = NavRoute(
        stops: [
          sol,
          RouteStop(system: 'New target', x: 8, y: 2, z: 0),
        ],
      );
      final catalogue = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) async {
            expect(params.containsKey('cells'), isTrue);
            return {'rows': []};
          },
        ),
      );
      Future<void> show(NavRoute? route) {
        NavRouteService.instance.publish(route ?? const NavRoute());
        return tester.pumpWidget(
          MaterialApp(
            home: route == null
                ? const SizedBox.shrink()
                : GalaxyMapView(
                    catalogue: catalogue,
                    surface: ({required frame, required onError}) =>
                        const SizedBox.expand(),
                  ),
          ),
        );
      }

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pump();
      }

      await show(first);
      expect(_annotations(tester).route, same(first));
      await tap(find.byTooltip('Map layers'));
      await tap(find.text('Nav Route'));
      expect(_annotations(tester).route.isEmpty, isTrue);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.route_outlined),
            )
            .onPressed,
        isNull,
      );
      await tap(find.byTooltip('Flight history options'));
      final week = find.widgetWithText(ChoiceChip, 'Week (7 d)');
      await tap(week);
      await tap(find.byTooltip('Back to map layers'));
      await show(null);
      forgetPreferences();
      await EdnaAppSettings().initialize();
      expect(EdnaAppSettings().galaxyLayers, isEmpty);
      await show(second);
      expect(_annotations(tester).route.isEmpty, isTrue);
      await tap(find.byTooltip('Map layers'));
      await tap(find.text('Nav Route'));
      expect(_annotations(tester).route, same(second));
      await tap(find.byTooltip('Flight history options'));
      expect(tester.widget<ChoiceChip>(week).selected, isTrue);
      await show(null);
    },
  );

  testWidgets('the history follows the latest visits and can be turned off', (
    tester,
  ) async {
    final changes = GalaxyCellChanges();
    final requests = <(int, int)>[];
    var now = 1800000000;
    const day = Duration.secondsPerDay;
    final visits = <List<Object?>>[
      [1, 'Sol', 0, 0, 0, 'G', now - day],
      [2, 'Visit B', 5, 0, 0, 'M', now],
    ];
    final catalogue = GalaxyStars(
      cellChanges: changes,
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          if (params['history'] case [final int from, final int to]) {
            expect(params['commander'], 'F1');
            requests.add((from, to));
            return visits.where((row) {
              final at = row.last as int;
              return at >= from && at <= to;
            }).toList();
          }
          return {'rows': []};
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyMapView(
          catalogue: catalogue,
          commander: 'F1',
          now: () =>
              DateTime.fromMillisecondsSinceEpoch(now * 1000, isUtc: true),
          surface: ({required frame, required onError}) =>
              const SizedBox.expand(),
        ),
      ),
    );
    final fit = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.route_outlined),
    );
    expect(fit.onPressed, isNull);
    expect(requests, isEmpty);
    await tester.tap(find.byTooltip('Map layers'));
    await tester.pump();
    await tester.tap(find.text('Flight history'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(requests, [(now - day, now)]);
    expect(_annotations(tester).history.map((s) => s?.name), [
      'Sol',
      'Visit B',
    ]);
    // The oldest visit expires even without a new jump or a database read.
    now++;
    await tester.pump(const Duration(seconds: 1));
    expect(_annotations(tester).history.single?.name, 'Visit B');
    expect(requests, hasLength(1));
    expect(find.text('Month (31 d)'), findsNothing);
    await tester.tap(find.byTooltip('Flight history options'));
    await tester.pump();
    await tester.tap(find.text('Month (31 d)'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(requests.last, (now - 31 * day, now));
    now += 60;
    visits.add([3, 'Visit C', 9, 0, 0, 'K', now]);
    changes.publishVisits();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(requests, hasLength(3));
    expect(requests.last, (now - 31 * day, now));
    expect(_annotations(tester).history.map((s) => s?.name), [
      'Sol',
      'Visit B',
      'Visit C',
    ]);
    await tester.tap(find.byTooltip('Back to map layers'));
    await tester.pump();
    await tester.tap(find.text('Flight history'));
    changes.publishVisits();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_annotations(tester).history, isEmpty);
    expect(requests, hasLength(3));
  });

  testWidgets('distant stars can be bookmarked, picked and copied by name', (
    tester,
  ) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    const star = GalaxySystem(
      name: 'Distant AA-A b1-2',
      x: 0,
      y: 0,
      z: 0,
      addressKey: '19919648686512641',
    );
    const next = GalaxySystem(name: 'Next', x: 29000, y: 0, z: 0, address: 53);
    final storage = SessionStorage()..bookmarksPart.store = BookmarkStore();
    addTearDown(() {
      storage.bookmarksPart.store = null;
      storage.bookmarksPart.bookmarks = const [];
    });
    final changes = GalaxyCellChanges();
    var x = 0.0;
    final catalogue = GalaxyStars(
      cellChanges: changes,
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          if (params.containsKey('addresses')) {
            expect(params['addresses'], [star.addressKey]);
            return [
              [star.addressKey, star.name, x, 0, 0, null],
            ];
          }
          return {'rows': []};
        },
      ),
    );
    Future<void> show(final GalaxySystem player) => tester.pumpWidget(
      MaterialApp(
        home: ListenableBuilder(
          listenable: storage,
          builder: (_, _) => GalaxyMapView(
            catalogue: catalogue,
            current: player,
            bookmarks: storage.bookmarks,
            surface: ({required frame, required onError}) =>
                const SizedBox.expand(),
          ),
        ),
      ),
    );
    await show(star);
    final copyButton = find.widgetWithIcon(IconButton, Icons.copy);
    expect(tester.widget<IconButton>(copyButton).onPressed, isNull);
    expect(
      tester.getCenter(copyButton).dx,
      greaterThan(tester.getCenter(find.byTooltip('Add Bookmark')).dx),
    );
    await tester.tap(find.byTooltip('Zoom Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final point = _annotations(tester).playerMarker!;
    await tester.tapAt(point);
    await tester.pump();
    expect(_annotations(tester).selected?.addressKey, star.addressKey);
    final addButton = find.widgetWithIcon(
      IconButton,
      Icons.bookmark_add_outlined,
    );
    expect(tester.widget<IconButton>(addButton).onPressed, isNotNull);
    await tester.tap(addButton);
    await tester.pump();
    expect(storage.bookmarks.single.systemAddress, star.addressKey);
    expect(find.byTooltip('Remove Bookmark'), findsOneWidget);

    await show(next);
    await tester.tapAt(const Offset(250, 220));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final map = _annotations(tester);
    expect(map.selected, isNull);
    expect(tester.widget<IconButton>(copyButton).onPressed, isNull);
    expect(map.stars, isEmpty);
    expect(map.view.depth(star.position), greaterThan(map.view.frustum.far));
    final icon = point.translate(0, -11);
    expect(map.systemAt(icon), isNull);
    expect(map.systemAt(point)?.addressKey, star.addressKey);
    final oldPin = map.bookmarks.single;
    expect(oldPin.color, bookmarkCategoryColor(0));
    await storage.bookmarksPart.handle(
      BookmarkRequestMessage(BookmarkOp.update, {
        'id': storage.bookmarks.single.id,
        'category': 1,
      }),
    );
    await tester.pump();
    expect(_annotations(tester).bookmarks.single, (
      star: oldPin.star,
      color: bookmarkCategoryColor(1),
    ));

    x = 6000;
    changes.publish({galaxyCell(0, 0, 0)!, galaxyCell(x, 0, 0)!});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final moved = _annotations(tester);
    final movedPoint = moved.view.project((
      x: x,
      y: 0.0,
      z: 0.0,
    ), clipDepth: false)!;
    expect(moved.systemAt(point), isNull);
    expect(moved.systemAt(movedPoint)?.x, x);
    await tester.tapAt(movedPoint);
    await tester.pump();
    expect(_annotations(tester).selected?.addressKey, star.addressKey);
    await tester.tap(copyButton);
    await tester.pump();
    expect(copied, star.name);
    await tester.tap(find.byTooltip('Remove Bookmark'));
    await tester.pump();
    expect(storage.bookmarks, isEmpty);
    expect(find.byTooltip('Add Bookmark'), findsOneWidget);
  });

  testWidgets('the live route and a newly committed star appear in place', (
    tester,
  ) async {
    var changed = false;
    final updates = GalaxyCellChanges();
    final queries = <List<int>>[];
    final cell = galaxyCell(0, 0, 0)!;
    final catalogue = GalaxyStars(
      cellChanges: updates,
      data: RemoteData(
        persist: false,
        direct: (kind, params) async {
          final ids = params['cells'] as List<int>;
          queries.add(ids);
          return {
            'rows': [
              if (changed && ids.contains(cell)) [1, 'New star', 0, 0, 0, 'G'],
            ],
          };
        },
      ),
    );
    const route = NavRoute(
      stops: [
        RouteStop(system: 'From', x: -1, y: 0, z: 0),
        RouteStop(system: 'To', x: 1, y: 0, z: 0),
      ],
    );
    NavRouteService.instance.publish(route);
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyMapView(
          catalogue: catalogue,
          surface: ({required frame, required onError}) =>
              const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    final annotations = _annotations(tester);
    expect(annotations.stars, isEmpty);
    final canvas = TestRecordingCanvas();
    annotations.paint(canvas, annotations.view.size);
    expect(
      canvas.invocations.any((call) => call.invocation.memberName == #drawLine),
      isTrue,
    );
    queries.clear();
    updates.publish({0});
    await tester.pump(const Duration(seconds: 4));
    expect(queries, isEmpty);
    changed = true;
    updates.publish({cell, 0});
    await tester.pump();
    await tester.pump();
    expect(_annotations(tester).stars.single.name, 'New star');
    expect(queries, [
      [cell],
    ]);
    NavRouteService.instance.publish(const NavRoute());
    await tester.pump();
    expect(_annotations(tester).route.stops, isEmpty);
  });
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

  test('light year labels', () {
    expect(formatLightYears(25000), '25 kly');
    expect(formatLightYears(5), '5.0 ly');
  });

  test('each database row supplies a star coloured and sized by class', () {
    const stars = [
      GalaxySystem(address: 1, name: 'A', x: 1, y: 2, z: 3, starClass: 'M'),
      GalaxySystem(address: 2, name: 'B', x: 4, y: 5, z: 6, starClass: 'O'),
      GalaxySystem(address: 3, name: 'C', x: 7, y: 8, z: 9),
    ];
    final points = packStars(stars, arrival: 0.5, previous: {'2'});
    expect(points, hasLength(stars.length * starStride));
    expect(points.take(4), [1, 2, 3, 0.5]);
    expect(points[starStride + 3], -1);
    expect(points[4], greaterThan(points[6]));
    expect(points[starStride + 4], lessThan(points[starStride + 6]));
    expect(points[7], closeTo(0.83, 1e-6));
    expect(points[starStride + 7], closeTo(1.38, 1e-6));
    expect(points[2 * starStride + 7], closeTo(0.87, 1e-6));
    expect(starColor('M (Red dwarf) Star'), starColor('M'));
    expect(starColor('Neutron Star'), starColor('N'));
    expect(starColor('White Dwarf (DA) Star'), starColor('DA'));
    expect(starColor(null), starColor(''));
    expect(packStars(const []), isEmpty);
  });

  test('star controls update GPU uniforms without repacking cells', () {
    final cell = packStars(const [GalaxySystem(name: 'A', x: 1, y: 2, z: 3)]);
    final second = packStars(const [GalaxySystem(name: 'B', x: 4, y: 5, z: 6)]);
    final options = const GalaxyMapOptions()
        .withValue(MapOption.starNear, 2)
        .withValue(MapOption.starFar, 125)
        .withValue(MapOption.starScale, 7)
        .withValue(MapOption.starSizeVariation, 1.5)
        .withValue(MapOption.starDistanceFalloff, 3)
        .withValue(MapOption.starOpacityFalloff, -2);
    final camera = OrbitCamera(options: options);
    addTearDown(camera.dispose);
    final view = camera.view(const Size(1280, 720));
    final frame = GalaxyFrame(
      view: view,
      grid: GalaxyGrid(view),
      dpr: 2,
      seconds: 1,
      systems: [cell, second],
    );
    final cells = [cell, second];
    final blocks = <List<double>>[];
    frame.draw((layer, vertices, count, uniforms) {
      if (layer != GalaxyLayer.systems) return;
      expect(vertices, same(cells[blocks.length]));
      expect(count, 1);
      blocks.add(uniforms);
    });
    // Only the instance buffer changes between star draws.
    expect(blocks, hasLength(2));
    final starUniforms = blocks.first;
    expect(blocks.last, same(starUniforms));
    expect(starUniforms.sublist(25, 27), [2, 125]);
    expect(starUniforms.sublist(28), [7, 1.5, 3, -2]);
  });

  for (final known in [true, false]) {
    testWidgets('open the map with a ${known ? "known" : "missing"} position', (
      tester,
    ) async {
      const current = GalaxySystem(
        name: 'Old name',
        address: 42,
        x: -300,
        y: 8,
        z: 12345,
      );
      final catalogue = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (kind, params) async {
            expect(kind, DataKind.galaxyStars);
            expect(params.keys, ['cells']);
            return {
              'rows': [
                if (known) [42, 'New name', -300, 8, 12345, 'G'],
              ],
            };
          },
        ),
      );
      late GalaxyFrame scene;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalaxyMapView(
              current: known ? current : null,
              catalogue: catalogue,
              surface: ({required frame, required onError}) {
                scene = frame;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      final map = _annotations(tester);
      expect(
        map.view.focus,
        known ? systemFocus(current.position) : (x: 0, y: 0, z: 0),
      );
      expect(map.selected, isNull);
      expect(map.playerMarker, known ? isNotNull : isNull);
      expect(map.stars, hasLength(known ? 1 : 0));
      final layers = <GalaxyLayer, int>{};
      scene.draw((layer, _, count, _) => layers[layer] = count);
      expect(layers.keys, [
        GalaxyLayer.background,
        GalaxyLayer.grid,
        if (known) GalaxyLayer.systems,
      ]);
      if (known) expect(layers[GalaxyLayer.systems], 1);
      expect(find.byKey(const ValueKey('galaxy-search')), findsNothing);
    });
  }

  testWidgets('crossing a cell boundary reuses the packed star buffers', (
    tester,
  ) async {
    // At the default zoom the view fits within each of these adjacent cells.
    // A view centred on their shared face at X = 15 needs both.
    final left = galaxyCell(-25, 15, 5)!;
    final right = galaxyCell(55, 15, 5)!;
    final requests = <List<int>>[];
    final catalogue = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (kind, params) async {
          expect(kind, DataKind.galaxyStars);
          final ids = (params['cells'] as List<Object?>).cast<int>();
          requests.add(ids);
          return {
            'rows': [
              if (ids.contains(left)) [1, 'A', -25, 15, 5, 'G'],
              if (ids.contains(right)) [2, 'B', 55, 15, 5, 'M'],
            ],
          };
        },
      ),
    );
    late GalaxyFrame scene;
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyMapView(
          current: const GalaxySystem(
            address: 1,
            name: 'A',
            x: -25,
            y: 15,
            z: 5,
          ),
          catalogue: catalogue,
          surface: ({required frame, required onError}) {
            scene = frame;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    await tester.pump();
    final camera = tester
        .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
        .camera;
    Future<void> moveTo(final double x) async {
      camera.centerOn((x: x, y: 14.5, z: 5), animate: false);
      await tester.pump();
      await tester.pump();
    }

    final first = scene.systems.single;
    expect(first.first, -25);
    await moveTo(15);
    expect(scene.systems, hasLength(2));
    expect(scene.systems.first, same(first));
    final second = scene.systems.last;
    expect(second.first, 55);
    await moveTo(55);
    expect(scene.systems.single, same(second));
    await moveTo(-25);
    expect(scene.systems.single, same(first));
    expect(requests, [
      [left],
      [right],
    ]);
  });
}

void _hyperspace() {
  const origin = GalaxySystem(name: 'Sol', address: 1, x: 0, y: 0, z: 0);
  const destination = GalaxySystem(
    name: 'Target',
    address: 2,
    x: 8,
    y: 2,
    z: 4,
  );
  const route = NavRoute(
    stops: [
      RouteStop(system: 'Sol', address: 1, x: 0, y: 0, z: 0),
      RouteStop(system: 'Target', address: 2, x: 8, y: 2, z: 4),
      RouteStop(system: 'Next', address: 3, x: 12, y: 3, z: 7),
    ],
  );
  final start = DateTime.utc(2026, 12, 17, 12);

  Future<void> show(
    WidgetTester tester,
    GalaxyStars catalogue, {
    HyperspaceLeg? jump,
    GalaxySystem current = origin,
    DateTime Function()? now,
  }) => tester.pumpWidget(
    MaterialApp(
      home: GalaxyMapView(
        current: current,
        jump: jump,
        now: now ?? () => start,
        catalogue: catalogue,
        surface: ({required frame, required onError}) =>
            const SizedBox.expand(),
      ),
    ),
  );

  Finder line() => find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is GalaxyJumpLine,
  );
  OrbitCamera camera(WidgetTester tester) =>
      tester.widget<GalaxyNavigation>(find.byType(GalaxyNavigation)).camera;

  testWidgets('a hyperspace jump counts down, flies and awaits FSDJump', (
    tester,
  ) async {
    final catalogue = GalaxyStars(
      data: RemoteData(persist: false, direct: (_, _) async => {'rows': []}),
    );
    final tracker = HyperspaceTracker();
    void event(String name, int seconds) {
      tracker.apply(
        PlayerJournalEventRecord.fromJson({
          'event': name,
          'timestamp': start.add(Duration(seconds: seconds)).toIso8601String(),
          'StarSystem': 'Target',
          'SystemAddress': 2,
          'StarClass': 'K',
          if (name == 'StartJump') 'JumpType': 'Hyperspace',
          if (name == 'FSDJump') 'StarPos': [8, 2, 4],
        }),
        (jump) =>
            HyperspaceLeg.fromJournal(jump, current: origin, route: route),
      );
    }

    NavRouteService.instance.publish(route);
    await show(tester, catalogue);
    final pose = camera(tester).pose;
    final before = _annotations(tester).playerMarker;
    event('StartJump', 0);
    await show(tester, catalogue, jump: tracker.jump);
    await tester.pump();
    expect(line(), findsOneWidget);
    final flight = _annotations(tester).jump!;
    await tester.pump(const Duration(seconds: 5));
    expect(flight.position, origin.position);
    expect(_annotations(tester).playerMarker, before);
    // A client state refresh and a cleared route must not restart the jump.
    NavRouteService.instance.publish(const NavRoute());
    await show(
      tester,
      catalogue,
      jump: HyperspaceLeg.tryFromJson(tracker.jump!.toJson()),
    );
    await tester.pump(const Duration(milliseconds: 6750));
    expect(flight.position, (x: 4.0, y: 1.0, z: 2.0));
    final annotations = _annotations(tester);
    final marker = tester.widget<GalaxyPositionMarker>(
      find.byKey(const ValueKey('galaxy-player-marker')),
    );
    expect(marker.center, annotations.view.project(flight.position));
    expect(annotations.current, origin);
    expect(annotations.route, same(route));
    expect(camera(tester).pose, pose);
    expect(
      annotations
          .systemAt(annotations.view.project(destination.position)!)
          ?.address,
      2,
    );

    await tester.tap(find.byTooltip('Current system'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final orbit = camera(tester);
    expect(orbit.focus, systemFocus(flight.position));
    orbit.rotate(.2, .1);
    orbit.zoom(2, annotations.view.size, animate: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(orbit.focus, systemFocus(flight.position));
    expect(orbit.distance, pose.distance * 2);
    await tester.pump(const Duration(seconds: 5));
    expect(flight.progress, lessThan(1));
    await tester.pump(const Duration(milliseconds: 250));
    expect(flight.position, destination.position);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(flight.value, const Duration(seconds: 20));
    expect(flight.position, destination.position);
    expect(orbit.focus, systemFocus(destination.position));
    expect(line(), findsOneWidget);
    event('FSDJump', 20);
    await show(tester, catalogue, current: destination, jump: tracker.jump);
    expect(line(), findsNothing);
    expect(_annotations(tester).route.isEmpty, isTrue);
    expect(orbit.following, isTrue);
    expect(orbit.centering, isFalse);
    expect(_annotations(tester).current, destination);
  });

  testWidgets(
    'direct jump resolves once, joins mid-flight and respects manual pan',
    (tester) async {
      const address = '19919648686512641';
      final leg = HyperspaceLeg.tryFromJson({
        'startedAt': start.toIso8601String(),
        'destination': 'Target',
        'destinationAddress': address,
      })!;
      var reads = 0;
      final catalogue = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) async {
            if (!params.containsKey('addresses')) return {'rows': []};
            reads++;
            expect(params['addresses'], [address]);
            return [
              [address, 'Target', 8, 2, 4, 'K'],
            ];
          },
        ),
      );
      await show(
        tester,
        catalogue,
        jump: leg,
        now: () => start.add(const Duration(milliseconds: 11750)),
      );
      await tester.pump();
      expect(_annotations(tester).jump!.progress, .5);
      await tester.tap(find.byTooltip('Current system'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final orbit = camera(tester);
      expect(orbit.following, isTrue);
      orbit.move(1, 0, 0);
      final moved = orbit.pose;
      await show(tester, catalogue, jump: leg);
      await tester.pump(const Duration(seconds: 1));
      expect(orbit.pose, moved);
      expect(reads, 1);
      await show(tester, catalogue, current: destination);
      expect(line(), findsNothing);
      expect(orbit.pose, moved);
    },
  );

  testWidgets('cancelled jump ignores a late catalogue response', (
    tester,
  ) async {
    final result = Completer<List<Object?>>();
    final catalogue = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          if (params.containsKey('addresses')) return result.future;
          return {'rows': []};
        },
      ),
    );
    final leg = HyperspaceLeg(
      startedAt: start,
      destination: 'Target',
      destinationAddress: 2,
    );
    await show(tester, catalogue, jump: leg);
    await show(tester, catalogue);
    result.complete([
      [2, 'Target', 8, 2, 4, 'K'],
    ]);
    await tester.pump();
    expect(line(), findsNothing);
    expect(_annotations(tester).jump, isNull);
  });

  testWidgets('late route data joins the countdown and early arrival wins', (
    tester,
  ) async {
    final catalogue = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          if (params.containsKey('addresses')) return [];
          return {'rows': []};
        },
      ),
    );
    final leg = HyperspaceLeg(
      startedAt: start,
      destination: 'Target',
      destinationAddress: 2,
    );
    var now = start;
    await show(tester, catalogue, jump: leg, now: () => now);
    await tester.pump();
    expect(line(), findsNothing);
    await tester.tap(find.byTooltip('Current system'));
    await tester.pump();
    now = start.add(const Duration(seconds: 4));
    NavRouteService.instance.publish(route);
    await tester.pump();
    expect(line(), findsOneWidget);
    final orbit = camera(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(orbit.focus, systemFocus(_annotations(tester).jump!.position));
    expect(orbit.focus, isNot(systemFocus(origin.position)));
    await show(tester, catalogue, current: destination);
    expect(line(), findsNothing);
    expect(orbit.focus, systemFocus(destination.position));
    expect(orbit.centering, isFalse);
  });
}

void _appBarInfo() {
  test('the galaxy map is titled after the place it shows', () {
    addTearDown(() => galaxyMapCenter.value = null);
    galaxyMapCenter.value = null;
    expect(appBarText('galaxy_map'), 'Galaxy Map');
    expect(appBarSubtext('galaxy_map'), isEmpty);
    galaxyMapCenter.value = (
      boxel: (name: 'Shudun Sector', procedural: 'Wregoe'),
      x: 0,
      y: 0,
      z: 0,
    );
    expect(appBarText('galaxy_map'), 'Shudun Sector');
    expect(appBarAlias('galaxy_map'), 'Wregoe');
    expect(appBarSubtext('galaxy_map'), '0 / 0 / 0');
    galaxyMapCenter.value = (
      boxel: (name: 'Stuemeae', procedural: null),
      x: 25,
      y: -21,
      z: 25900,
    );
    expect(appBarSubtext('galaxy_map'), '25 / -21 / 25,900');
    galaxyMapCenter.value = (
      boxel: (name: '', procedural: null),
      x: 120000,
      y: 0,
      z: 0,
    );
    expect(appBarText('galaxy_map'), 'Galaxy Map');
  });
  test('the system map has a single-line title', () {
    expect(appBarText('system_map', selectedSystem: 'Sol'), 'Sol');
    expect(appBarSubtext('system_map'), isEmpty);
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
        {
          'name': 'AssetViewerSystem',
          'id64': '4099286239595',
          'distance': 2.0,
          'coords': {'x': 0, 'y': 2, 'z': 0},
        },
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
