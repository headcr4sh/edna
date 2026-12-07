import 'dart:convert';
import 'dart:io';

import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/response_cache.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_map_service.dart';
import 'package:edna/system_map/system_tracker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

PlayerJournalEventRecord ev(final Map<String, dynamic> json) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-07T10:00:00Z',
      ...json,
    });

final jump = {
  'event': 'FSDJump',
  'StarSystem': 'Colonia',
  'SystemAddress': 3238296097059,
  'StarPos': [-9530.5, -910.28, 19808.125],
};

final starScan = {
  'event': 'Scan',
  'BodyName': 'Colonia',
  'BodyID': 0,
  'StarSystem': 'Colonia',
  'StarType': 'F',
  'Subclass': 4,
  'StellarMass': 1.453125,
  'Radius': 959_700_000.0,
  'Age_MY': 3414,
  'SurfaceTemperature': 6844.0,
  'Luminosity': 'Vab',
  'DistanceFromArrivalLS': 0.0,
};

final planetScan = {
  'event': 'Scan',
  'BodyName': 'Colonia 1',
  'BodyID': 1,
  'StarSystem': 'Colonia',
  'Parents': [
    {'Star': 0},
  ],
  'DistanceFromArrivalLS': 13.0,
  'PlanetClass': 'Metal rich body',
  'Landable': false,
  'MassEM': 1.8,
  'Radius': 5740873.5,
  'SurfaceGravity': 21.81,
  'SurfacePressure': 16875000.0,
  'SurfaceTemperature': 2618.0,
  'Volcanism': 'major silicate vapour geysers volcanism',
  'TerraformState': '',
  'OrbitalPeriod': 86400.0 * 2,
  'SemiMajorAxis': 149597870700.0,
  'Materials': [
    {'Name': 'iron', 'Percent': 20.5},
  ],
  'Rings': [
    {'Name': 'Colonia 1 A Ring', 'RingClass': 'eRingClass_Icy'},
  ],
  'WasDiscovered': false,
};

void main() {
  test('journal scans become bodies in the units of the game', () {
    final star = SystemBody.fromScan(starScan)!;
    expect(star.kind, BodyKind.star);
    expect(star.subType, 'F (White) Star');
    expect(star.spectralClass, 'F4');
    expect(star.isMainStar, isTrue);
    expect(star.solarRadii, closeTo(1.379, 0.001));

    final planet = SystemBody.fromScan(planetScan)!;
    expect(planet.kind, BodyKind.planet);
    expect(planet.radiusKm, closeTo(5740.87, 0.01));
    expect(planet.gravityG, closeTo(2.224, 0.001));
    expect(planet.pressureAtm, closeTo(166.5, 0.1));
    expect(planet.orbitalPeriodDays, 2);
    expect(planet.semiMajorAxisAu, closeTo(1, 1e-9));
    expect(planet.materials, {'iron': 20.5});
    expect(planet.rings.single.type, 'Icy');
    expect(planet.terraformState, isNull, reason: 'empty means none');
    expect(planet.orbitedBody!.id, 0);
    expect(planet.scannedByPlayer, isTrue);
    expect(planet.wasDiscovered, isFalse);
  });

  test('EDSM bodies are read and the journal overrules them when merged', () {
    final edsm = SystemBody.fromEdsm({
      'bodyId': 1,
      'name': 'Colonia 1',
      'type': 'Planet',
      'subType': 'Metal-rich body',
      'parents': [
        {'Star': 0},
      ],
      'distanceToArrival': 13,
      'isLandable': false,
      'gravity': 2.2,
      'radius': 5740.87,
      'volcanismType': 'Major Silicate Vapour Geysers',
      'atmosphereType': 'No atmosphere',
      'solidComposition': {'Metal': 100},
    })!;
    expect(edsm.knownToEdsm, isTrue);
    expect(edsm.scannedByPlayer, isFalse);
    final merged = SystemMap.mergeBodies(
      [edsm],
      [SystemBody.fromScan(planetScan)!],
    );
    expect(merged, hasLength(1));
    expect(merged.single.knownToEdsm, isTrue);
    expect(merged.single.scannedByPlayer, isTrue);
    expect(merged.single.gravityG, closeTo(2.224, 0.001));
    expect(merged.single.subType, 'Metal rich body');
  });

  test('the tracker forgets a system when the player leaves it', () {
    final tracker = SystemTracker();
    expect(tracker.apply(ev(jump)), isTrue);
    expect(
      tracker.apply(ev({'event': 'FSSDiscoveryScan', 'BodyCount': 32})),
      isTrue,
    );
    expect(tracker.apply(ev(starScan)), isTrue);
    expect(tracker.apply(ev(planetScan)), isTrue);
    // The detailed scan of a body adds to the body, no second entry.
    expect(tracker.apply(ev({...planetScan, 'Landable': true})), isTrue);
    final map = tracker.toMap()!;
    expect(map.bodyCount, 32);
    expect(map.bodies, hasLength(2));
    expect(map.bodies.last.landable, isTrue);

    // Same system again (e.g. Location after a relog) keeps what is known.
    expect(tracker.apply(ev({...jump, 'event': 'Location'})), isFalse);
    expect(tracker.bodies, hasLength(2));

    expect(
      tracker.apply(ev({...jump, 'StarSystem': 'Sol', 'SystemAddress': 1})),
      isTrue,
    );
    expect(tracker.bodies, isEmpty);
    expect(tracker.bodyCount, isNull);
  });

  test(
    'EDSM answers are cached, and an old answer serves while offline',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_edsm');
      final previous = edsmCacheFile;
      edsmCacheFile = () => File('${dir.path}/edsm.db');
      var requests = 0;
      var offline = false;
      final client = MockClient((final request) async {
        requests++;
        if (offline) throw const SocketException('offline');
        expect(request.url.host, 'www.edsm.net');
        expect(request.url.queryParameters['systemName'], 'Colonia');
        return http.Response(
          jsonEncode({
            'id': 1,
            'name': 'Colonia',
            'bodyCount': 32,
            'bodies': [
              {
                'bodyId': 0,
                'name': 'Colonia',
                'type': 'Star',
                'subType': 'F (White) Star',
                'distanceToArrival': 0,
                'isMainStar': true,
              },
            ],
          }),
          200,
        );
      });
      final cache = EdsmCache();
      try {
        final api = EdsmApi(client: client, cache: cache);
        final first = await api.bodies('Colonia');
        expect(first.status, EdsmStatus.ok);
        expect(first.bodies.single.isMainStar, isTrue);
        expect(first.bodyCount, 32);

        await api.bodies('colonia');
        expect(requests, 1, reason: 'the second answer comes from SQLite');

        // The cache is a file: it survives a new cache object.
        await cache.close();
        offline = true;
        final aged = EdsmApi(
          client: client,
          cache: ResponseCache(
            file: () => File('${dir.path}/edsm.db'),
            maxAge: Duration.zero,
            table: 'edsm_response',
          ),
        );
        final stale = await aged.bodies('Colonia');
        expect(stale.status, EdsmStatus.stale);
        expect(stale.bodies, hasLength(1));

        final none = await EdsmApi(
          client: client,
          cache: ResponseCache(
            file: () => File('${dir.path}/other.db'),
            maxAge: Duration.zero,
            table: 'edsm_response',
          ),
        ).bodies('Nowhere');
        expect(none.status, EdsmStatus.unavailable);
      } finally {
        await cache.close();
        edsmCacheFile = previous;
        dir.deleteSync(recursive: true);
      }
    },
  );

  test('the system map reaches clients inside the game state', () {
    final map = SystemMap(
      name: 'Colonia',
      address: 3238296097059,
      bodyCount: 32,
      edsm: EdsmStatus.ok,
      bodies: [
        SystemBody.fromScan(starScan)!,
        SystemBody.fromScan(planetScan)!,
      ],
    );
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      system: map.toJson(),
    );
    final decoded = GameStateMessage.tryDecode(message.encode())!;
    final received = SystemMap.tryFromJson(decoded.system)!;
    expect(received.name, 'Colonia');
    expect(received.bodies, hasLength(2));
    expect(received.bodies.last.materials, {'iron': 20.5});

    final storage = SessionStorage();
    storage.applyServerState(decoded);
    expect(storage.systemMap!.knownBodies, 2);
    storage.applyServerState(null);
    expect(storage.systemMap, isNull);
  });

  test(
    'the service builds the map from the journal while EDSM is asked',
    () async {
      final session = SessionStorage();
      final service = SystemMapService(
        api: EdsmApi(
          client: MockClient((_) async => http.Response('[]', 200)),
          cache: ResponseCache(
            file: () => File(
              '${Directory.systemTemp.path}/edna_svc_${DateTime.now().microsecondsSinceEpoch}.db',
            ),
            maxAge: const Duration(days: 1),
            table: 'edsm_response',
          ),
        ),
      );
      service.start(session);
      session.tracker.apply(ev(jump));
      session.tracker.apply(ev(starScan));
      session.trackerChanges.value++;
      expect(session.systemMap!.name, 'Colonia');
      expect(session.systemMap!.bodies, hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(session.systemMap!.edsm, EdsmStatus.notKnown);
      service.stop();
      session.clear();
    },
  );

  test('moons hang below their planet, barycentres are skipped', () {
    SystemBody b(
      final int id,
      final List<BodyParent> parents, {
      final BodyKind kind = BodyKind.planet,
    }) => SystemBody(
      id: id,
      name: 'B$id',
      kind: kind,
      parents: parents,
      distanceLs: id.toDouble(),
    );
    final tree = BodyTree.of([
      b(0, const [], kind: BodyKind.star),
      b(1, const [BodyParent('Star', 0)]),
      b(2, const [BodyParent('Planet', 1), BodyParent('Star', 0)]),
      b(3, const [BodyParent('Null', 9), BodyParent('Star', 0)]),
      b(9, const [BodyParent('Star', 0)], kind: BodyKind.barycentre),
    ]);
    expect(tree.roots, hasLength(1));
    final star = tree.roots.single;
    expect(star.children.map((c) => c.body.id), [1, 3]);
    expect(star.children.first.children.single.body.id, 2);
  });

  testWidgets('the page shows the bodies and their details', (tester) async {
    final map = SystemMap(
      name: 'Colonia',
      bodyCount: 32,
      edsm: EdsmStatus.ok,
      bodies: [
        SystemBody.fromScan(starScan)!,
        SystemBody.fromScan(planetScan)!,
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SystemMapView(map: map)),
      ),
    );
    expect(
      find.text('2 of 32 bodies known · 2 scanned by you'),
      findsOneWidget,
    );
    expect(find.text('Colonia 1'), findsOneWidget);
    await tester.tap(find.text('Colonia 1'));
    await tester.pumpAndSettle();
    expect(find.text('Gravity'), findsOneWidget);
    expect(find.textContaining('Iron'), findsOneWidget);
  });
}
