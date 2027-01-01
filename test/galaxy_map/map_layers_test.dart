import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Paragraph;

import 'package:edna/widgets/session_builder.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/camera/gallery.dart' show GalleryEntry;
import 'package:edna/data/remote_data.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/galaxy_stars_io.dart';
import 'package:edna/galaxy_map/landmarks.dart';
import 'package:edna/galaxy_map/service_search.dart';
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/layer_panel.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/galaxy_map/view/map_pin.dart';
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:edna/navigation.dart' show galleryFocus, pageRequest;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/websocket_server.dart' show WebsocketServer;
import 'package:edna/status/galaxy_map_page.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3, OpenMode;
import '../mock_preferences.dart';
import 'package:edna/preferences.dart' show forgetPreferences;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Landmark> places;
  setUpAll(() async => places = await loadLandmarks());

  test('each destination has a complete, unambiguous system reference', () {
    final systems = <String, GalaxySystem>{};
    final categories = <MapLayer>{};
    for (final entry in places) {
      final layer = MapLayer.values.byName(entry.category);
      categories.add(layer);
      expect(entry.title, isNotEmpty);
      final star = entry.reference;
      expect(galaxyCell(star.x, star.y, star.z), isNotNull);
      expect(star.address.toString(), star.addressKey);
      final previous = systems.putIfAbsent(star.addressKey!, () => star);
      expect(previous.position, star.position);
      expect(previous.name, star.name);
    }
    expect(
      categories,
      MapLayer.values.where((layer) => layer.community).toSet(),
    );
  });

  test(
    'first request seeds only missing addresses and leaves visits alone',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_map_landmarks');
      final previous = visitedSystemsFile;
      final path = '${dir.path}/galaxy.db';
      visitedSystemsFile = () => File(path);
      final db = VisitedSystems.instance;
      addTearDown(() async {
        await db.close();
        visitedSystemsFile = previous;
        dir.deleteSync(recursive: true);
      });
      final first = places.first.reference;
      final replacement = GalaxySystem(
        name: 'Renamed',
        address: first.address,
        x: 1,
        y: 2,
        z: 3,
      );
      await db.upsertSystems([replacement]);
      final api = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) => readGalaxyStars(params),
        ),
      );
      final resolved = await api.landmarks();
      expect(
        resolved.length,
        places.map((e) => e.reference.address).toSet().length,
      );
      final item = resolved.singleWhere((s) => s.address == first.address);
      expect(item.position, replacement.position);
      expect(item.name, replacement.name);
      final handle = sqlite3.open(path, mode: OpenMode.readOnly);
      addTearDown(handle.close);
      expect(handle.select('SELECT * FROM visit'), isEmpty);
      expect(handle.select('SELECT * FROM journal_read'), isEmpty);
      await db.upsertSystems([first]);
      expect(
        (await api.landmarks())
            .singleWhere((s) => s.address == first.address)
            .position,
        first.position,
      );
    },
  );

  test(
    'one pick target per address, live position corrections and no ambiguous fleet markers',
    () async {
      const id = '19919648686512641';
      var x = 70;
      var requests = 0;
      final db = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) async {
            expect(params['addresses'], [id]);
            requests++;
            return [
              [id, 'Current name', x, 0, 0, null],
            ];
          },
        ),
      );
      const fleet = [
        FleetLocation(label: 'Ship', address: id, system: 'Old name'),
        FleetLocation(
          label: 'Carrier',
          address: id,
          system: 'Old name',
          carrier: true,
        ),
        FleetLocation(label: 'Unresolved', system: 'Ambiguous'),
      ];
      final layers = MapLayers()
        ..enabled = {MapLayer.carrier, MapLayer.ships}
        ..rebuild(fleet, refreshFleet: true);
      await layers.load(db);
      layers.rebuild(fleet);
      final marker = layers.markers.values.single;
      expect(marker.star.addressKey, id);
      expect(marker.star.name, 'Current name');
      expect(marker.layer, MapLayer.carrier);
      expect(marker.places.length, 2);
      expect(marker.caption(selected: false), 'Carrier  +1');
      expect(marker.caption(selected: true), 'Carrier\nShip');
      expect(layers.listings[MapLayer.ships]!.last.star, isNull);
      layers.invalidate({galaxyCell(-800, 0, 0)!});
      expect(layers.needsLoad, isFalse);
      x = 123;
      layers.invalidate({galaxyCell(70, 0, 0)!});
      expect(layers.needsLoad, isTrue);
      await layers.load(db);
      layers.rebuild(fleet);
      expect(layers.markers.values.single.star.x, 123);
      expect(requests, 2);
      layers.rebuild(const []);
      expect(layers.markers, isEmpty);
    },
  );

  test('screenshots are one marker per system, with the latest time', () async {
    final asked = <Object?>[];
    final db = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          asked.add(params['addresses']);
          return [
            ['2', 'Next', 4, 0, 0, null],
            ['1', 'Sol', 0, 0, 0, null],
          ];
        },
      ),
    );
    GalleryEntry shot(int day, String? system, [String? address]) =>
        GalleryEntry(
          file: '$day.png',
          at: DateTime.utc(2026, 1, day),
          system: system,
          systemAddress: address,
        );
    final shots = [
      shot(5, 'Next', '2'),
      shot(4, null),
      shot(3, 'Sol', '1'),
      shot(2, 'Next', '2'),
    ];
    final layers = MapLayers()..enabled = {MapLayer.route};
    layers.rebuild(const [], refreshFleet: true, screenshots: shots);
    expect(layers.needsLoad, isFalse);
    layers.enabled = {MapLayer.screenshots};
    layers.rebuild(const [], refreshFleet: true, screenshots: shots);
    expect(layers.needsLoad, isTrue);
    await layers.load(db);
    layers.rebuild(const [], screenshots: shots);
    expect(asked, hasLength(1));
    expect(layers.needsLoad, isFalse);
    final next = layers.markers['2']!.screenshots!;
    expect(next.screenshots, hasLength(2));
    expect(next.title, '2, latest ${formatDateTime(DateTime.utc(2026, 1, 5))}');
    final sol = layers.markers['1']!.screenshots!;
    expect(sol.screenshots, hasLength(1));
    expect(sol.title, formatDateTime(DateTime.utc(2026, 1, 3)));

    // Only the most recent count, those without a place not among them.
    layers.rebuild(
      const [],
      screenshots: [
        shot(6, null),
        for (var i = 1; i < MapLayers.maxScreenshots; i++) shot(5, 'Next', '2'),
        shot(3, 'Sol', '1'),
        shot(2, 'Sol', '1'),
      ],
    );
    expect(layers.markers['2']!.screenshots!.screenshots, hasLength(99));
    expect(layers.markers['1']!.screenshots!.screenshots, hasLength(1));
  });

  testWidgets('a row of screenshots selects its system, its icon opens the '
      'gallery', (tester) async {
    const sol = GalaxySystem(name: 'Sol', address: 1, x: 0, y: 0, z: 0);
    final marker = MapMarker(sol)
      ..places.add((
        layer: MapLayer.screenshots,
        title: 'today',
        system: 'Sol',
        star: sol,
        gecId: null,
        departure: null,
        screenshots: [
          GalleryEntry(
            file: 'a.png',
            at: DateTime.utc(2026),
            systemAddress: '1',
          ),
        ],
      ));
    final chosen = <String>[];
    addTearDown(() => galleryFocus.value = pageRequest.value = null);
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyLayerPanel(
          anchor: Alignment.topRight,
          layers: MapLayers(),
          current: null,
          selection: marker,
          showSelection: true,
          historyOptions: const SizedBox(),
          onToggle: (_) {},
          onSelect: (star, _) => chosen.add(star.name),
          onFit: (_) {},
          onClose: () {},
          onRetry: () {},
        ),
      ),
    );
    await tester.tap(find.textContaining('today'));
    expect(chosen, ['Sol']);
    expect(pageRequest.value, isNull);
    await tester.tap(find.byTooltip('Show in the gallery'));
    expect(chosen, ['Sol']);
    expect(galleryFocus.value, '1');
    expect(pageRequest.value, 'gallery');
  });

  test('a selected system lists the stored ships also while their layer '
      'is hidden', () async {
    const id = '7';
    final db = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, params) async => [
          [7, 'Shinrarta Dezhra', 55, -16, 7, null],
        ],
      ),
    );
    const fleet = [FleetLocation(label: 'Ship', address: id, system: 'S')];
    final layers = MapLayers()
      ..enabled = {MapLayer.route}
      ..rebuild(fleet, refreshFleet: true);
    expect(layers.needsLoad, isTrue);
    await layers.load(db);
    layers.rebuild(fleet);
    expect(layers.markers, isEmpty);
    expect(layers.listings[MapLayer.ships], isNull);
    final selected = layers.selectable[id]!;
    expect(selected.star.name, 'Shinrarta Dezhra');
    expect(selected.places.single.title, 'Ship');
    layers
      ..enabled = {MapLayer.ships}
      ..rebuild(fleet);
    expect(layers.selectable[id]!.places, hasLength(1));
    expect(layers.markers[id]!.places, hasLength(1));
  });

  testWidgets(
    'a live carrier jump absent from the fleet snapshot appears on the map',
    (tester) async {
      mockPreferences({
        'galaxy.layers': ['carrier'],
      });
      await tester.runAsync(() => EdnaAppSettings().initialize());
      var reads = 0;
      final db = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) async {
            if (params.containsKey('cells')) return {'rows': []};
            expect(params['addresses'], unorderedEquals(['41', '42']));
            reads++;
            return [
              [41, 'Origin', -4, 0, 0, 'K'],
              [42, 'Destination', 4, 0, 0, 'G'],
            ];
          },
        ),
      );
      final clock = tester.binding.clock;
      final departure = clock.now().add(const Duration(seconds: 4));
      const fleet = [
        FleetLocation(
          system: 'Origin',
          label: 'Carrier',
          address: '41',
          carrier: true,
        ),
      ];
      final session = (await tester.runAsync(
        () async => SessionStorage()..clear(),
      ))!;
      addTearDown(session.clear);
      Future<void> show({bool cancelled = false}) {
        final tracker = session.carrierPart.tracker;
        tracker.apply({
          'event': cancelled ? 'CarrierJumpCancelled' : 'CarrierJumpRequest',
          'CarrierID': 34,
          if (!cancelled) ...{
            'SystemName': 'Destination',
            'SystemAddress': 42,
            'DepartureTime': departure.toIso8601String(),
          },
        });
        session.carrierPart.carrier = tracker.state;
        session.setFleetLocations(fleet);
        session.applyServerState(
          GameStateMessage.tryDecode(
            WebsocketServer().currentGameState().encode(),
          )!,
        );
        return tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                // Use the real page's session binding with a test map surface.
                final page =
                    const GalaxyMapPage().build(context) as SessionBuilder;
                final view = page.builder(context, session) as GalaxyMapView;
                return GalaxyMapView(
                  catalogue: db,
                  now: clock.now,
                  surface: ({required frame, required onError}) =>
                      const SizedBox.expand(),
                  fleet: view.fleet,
                  carrierJump: view.carrierJump,
                );
              },
            ),
          ),
        );
      }

      GalaxyAnnotations map() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<GalaxyAnnotations>()
          .single;
      List<Invocation> lines() {
        final canvas = TestRecordingCanvas();
        map().paint(canvas, map().view.size);
        return canvas.invocations
            .map((call) => call.invocation)
            .where(
              (call) =>
                  call.memberName == #drawLine &&
                  (call.positionalArguments.last as Paint).color.toARGB32() ==
                      mapPinOrange,
            )
            .toList();
      }

      await show();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      final origin = map().markers['41']!;
      final target = map().markers['42']!;
      final from = map().view.project(origin.star.position)!;
      final to = map().view.project(target.star.position)!;
      expect(lines().single.positionalArguments.take(2), [from, to]);
      expect(map().systemAt(to), target.star);
      expect(map().systemAt(to.translate(0, -10)), isNull);
      expect(target.caption(selected: false), 'Fleet Carrier Destination');
      await tester.tapAt(to);
      await tester.pump();
      final selected = map();
      expect(selected.selected?.addressKey, '42');
      expect(selected.carrierCountdown, 'departs in 00:04');
      await tester.pump(const Duration(seconds: 1));
      expect(map().shouldRepaint(selected), isTrue);
      expect(map().markers, same(selected.markers));
      expect(
        target.caption(selected: true, countdown: map().carrierCountdown),
        'Fleet Carrier Destination\ndeparts in 00:03',
      );
      await tester.tap(find.byTooltip('Map layers'));
      await tester.pump();
      await tester.tap(find.text('Fleet Carrier'));
      await tester.pump();
      expect(map().markers, isEmpty);
      expect(lines(), isEmpty);
      expect(map().carrierCountdown, isNull);
      await tester.tap(find.text('Fleet Carrier'));
      await tester.pump();
      expect(lines(), hasLength(1));
      await tester.tap(find.byTooltip('Browse Fleet Carrier'));
      await tester.pump();
      expect(find.text('Fleet Carrier Destination'), findsOneWidget);
      expect(find.text('departs in 00:03'), findsOneWidget);
      await show(cancelled: true);
      expect(map().markers.keys, ['41']);
      expect(lines(), isEmpty);
      await show();
      expect(lines(), hasLength(1));
      await tester.pump(const Duration(seconds: 3));
      expect(map().markers.keys, ['41']);
      expect(map().carrierCountdown, isNull);
      expect(find.text('Fleet Carrier Destination'), findsNothing);
      expect(lines(), isEmpty);
      expect(reads, 1);
    },
  );

  test('colonies come from Spansh around the commander', () async {
    final asked = <Object?>[];
    final layers = MapLayers(
      ServiceSearch(
        data: RemoteData(
          persist: false,
          direct: (kind, params) async {
            asked.add(params['reference_coords']);
            return jsonDecode(
              File(
                'test/spansh/testdata/systems_colonised.json',
              ).readAsStringSync(),
            );
          },
        ),
      ),
    )..enabled = {MapLayer.colonies};
    layers.commander = (x: 0.04, y: -1.2, z: 3);
    expect(layers.needsLoad, isFalse, reason: 'not allowed by the player');
    layers
      ..coloniesAllowed = true
      ..commander = null;
    expect(layers.needsLoad, isFalse, reason: 'position not known yet');
    layers.commander = (x: 0.04, y: -1.2, z: 3);
    expect(layers.needsLoad, isTrue);
    final db = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, _) async => fail('colonies need no catalogue'),
      ),
    );
    await layers.load(db);
    layers.rebuild(const []);
    final places = layers.listings[MapLayer.colonies]!;
    expect(places.map((p) => p.system), contains('UV Ceti'));
    final marker = layers.markers['9467047519657']!;
    expect(marker.star.name, 'Lalande 21185');
    expect(marker.places.single.title, contains('Earth Defense Fleet'));
    // Fewer than asked for: Spansh knows no other colony anywhere.
    layers.lookForColonies((x: 20000, y: 0, z: 20000));
    expect(layers.needsLoad, isFalse);
    expect(asked, [
      {'x': 0, 'y': 0, 'z': 0},
    ]);
  });

  test(
    'colonies Spansh cannot give fail alone, and only once a minute',
    () async {
      var asked = 0;
      final layers =
          MapLayers(
              ServiceSearch(
                data: RemoteData(
                  persist: false,
                  direct: (kind, params) async {
                    asked++;
                    throw Exception('spansh.co.uk answered 503');
                  },
                ),
              ),
            )
            ..enabled = {MapLayer.colonies}
            ..coloniesAllowed = true
            ..commander = (x: 0, y: 0, z: 0);
      final db = GalaxyStars(
        data: RemoteData(persist: false, direct: (_, _) async => fail('none')),
      );
      await layers.load(db);
      expect(layers.failed, isFalse);
      expect('${layers.coloniesError}', contains('503'));
      expect(layers.needsLoad, isFalse, reason: 'not asked again at once');
      // Elsewhere is another question.
      layers.lookForColonies((x: 500, y: 0, z: 0));
      expect(layers.needsLoad, isTrue);
      await layers.load(db);
      expect(asked, 2);
    },
  );

  test('colonies are asked again where the map rests out of reach', () async {
    final asked = <Map<String, Object?>>[];
    final layers =
        MapLayers(
            ServiceSearch(
              data: RemoteData(
                persist: false,
                direct: (kind, params) async {
                  final at =
                      params['reference_coords']! as Map<String, Object?>;
                  asked.add(at);
                  final x = (at['x']! as num).toDouble();
                  return {
                    'results': [
                      for (var i = 0; i < MapLayers.colonyCount; i++)
                        {
                          'name': 'Colony ${x.round()}-$i',
                          'id64': x.round() * 1000 + i,
                          'x': x + i,
                          'y': 0,
                          'z': 0,
                          'distance': i,
                        },
                    ],
                  };
                },
              ),
            ),
          )
          ..enabled = {MapLayer.colonies}
          ..coloniesAllowed = true;
    final db = GalaxyStars(
      data: RemoteData(persist: false, direct: (_, _) async => fail('none')),
    );
    // The commander and the camera in one place: one question.
    layers
      ..commander = (x: 0, y: 0, z: 0)
      ..lookForColonies((x: 3, y: 0, z: 0));
    await layers.load(db);
    expect(layers.coloniesAskedAt, isNotNull);
    // The nearest 100 reach 99 ly: half of that is still known.
    layers.lookForColonies((x: 40, y: 0, z: 0));
    expect(layers.needsLoad, isFalse);
    layers.lookForColonies((x: 500, y: 0, z: 0));
    expect(layers.needsLoad, isTrue);
    await layers.load(db);
    layers.rebuild(const []);
    expect(asked.map((a) => a['x']), [0, 500]);
    expect(
      layers.listings[MapLayer.colonies]!.map((p) => p.system),
      containsAll(['Colony 0-0', 'Colony 500-0']),
    );
  });

  testWidgets('a small viewport can inspect all ships sharing one carrier', (
    tester,
  ) async {
    mockPreferences({});
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.runAsync(NebulaAtlas.load);
    await tester.binding.setSurfaceSize(const Size(360, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          if (params.containsKey('cells')) return {'rows': []};
          if (params.containsKey('landmarks')) return [];
          expect(params['addresses'], ['42']);
          return [
            [42, 'Sol', 0, 0, 0, 'G'],
          ];
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyMapView(
          catalogue: db,
          surface: ({required frame, required onError}) =>
              const SizedBox.expand(),
          fleet: [
            const FleetLocation(
              label: 'My Carrier',
              address: '42',
              system: 'Sol',
              carrier: true,
            ),
            for (var i = 1; i < 12; i++)
              FleetLocation(label: 'Ship $i', address: '42', system: 'Sol'),
          ],
        ),
      ),
    );
    final button = find.byTooltip('Map layers');
    final toolbar = tester.getCenter(button);
    expect(toolbar.dy, tester.getCenter(find.byTooltip('Zoom In')).dy);
    await tester.tap(button);
    await tester.pump();
    final carrierIcon = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is FleetCarrierGlyph,
    );
    expect(tester.getSize(carrierIcon), const Size.square(19));
    final panel = tester.getRect(find.byType(GalaxyLayerPanel));
    expect(panel.bottom, lessThan(toolbar.dy));
    expect(panel.top, lessThan(24));
    expect(panel.bottom, greaterThan(460));
    expect(find.byType(TextField), findsNothing);
    final checkboxes = find.byType(HudToggle);
    final column = tester.getCenter(checkboxes.first).dx;
    for (var i = 1; i < checkboxes.evaluate().length; i++) {
      expect(tester.getCenter(checkboxes.at(i)).dx, column);
    }
    final layers = tester
        .widget<GalaxyLayerPanel>(find.byType(GalaxyLayerPanel))
        .layers;
    expect(layers.enabled, {
      MapLayer.route,
      MapLayer.volumes,
      MapLayer.ships,
      MapLayer.carrier,
    });
    await tester.pump(const Duration(milliseconds: 150));
    // Both the catalogue and the atlas were loaded outside the fake clock.
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    expect(layers.atlas, isNotNull);
    expect(layers.markers['42']?.places, hasLength(12));
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.tapAt(const Offset(180, 270));
    await tester.pump();
    await tester.binding.setSurfaceSize(const Size(540, 390));
    await tester.pump();
    final map = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<GalaxyAnnotations>()
        .single;
    final canvas = TestRecordingCanvas();
    map.paint(canvas, map.view.size);
    final details = canvas.invocations
        .map((call) => call.invocation)
        .lastWhere((call) => call.memberName == #drawParagraph);
    final paragraph = details.positionalArguments.first as Paragraph;
    final origin = details.positionalArguments.last as Offset;
    expect(paragraph.computeLineMetrics(), hasLength(12));
    expect(
      origin.dy + paragraph.height,
      lessThanOrEqualTo(map.view.size.height - 64),
    );
    await tester.binding.setSurfaceSize(const Size(360, 540));
    await tester.pump();
    await tester.tap(find.text('12'));
    await tester.pump();
    expect(find.text('My Carrier'), findsOneWidget);
    expect(tester.getSize(carrierIcon), const Size.square(18));
    await tester.scrollUntilVisible(
      find.text('Ship 11'),
      160,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Ship 11'), findsOneWidget);
  });

  testWidgets('browse, search, focus and toggle a destination layer', (
    tester,
  ) async {
    mockPreferences({
      'galaxy.layers': ['route', 'obsolete'],
    });
    await tester.runAsync(() => EdnaAppSettings().initialize());
    await tester.binding.setSurfaceSize(const Size(1240, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var loads = 0;
    final db = GalaxyStars(
      data: RemoteData(
        persist: false,
        direct: (_, params) async {
          if (params.containsKey('cells')) return {'rows': []};
          expect(params, {'landmarks': true});
          loads++;
          return [
            for (final p in places.where((e) => e.category == 'nebulae'))
              [
                p.reference.addressKey,
                p.reference.name,
                p.reference.x,
                p.reference.y,
                p.reference.z,
                null,
              ],
          ];
        },
      ),
    );
    final bucket = PageStorageBucket();
    Future<void> show(bool visible) => tester.pumpWidget(
      MaterialApp(
        home: PageStorage(
          bucket: bucket,
          child: visible
              ? GalaxyMapView(
                  key: const PageStorageKey('map'),
                  catalogue: db,
                  surface: ({required frame, required onError}) =>
                      const SizedBox.expand(),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
    GalaxyAnnotations map() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<GalaxyAnnotations>()
        .single;
    await show(true);
    await tester.pump(const Duration(milliseconds: 150));
    expect(loads, 0);
    await tester.tap(find.byTooltip('Map layers'));
    await tester.pump();
    final route = find.text('Nav Route');
    final routePosition = tester.getTopLeft(route);
    final progress = find.byType(LinearProgressIndicator);
    expect(progress, findsNothing);
    await tester.tap(find.text('Nebula markers'));
    await tester.pump();
    expect(tester.getTopLeft(route), routePosition);
    expect(tester.getSize(progress).height, 1);
    await tester.pump(const Duration(milliseconds: 150));
    // The asset bundle was loaded in setUpAll, outside the test's fake clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(loads, 1);
    expect(map().markers, isNotEmpty);
    expect(progress, findsNothing);
    expect(tester.getTopLeft(route), routePosition);
    await tester.tap(find.byTooltip('Browse Nebula markers'));
    await tester.pump();
    final search = find.byType(TextField).last;
    final beforeFilter = tester.getCenter(search);
    await tester.enterText(search, 'G2 Dust');
    await tester.pump();
    expect(tester.getCenter(search), beforeFilter);
    await tester.tap(find.text('G2 Dust Cloud'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(map().selected?.name, 'G2 Dust Cloud Sector JH-V c2-2851');
    expect(map().view.focus, systemFocus(map().selected!.position));
    await tester.tap(find.byTooltip('Fit layer to view'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(map().view.distance, greaterThan(10000));
    final point = map().view.project(
      map().selected!.position,
      clipDepth: false,
    )!;
    expect(map().systemAt(point)?.addressKey, map().selected!.addressKey);
    await show(false);
    forgetPreferences();
    await tester.runAsync(() => EdnaAppSettings().initialize());
    expect(EdnaAppSettings().galaxyLayers, {'route', 'nebulae'});
    await show(true);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(map().markers, isNotEmpty);
    await tester.tap(find.byTooltip('Map layers'));
    await tester.pump();
    await tester.tap(find.text('Nebula markers'));
    await tester.pump();
    expect(map().markers, isEmpty);
    await tester.tap(find.text('Nebula markers'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(loads, 2);

    await tester.tap(find.text('Nebula markers'));
    await tester.runAsync(NebulaAtlas.load);
    await tester.tap(find.byTooltip('Browse 3D nebulae'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(map().markers, isEmpty);
    expect(map().nebulae, isNotEmpty);
    final note = find.textContaining('Illustrations at GEC');
    expect(note, findsOneWidget);
    await tester.tap(find.byTooltip('Back to map layers'));
    await tester.pump();
    expect(note, findsNothing);
    await tester.tap(find.byTooltip('Browse 3D nebulae'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Barnard');
    await tester.pump();
    await tester.tap(find.text("Barnard's Loop"));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(map().selected?.name, 'Trapezium Sector AF-Z c0');
    expect(map().view.focus, map().selected!.position);
    expect(map().view.distance, inInclusiveRange(450, 550));
    expect(loads, 2);
    await show(false);
  });
}
