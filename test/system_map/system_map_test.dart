import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:edna/app_settings.dart';
import 'package:edna/colonisation/facility_editor.dart' show canParentFacility;
import 'package:edna/data/remote_data.dart';
import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/response_cache.dart';
import 'package:edna/pilot_activity.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/system_map/belt_glyph.dart';
import 'package:edna/system_map/body_details.dart' show bodyTypeLabel;
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/orrery_scene.dart' show bodyColorFilter;
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_map_service.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_tracker.dart';
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        PointerScrollEvent,
        kMiddleMouseButton,
        kPrimaryMouseButton,
        kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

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
  'AbsoluteMagnitude': 2.45,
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
  'OrbitalInclination': 1.1,
  'Periapsis': 74.4,
  'AscendingNode': 15.0,
  'MeanAnomaly': 211.0,
  'AxialTilt': 0.4,
  'ReserveLevel': 'PristineResources',
  'AtmosphereComposition': [
    {'Name': 'Carbon dioxide', 'Percent': 99.3},
  ],
  'Composition': {'Rock': 0.3, 'Metal': 0.7},
  'Materials': [
    {'Name': 'iron', 'Percent': 20.5},
  ],
  'Rings': [
    {
      'Name': 'Colonia 1 A Ring',
      'RingClass': 'eRingClass_Icy',
      'MassMT': 2000000,
      'InnerRad': 10000000,
      'OuterRad': 20000000,
    },
  ],
  'WasDiscovered': false,
};

Future<void> _tapBody(final WidgetTester tester, final Finder target) async {
  await tester.tap(target);
  // Give the double-tap recognizer time to release the single tap.
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

Offset _labelInkTop(WidgetTester tester, Finder label) {
  final box = tester.renderObject<RenderBox>(label);
  final baseline = box.getDryBaseline(
    box.constraints,
    TextBaseline.alphabetic,
  )!;
  final capHeight = tester.widget<Text>(label).style!.fontSize! * .73;
  return box.localToGlobal(Offset(0, baseline - capHeight));
}

double _bracketStroke(WidgetTester tester, Finder brackets) {
  final canvas = TestRecordingCanvas();
  final size = tester.getSize(brackets);
  tester.widget<CustomPaint>(brackets).painter!.paint(canvas, size);
  final draw = canvas.invocations.singleWhere(
    (record) => record.invocation.memberName == #drawPath,
  );
  final pen = draw.invocation.positionalArguments.last as Paint;
  return pen.strokeWidth * tester.getRect(brackets).width / size.width;
}

List<Rect> _orbitSegments(final WidgetTester tester, final Finder diagram) {
  final canvas = TestRecordingCanvas();
  // With the GPU ready, the orbit path is painted in the same layer as
  // the globes, leaving just the interactive children in the diagram.
  final layer = tester.widget<CustomPaint>(diagram).painter != null
      ? diagram
      : find.byKey(const ValueKey('orbit-meshes'));
  tester
      .widget<CustomPaint>(layer)
      .painter!
      .paint(canvas, tester.getSize(layer));
  final draw = canvas.invocations.singleWhere(
    (final record) => record.invocation.memberName == #drawPath,
  );
  final path = draw.invocation.positionalArguments.first as Path;
  return [
    for (final segment in path.computeMetrics())
      segment.extractPath(0, segment.length).getBounds(),
  ];
}

void main() {
  test('journal and EDSM planet classes share display names', () {
    for (final (journal, label) in [
      ('Earthlike body', 'Earth-like world'),
      ('Metal rich body', 'Metal-rich body'),
      ('Rocky ice body', 'Rocky ice world'),
      ('Rocky Ice world', 'Rocky ice world'),
      for (final c in ['I', 'II', 'III', 'IV', 'V'])
        ('Sudarsky class $c gas giant', 'Class $c gas giant'),
    ]) {
      expect(bodyTypeLabel(journal), label);
      expect(bodyTypeLabel(label), label);
    }
    expect(bodyTypeLabel('Rocky body'), 'Rocky body');
    expect(bodyTypeLabel('F (White) Star'), 'F (White) Star');
  });

  test('giant names and spectral classes omit journal qualifiers', () {
    for (final (code, name) in [
      ('M_RedGiant', 'M (Red giant) Star'),
      ('K_OrangeGiant', 'K (Yellow-Orange giant) Star'),
      ('M_RedSuperGiant', 'M (Red super giant) Star'),
      ('B_BlueWhiteSuperGiant', 'B (Blue-White super giant) Star'),
      ('A_BlueWhiteSuperGiant', 'A (Blue-White super giant) Star'),
      ('F_WhiteSuperGiant', 'F (White super giant) Star'),
      ('G_WhiteSuperGiant', 'G (White-Yellow super giant) Star'),
    ]) {
      final star = SystemBody.fromScan({...starScan, 'StarType': code})!;
      expect(star.subType, name);
      expect(star.spectralClass, '${code[0]}4');
    }
    final dwarf = SystemBody.fromScan({...starScan, 'StarType': 'DA'})!;
    expect(dwarf.spectralClass, 'DA4');
  });

  test('journal scans become bodies in the units of the game', () {
    final star = SystemBody.fromScan(starScan)!;
    expect(star.kind, BodyKind.star);
    expect(star.subType, 'F (White) Star');
    expect(star.spectralClass, 'F4');
    expect(star.isMainStar, isTrue);
    expect(star.solarRadii, closeTo(1.379, 0.001));
    expect(star.absoluteMagnitude, 2.45);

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
    expect(planet.parents.single.id, 0);
    expect(planet.scannedByPlayer, isTrue);
    expect(planet.wasDiscovered, isFalse);

    final packet = SystemBody.tryFromJson(jsonDecode(jsonEncode(planet)))!;
    expect(packet.orbitalInclination, 1.1);
    expect(packet.argumentOfPeriapsis, 74.4);
    expect(packet.ascendingNode, 15);
    expect(packet.meanAnomaly, 211);
    expect(packet.axialTilt, closeTo(22.9183, 0.0001));
    expect(packet.atmosphereComposition, {'Carbon dioxide': 99.3});
    expect(packet.solidComposition, {'Rock': 30.0, 'Metal': 70.0});
    expect(packet.reserveLevel, 'Pristine');
    expect(packet.rings.single.massMt, 2000000);
    expect(packet.rings.single.innerRadiusKm, 10000);
    expect(packet.rings.single.outerRadiusKm, 20000);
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
      'atmosphereComposition': {'Carbon dioxide': 75},
      'terraformingState': 'Not terraformable',
      'axialTilt': 0.401426,
      'argOfPeriapsis': 114.207832,
      'rings': [
        {'name': 'Colonia 1 A Ring', 'mass': 58071, 'innerRadius': 74500},
      ],
    })!;
    expect(edsm.knownToEdsm, isTrue);
    expect(edsm.edsmOnly, isTrue);
    expect(canParentFacility(edsm), isTrue);
    expect(edsm.scannedByPlayer, isFalse);
    expect(edsm.isTerraformable, isFalse);
    expect(edsm.axialTilt, closeTo(23.0, 0.001));
    expect(edsm.argumentOfPeriapsis, 114.207832);
    expect(edsm.solidComposition, {'Metal': 100});
    expect(edsm.rings.single.innerRadiusKm, 74500);
    final merged = SystemMap.mergeBodies(
      [edsm],
      [SystemBody.fromScan(planetScan)!],
    );
    expect(merged, hasLength(1));
    expect(merged.single.knownToEdsm, isTrue);
    expect(merged.single.scannedByPlayer, isTrue);
    expect(merged.single.gravityG, closeTo(2.224, 0.001));
    expect(merged.single.subType, 'Metal rich body');
    expect(merged.single.atmosphereComposition, {'Carbon dioxide': 99.3});
    expect(merged.single.solidComposition, {'Rock': 30.0, 'Metal': 70.0});
  });

  test('a positive pressure does not override the atmosphere type', () {
    const b4 = {
      'event': 'Scan',
      'BodyName': 'NGC 2168 BSB 5313 B 4',
      'PlanetClass': 'High metal content body',
      'Landable': true,
      'Atmosphere': '',
      'AtmosphereType': 'None',
      'SurfacePressure': 33.262383,
    };
    final airless = SystemBody.fromScan(b4)!;
    expect(airless.landable, isTrue);
    expect(airless.pressureAtm, greaterThan(0));
    expect(airless.hasSurfaceAtmosphere, isFalse);
    expect(
      SystemBody.fromScan({
        ...b4,
        'AtmosphereType': 'Methane',
      })!.hasSurfaceAtmosphere,
      isTrue,
    );
    expect(
      SystemBody.fromEdsm({
        'name': b4['BodyName'],
        'type': 'Planet',
        'atmosphereType': 'None',
        'surfacePressure': 0.000328,
      })!.atmosphere,
      'No atmosphere',
    );
  });

  test('the tracker forgets a system when the player leaves it', () {
    final tracker = SystemTracker();
    expect(tracker.apply(ev(jump)), isTrue);
    expect(
      tracker.apply(
        ev({'event': 'FSSDiscoveryScan', 'BodyCount': 32, 'Progress': 0.99}),
      ),
      isTrue,
    );
    expect(tracker.allBodiesFound, isFalse);
    expect(
      tracker.apply(
        ev({'event': 'FSSDiscoveryScan', 'BodyCount': 32, 'Progress': 1.0}),
      ),
      isTrue,
    );
    expect(tracker.allBodiesFound, isTrue);
    expect(tracker.apply(ev(starScan)), isTrue);
    expect(tracker.apply(ev(planetScan)), isTrue);
    // The detailed scan of a body adds to the body, no second entry.
    expect(tracker.apply(ev({...planetScan, 'Landable': true})), isTrue);
    final map = tracker.toMap()!;
    expect(map.bodyCount, 32);
    expect(map.allBodiesFound, isTrue);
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

  test('clients mark only an approached body once it is known', () {
    final tracker = SystemTracker()
      ..apply(ev({...jump, 'Body': 'Colonia', 'BodyID': 0, 'BodyType': 'Star'}))
      ..apply(ev(starScan));
    SystemMap clientMap() =>
        SystemMap.tryFromJson(jsonDecode(jsonEncode(tracker.toMap())))!;
    expect(BodyMarkers.forMap(clientMap(), null).current, isNull);

    const approach = {
      'event': 'ApproachBody',
      'Body': 'Colonia 1',
      'BodyID': 1,
    };
    tracker.apply(ev({...approach, 'SystemAddress': 42}));
    expect(clientMap().approachedBody, isNull);
    expect(tracker.apply(ev(approach)), isTrue);
    expect(clientMap().approachedBody, (id: 1, name: 'Colonia 1'));
    expect(BodyMarkers.forMap(clientMap(), null).current, isNull);
    tracker.apply(ev(planetScan));
    expect(BodyMarkers.forMap(clientMap(), null).current?.id, 1);

    tracker.apply(ev({...jump, 'StarSystem': 'Sol', 'SystemAddress': 1}));
    expect(clientMap().approachedBody, isNull);
  });

  test('leaving a body restores its target despite a stale status body', () {
    final address = jump['SystemAddress'];
    final planet = {'Body': 'Colonia 1', 'BodyID': 1, 'SystemAddress': address};
    final tracker = SystemTracker()
      ..apply(ev({...jump, 'event': 'Location', ...planet}))
      ..apply(ev(starScan))
      ..apply(ev(planetScan))
      ..apply(ev({'event': 'ScanOrganic', 'Body': 1, 'SystemAddress': address}))
      ..apply(
        ev({'event': 'SAAScanComplete', 'BodyID': 1, 'BodyName': 'Colonia 1'}),
      );
    final status = Status.fromServer(
      online: true,
      flags: 0x00200000,
      flags2: 0,
      guiFocus: 0,
      extra: {
        'BodyName': 'Colonia 1',
        'Destination': {'System': address, 'Body': 1, 'Name': 'Colonia 1'},
      },
    );
    BodyMarkers pins() => BodyMarkers.forMap(tracker.toMap()!, status);
    expect(pins().current, isNull);
    expect(pins().destination?.id, 1);
    tracker.apply(ev({'event': 'ApproachBody', ...planet}));
    expect(pins().current?.id, 1);
    expect(pins().destination, isNull);
    expect(tracker.apply(ev({'event': 'LeaveBody', ...planet})), isTrue);
    expect(tracker.toMap()!.approachedBody, isNull);
    expect(pins().current, isNull);
    expect(pins().destination?.id, 1);
  });

  test('live navigation respects the system, connection and crew', () {
    final map = SystemMap(
      name: 'Colonia',
      address: 123,
      approachedBody: (id: 1, name: 'Colonia 1'),
      bodies: [
        SystemBody.fromScan(starScan)!,
        SystemBody.fromScan(planetScan)!,
      ],
    );
    BodyMarkers pins(int system, {bool guest = false, bool online = true}) =>
        BodyMarkers.forMap(
          map,
          Status.fromServer(
            online: online,
            flags: 0x00200000,
            flags2: guest ? 0x20000 : 0,
            guiFocus: 0,
            extra: {
              'BodyName': 'Colonia',
              'Destination': {'System': system, 'Body': 0, 'Name': 'Colonia'},
            },
          ),
        );
    expect(pins(123).current?.id, 1);
    expect(pins(123).destination?.id, 0);
    expect(pins(456).destination, isNull);
    expect(pins(123, guest: true).current?.id, 1);
    expect(pins(123, guest: true).destination, isNull);
    expect(pins(123, online: false).destination, isNull);
    expect(BodyMarkers.forMap(map, null).destination, isNull);
  });

  test('ring mapping belongs to the parent body and survives a revisit', () {
    const system = 'NGC 2168 BSB 5313';
    const planet = '$system B 8';
    const ringA = '$planet A Ring';
    const ringB = '$planet B Ring';
    final arrival = ev({...jump, 'StarSystem': system});
    final scan = ev({
      'event': 'Scan',
      'StarSystem': system,
      'BodyName': planet,
      'BodyID': 16,
      'PlanetClass': 'Gas giant with ammonia based life',
      'Rings': [
        {'Name': ringA, 'RingClass': 'eRingClass_Rocky'},
        {'Name': ringB, 'RingClass': 'eRingClass_Icy'},
      ],
    });
    final ringScan = ev({
      'event': 'Scan',
      'StarSystem': system,
      'BodyName': ringB,
      'BodyID': 18,
      'Parents': [
        {'Planet': 16},
      ],
      'WasMapped': false,
    });
    final mapped = ev({
      'event': 'SAAScanComplete',
      'SystemAddress': jump['SystemAddress'],
      'BodyName': ringB,
      'BodyID': 18,
    });
    final tracker = SystemTracker()
      ..apply(arrival)
      ..apply(ringScan)
      ..apply(scan);
    final initial = tracker.toMap()!;
    expect(initial.bodies.map((body) => body.name), [planet]);
    expect(initial.bodies.single.rings.map((ring) => ring.mapped), [
      null,
      false,
    ]);

    expect(tracker.apply(mapped), isTrue);
    expect(tracker.apply(ringScan), isFalse);
    final packet = SystemMap.tryFromJson(
      jsonDecode(jsonEncode(tracker.toMap())),
    )!;
    final savedRings = packet.bodies.single.rings;
    expect(BodyMarkers.forMap(packet, null).current, isNull);
    expect(savedRings.map((ring) => ring.type), ['Rocky', 'Icy']);
    expect(savedRings.map((ring) => ring.mapped), [null, true]);

    tracker.apply(ev({...jump, 'StarSystem': 'Sol', 'SystemAddress': 1}));
    expect(tracker.apply(mapped), isFalse);
    tracker.apply(arrival);
    final edsm = SystemBody.fromEdsm({
      'name': planet,
      'type': 'Planet',
      'bodyId': 16,
      'rings': [
        {'name': 'A Ring', 'type': 'Rocky'},
        {'name': 'B Ring', 'type': 'Icy'},
      ],
    })!;
    final revisited = tracker.toMap(edsmBodies: [edsm])!.bodies.single.rings;
    expect(revisited.map((ring) => ring.name), [ringA, ringB]);
    expect(revisited.map((ring) => ring.mapped), [null, true]);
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

  test(
    'expired EDSM answers without bodies are refreshed on the next visit',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_edsm_missing');
      final now = DateTime.now();
      var clock = now;
      final cache = ResponseCache(
        file: () => File('${dir.path}/edsm.db'),
        maxAge: edsmCacheTtl,
        clock: () => clock,
      );
      var reply = '[]';
      var requests = 0;
      final api = EdsmApi(
        cache: cache,
        client: MockClient((final _) async {
          requests++;
          return http.Response(reply, 200);
        }),
      );
      try {
        expect((await api.bodies('Colonia')).status, EdsmStatus.notKnown);
        expect((await api.bodies('Colonia')).status, EdsmStatus.notKnown);
        expect(requests, 1);
        clock = now.subtract(const Duration(minutes: 16));
        await cache.write('bodies:colonia', const {});
        clock = now;
        reply = '{"error":"temporarily unavailable"}';
        expect((await api.bodies('Colonia')).status, EdsmStatus.unavailable);
        reply = '{"name":"Colonia","bodyCount":32,"bodies":[]}';
        final refreshed = await api.bodies('Colonia');
        expect(refreshed.status, EdsmStatus.ok);
        expect(refreshed.bodyCount, 32);
        expect(requests, 3);

        clock = now.subtract(const Duration(minutes: 16));
        await cache.write('bodies:colonia', const {
          'name': 'Colonia',
          'bodyCount': null,
          'bodies': [],
        });
        clock = now;
        expect((await api.bodies('Colonia')).bodyCount, 32);
        expect(requests, 4);
      } finally {
        api.close();
        await cache.close();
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

  test('moons and barycentric bodies retain their direct parents', () {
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
    final tree = BodyTree.orbital([
      b(0, const [], kind: BodyKind.star),
      b(1, const [BodyParent('Star', 0)]),
      b(2, const [BodyParent('Planet', 1), BodyParent('Star', 0)]),
      b(3, const [BodyParent('Null', 9), BodyParent('Star', 0)]),
      b(9, const [BodyParent('Star', 0)], kind: BodyKind.barycentre),
    ]);
    expect(tree.roots, hasLength(1));
    final star = tree.roots.single;
    expect(star.children.map((c) => c.body.id), [1, 9]);
    expect(star.children.last.children.single.body.id, 3);
    expect(star.children.first.children.single.body.id, 2);
  });

  testWidgets('Alpha Centauri sorts planets by orbit and masks EDSM discs', (
    tester,
  ) async {
    final bodies = [
      for (final (id, name, axis) in [
        (3, 'Alpha Centauri B', 6.3673),
        (9, '2071 AC3', 23.000016),
        (7, 'Lagrange', 9.5656852),
        (2, 'Alpha Centauri', 4.6327),
        (6, '2045 PC2', 9.5656844),
      ])
        SystemBody(
          id: id,
          name: name,
          kind: id <= 3 ? BodyKind.star : BodyKind.planet,
          parents: const [BodyParent('Null', 1), BodyParent('Null', 0)],
          semiMajorAxisAu: axis,
          knownToEdsm: true,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemOrbits(
            system: 'Alpha Centauri',
            bodies: bodies,
            showSurveyProgress: true,
          ),
        ),
      ),
    );
    final diagram = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.child is Stack,
    );
    final plane = tester.renderObject<RenderBox>(diagram);
    final canvas = TestRecordingCanvas();
    tester.widget<CustomPaint>(diagram).painter!.paint(canvas, plane.size);
    final clip =
        canvas.invocations
                .singleWhere(
                  (record) => record.invocation.memberName == #clipPath,
                )
                .invocation
                .positionalArguments
                .first
            as Path;
    final centers = <int, Offset>{};
    for (final body in bodies) {
      final glyph = find.descendant(
        of: find.byKey(ValueKey('orbit-body-${body.kind.name}-${body.id}')),
        matching: find.byType(BodyGlyph),
      );
      final center = plane.globalToLocal(tester.getCenter(glyph));
      centers[body.id!] = center;
      expect(clip.contains(center), isFalse, reason: body.name);
    }
    expect(centers[2]!.dy, lessThan(centers[3]!.dy));
    expect(centers[6]!.dx, lessThan(centers[7]!.dx));
    expect(centers[7]!.dx, lessThan(centers[9]!.dx));
    expect(clip.contains(Offset.lerp(centers[7], centers[9], .5)!), isTrue);
  });

  test('the orbital tree restores nested barycentres from journal parents', () {
    final tracker = SystemTracker()..apply(ev(jump));
    tracker.apply(
      ev({
        'event': 'ScanBaryCentre',
        'StarSystem': 'Colonia',
        'BodyID': 6,
        'SemiMajorAxis': 1500000000.0,
      }),
    );
    for (final (id, suffix) in [(7, 'A'), (8, 'B')]) {
      tracker.apply(
        ev({
          ...starScan,
          'BodyName': 'Colonia $suffix',
          'BodyID': id,
          'Parents': [
            {'Null': 6},
            {'Null': 0},
          ],
        }),
      );
    }
    tracker.apply(
      ev({
        ...planetScan,
        'BodyName': 'Colonia A 1 a',
        'BodyID': 10,
        'Parents': [
          {'Planet': 9},
          {'Star': 7},
          {'Null': 6},
          {'Null': 0},
        ],
      }),
    );
    final tree = BodyTree.orbital(tracker.toMap()!.bodies);
    final root = tree.roots.single;
    expect(root.body.kind, BodyKind.barycentre);
    expect(root.body.id, 0);
    expect(root.placeholder, isTrue);
    final pair = root.children.single;
    expect(pair.body.id, 6);
    expect(pair.placeholder, isFalse);
    expect(pair.children.map((final node) => node.body.name), [
      'Colonia A',
      'Colonia B',
    ]);
    final unseenPlanet = pair.children.first.children.single;
    expect(unseenPlanet.body.id, 9);
    expect(unseenPlanet.placeholder, isTrue);
    expect(unseenPlanet.children.single.body.id, 10);
  });

  test('predictions fill gaps at each level of the named orbit', () {
    const star = SystemBody(id: 0, name: 'Colonia', kind: BodyKind.star);
    SystemBody planet(
      final int id,
      final String name,
      final List<BodyParent> parents,
    ) => SystemBody(
      id: id,
      name: 'Colonia $name',
      kind: BodyKind.planet,
      parents: parents,
    );
    final tree = BodyTree.orbital([
      star,
      planet(2, '2', const [BodyParent('Star', 0)]),
      planet(9, '9', const [BodyParent('Star', 0)]),
      planet(13, '9 c', const [BodyParent('Planet', 9), BodyParent('Star', 0)]),
      planet(16, '9 c 3', const [
        BodyParent('Planet', 13),
        BodyParent('Planet', 9),
      ]),
      planet(21, '9 a c', const [
        BodyParent('Planet', 18),
        BodyParent('Planet', 9),
      ]),
    ], system: 'Colonia');
    final planets = tree.roots.single.children;
    expect(planets.map((n) => n.name), [
      for (var index = 1; index <= 9; index++) 'Colonia $index',
    ]);
    expect(
      planets.where((n) => n.predicted).map((n) => n.body.id),
      everyElement(isNull),
    );
    expect(planets.where((n) => !n.predicted).map((n) => n.body.id), [2, 9]);
    final moons = planets.last.children;
    expect(moons.map((n) => n.name), [
      'Colonia 9 a',
      'Colonia 9 b',
      'Colonia 9 c',
    ]);
    expect(moons.first.body.id, 18);
    expect(moons.first.placeholder, isTrue);
    expect(moons[1].predicted, isTrue);
    expect(moons.first.children.map((n) => n.name), [
      'Colonia 9 a a',
      'Colonia 9 a b',
      'Colonia 9 a c',
    ]);
    expect(moons.last.children.map((n) => n.name), [
      'Colonia 9 c 1',
      'Colonia 9 c 2',
      'Colonia 9 c 3',
    ]);
  });

  test('missing planets fill the orbit beside a binary bracket', () {
    final tree = BodyTree.orbital([
      const SystemBody(id: 0, name: 'Colonia', kind: BodyKind.star),
      for (final n in [8, 9])
        SystemBody(
          id: n,
          name: 'Colonia $n',
          kind: BodyKind.planet,
          parents: const [BodyParent('Null', 7), BodyParent('Star', 0)],
        ),
    ], system: 'Colonia');
    final planets = tree.roots.single.children;
    expect(planets.take(7).map((n) => n.name), [
      for (var n = 1; n <= 7; n++) 'Colonia $n',
    ]);
    final binary = planets.last;
    expect(binary.body.kind, BodyKind.barycentre);
    expect(binary.children.map((n) => n.name), ['Colonia 8', 'Colonia 9']);
  });

  testWidgets('delete confirms an EDSM-only body even without a BodyID', (
    tester,
  ) async {
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    final previousActivity = settings.pilotActivity;
    addTearDown(() => settings.pilotActivity = previousActivity);
    final remote = RemoteData.instance;
    final previous = remote.remote;
    addTearDown(() => remote.remote = previous);
    final deletes = <Map<String, Object?>>[];
    remote.remote = (kind, params) async {
      expect(kind, DataKind.deleteEdsmBody);
      deletes.add(params);
      return true;
    };
    final target = SystemBody.fromEdsm({
      'id': 648012459,
      'name': 'Sol Test Body',
      'type': 'Star',
      'isMainStar': true,
      'bodyId': null,
    })!;
    Future<void> show(
      List<SystemBody> catalogue, {
      List<SystemBody> local = const [],
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            survey: const SystemSurvey(
              system: 'Sol',
              honked: true,
              bodyCount: 1,
            ),
            map: SystemMap(
              name: 'Sol',
              bodies: local,
            ).withEdsm(catalogue, 1, EdsmStatus.ok),
          ),
        ),
      ),
    );
    expect(canParentFacility(target), isFalse);
    settings.pilotActivity = PilotActivity.cruising;
    await show([target]);
    await tester.pumpAndSettle();
    final previews = find.ancestor(
      of: find.byType(BodyGlyph),
      matching: find.byWidgetPredicate(
        (w) =>
            w is ColorFiltered &&
            w.colorFilter == bodyColorFilter(preview: true, dimmed: false),
      ),
    );
    expect(previews, findsNothing);
    await _tapBody(tester, find.byType(BodyGlyph));
    expect(find.text('Delete'), findsOneWidget);
    settings.pilotActivity = PilotActivity.colonisation;
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsOneWidget);
    expect(find.byType(BodyGlyph), findsOneWidget);
    expect(previews, findsNothing);
    settings.pilotActivity = PilotActivity.exploration;
    await tester.pumpAndSettle();
    expect(previews, findsOneWidget);
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('Delete');
    expect(
      find.text('Remove Sol Test Body from the local EDSM cache?'),
      findsOneWidget,
    );
    await tap('Cancel');
    expect(deletes, isEmpty);
    await tap('Delete');
    await tap('Delete');
    expect(deletes.single, {'name': 'Sol', 'edsmId': 648012459});
    await show([]);
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);
    final local = SystemBody.fromScan({
      'BodyName': target.name,
      'BodyID': 3,
      'StarType': 'G',
    }, scannedByPlayer: false)!;
    await show([target], local: [local]);
    await tester.pumpAndSettle();
    await _tapBody(tester, find.byType(BodyGlyph));
    expect(find.text('Delete'), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
    final merged = tester
        .widget<SystemBodiesPanel>(find.byType(SystemBodiesPanel))
        .map
        .bodies
        .single;
    expect(merged.edsmOnly, isFalse);
    expect(previews, findsNothing);
    expect(canParentFacility(merged), isTrue);
    settings.pilotActivity = PilotActivity.cruising;
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SystemBodiesPanel>(find.byType(SystemBodiesPanel))
          .map
          .bodies
          .single,
      same(merged),
    );
  });

  testWidgets('system editor uses the scanned reserves and exact address', (
    tester,
  ) async {
    final remote = RemoteData.instance;
    final previous = remote.remote;
    addTearDown(() => remote.remote = previous);
    final edits = <Map<String, Object?>>[];
    remote.remote = (kind, params) async {
      expect(kind, DataKind.editSystemReserves);
      edits.add(params);
      return true;
    };
    const address = '9007199254740993';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            map: SystemMap(
              name: 'Colonia',
              address: int.parse(address),
              addressKey: address,
              bodies: [SystemBody.fromScan(planetScan)!],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('system-edit'));
    Future<void> tap(Finder item) async {
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    expect(
      tester.getCenter(button).dy,
      tester.getCenter(find.byTooltip('Fit system')).dy,
    );
    await tap(button);
    expect(find.text('Resource reserves'), findsOneWidget);
    expect(find.text('Pristine'), findsOneWidget);
    await tap(find.text('Save'));
    expect(edits, isEmpty);
    await tap(button);
    await tap(find.byType(DropdownButtonFormField<String>));
    await tap(find.text('Major').last);
    await tap(find.text('Save'));
    expect(edits.single, {'address': address, 'reserveLevel': 'Major'});
  });

  testWidgets('the local news open from the system map, the body card '
      'bookmarks the body and its ring', (tester) async {
    var opened = 0;
    const body = SystemBody(
      id: 1,
      name: 'Colonia 1',
      kind: BodyKind.planet,
      radiusKm: 60000,
      rings: [BodyRing(name: 'Colonia 1 A Ring', type: 'Rocky')],
    );
    Future<void> show({final VoidCallback? onNews}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            map: const SystemMap(name: 'Colonia', address: 5, bodies: [body]),
            onNews: onNews,
          ),
        ),
      ),
    );
    await show();
    expect(find.byKey(const ValueKey('system-local-news')), findsNothing);
    await show(onNews: () => opened++);
    final news = find.byKey(const ValueKey('system-local-news'));
    expect(
      tester.getCenter(news).dy,
      tester.getCenter(find.byTooltip('Fit system')).dy,
    );
    await tester.tap(news);
    expect(opened, 1);
    await _tapBody(tester, find.byType(BodyGlyph));
    expect(find.byKey(const ValueKey('body-bookmark')), findsOneWidget);
  });

  testWidgets('a prediction uses a question mark until the real body arrives', (
    tester,
  ) async {
    const last = SystemBody(id: 2, name: 'Colonia 2', kind: BodyKind.planet);
    const first = SystemBody(id: 1, name: 'Colonia 1', kind: BodyKind.planet);
    Future<void> show(final List<SystemBody> bodies) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            map: SystemMap(name: 'Colonia', bodyCount: 2, bodies: bodies),
          ),
        ),
      ),
    );
    await show([last]);
    expect(find.text('1 of 2 bodies known'), findsNothing);
    expect(find.byIcon(Icons.question_mark), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(Icons.question_mark)).dy,
      closeTo(tester.getCenter(find.byType(BodyGlyph)).dy, 0.001),
    );
    const prediction = 'Colonia 1 · Predicted from a gap in the body names';
    expect(find.bySemanticsLabel(RegExp(prediction)), findsOneWidget);
    expect(find.byTooltip(prediction), findsNothing);
    await show([first, last]);
    expect(find.text('2 of 2 bodies known'), findsNothing);
    expect(find.byIcon(Icons.question_mark), findsNothing);
    expect(find.text('1'), findsOneWidget);
    await show([
      last,
      const SystemBody(id: 1, name: 'Named world', kind: BodyKind.planet),
    ]);
    expect(find.byIcon(Icons.question_mark), findsNothing);
  });

  testWidgets('a wide planet does not push a submoon away from its parent', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemOrbits(
            system: 'Test',
            bodies: [
              const SystemBody(id: 0, name: 'Test', kind: BodyKind.star),
              for (final id in [1, 2]) ...[
                SystemBody(
                  id: id,
                  name: 'Test $id',
                  kind: BodyKind.planet,
                  radiusKm: id == 1 ? 68000 : 1700,
                  parents: const [BodyParent('Star', 0)],
                ),
                SystemBody(
                  id: id + 10,
                  name: 'Test $id a',
                  kind: BodyKind.planet,
                  radiusKm: 900,
                  parents: [BodyParent('Planet', id)],
                ),
                SystemBody(
                  id: id + 20,
                  name: 'Test $id a a',
                  kind: BodyKind.planet,
                  radiusKm: 500,
                  parents: [BodyParent('Planet', id + 10)],
                ),
              ],
            ],
          ),
        ),
      ),
    );
    double x(int id) => tester
        .getCenter(
          find.descendant(
            of: find.byKey(ValueKey('orbit-body-planet-$id')),
            matching: find.byType(BodyGlyph),
          ),
        )
        .dx;
    expect(x(21), greaterThan(x(11)));
    expect(x(21) - x(11), closeTo(x(22) - x(12), .001));
    expect(x(21), lessThan(x(2)));
  });

  testWidgets(
    'binary planets use a bracket and ordinary moons a straight line',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SystemOrbits(
                system: 'Colonia',
                bodies: [
                  const SystemBody(id: 0, name: 'Colonia', kind: BodyKind.star),
                  const SystemBody(
                    id: 1,
                    name: 'Colonia 1',
                    kind: BodyKind.planet,
                    parents: [BodyParent('Star', 0)],
                  ),
                  const SystemBody(
                    id: 3,
                    name: 'Colonia 2',
                    kind: BodyKind.planet,
                    parents: [BodyParent('Null', 2), BodyParent('Star', 0)],
                  ),
                  const SystemBody(
                    id: 4,
                    name: 'Colonia 3',
                    kind: BodyKind.planet,
                    parents: [BodyParent('Null', 2), BodyParent('Star', 0)],
                  ),
                  const SystemBody(
                    id: 5,
                    name: 'Colonia 4 Long name',
                    kind: BodyKind.planet,
                    parents: [BodyParent('Star', 0)],
                  ),
                  for (var index = 0; index < 3; index++)
                    SystemBody(
                      id: 11 + index,
                      name: 'Colonia 1 ${'abc'[index]}',
                      kind: BodyKind.planet,
                      parents: const [
                        BodyParent('Planet', 1),
                        BodyParent('Star', 0),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      final diagram = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.child is Stack,
      );
      final plane = tester.renderObject<RenderBox>(diagram);
      Finder body(final int id) =>
          find.byKey(ValueKey('orbit-body-planet-$id'));
      Finder glyph(final int id) =>
          find.descendant(of: body(id), matching: find.byType(BodyGlyph));
      Offset center(final int id) =>
          plane.globalToLocal(tester.getCenter(glyph(id)));
      final before = center(1);
      final first = center(3);
      final second = center(4);
      final after = center(5);
      expect(first.dx - before.dx, lessThan(60));
      expect(after.dx - second.dx, greaterThan(second.dx - first.dx));
      Rect caption(int id, String label) => tester.getRect(
        find.descendant(of: body(id), matching: find.text(label)),
      );
      // The planet leads down to its moons. The intermediate moons have
      // vertical connectors on both sides, the last has only one above it.
      Rect disc(int id) => Rect.fromCircle(
        center: tester.getCenter(glyph(id)),
        radius: BodyGlyph.discRadius(
          BodyKind.planet,
          tester.getRect(glyph(id)).width,
        ),
      );
      expect(caption(1, '1').bottom, lessThan(disc(1).top));
      for (final (id, name) in [(11, '1 a'), (12, '1 b')]) {
        expect(caption(id, name).right, lessThan(disc(id).left));
        expect(
          caption(id, name).center.dy,
          closeTo(tester.getCenter(glyph(id)).dy, .01),
        );
      }
      expect(
        caption(13, '1 c').top,
        greaterThan(tester.getCenter(glyph(13)).dy),
      );
      final lines = _orbitSegments(tester, diagram);
      final bracket = lines.singleWhere(
        (line) =>
            (line.left - first.dx).abs() < .001 &&
            (line.right - second.dx).abs() < .001,
      );
      // Both legs and the crossbar must form one stroked contour.
      expect(bracket.bottomLeft, offsetMoreOrLessEquals(first, epsilon: .001));
      expect(
        bracket.bottomRight,
        offsetMoreOrLessEquals(second, epsilon: .001),
      );
      expect(bracket.top, lessThan(first.dy));
      expect(
        lines,
        containsAll(
          [
            Rect.fromPoints(before, first),
            Rect.fromPoints(second, after),
            Rect.fromPoints(before, center(11)),
            Rect.fromPoints(center(11), center(12)),
            Rect.fromPoints(center(12), center(13)),
          ].map((rect) => rectMoreOrLessEquals(rect, epsilon: 0.001)),
        ),
      );
      expect(
        lines,
        isNot(contains(rectMoreOrLessEquals(Rect.fromPoints(first, second)))),
      );
      expect(
        find.byKey(const ValueKey('orbit-body-barycentre-2')),
        findsNothing,
      );
    },
  );

  for (final (kind, axis) in [
    (BodyKind.star, Axis.vertical),
    (BodyKind.planet, Axis.horizontal),
  ]) {
    testWidgets('nested ${axis.name} brackets each get their own lane', (
      tester,
    ) async {
      final vertical = axis == Axis.vertical;
      Future<void> show(final int levels) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SystemOrbits(
                system: 'Colonia',
                bodyCount: 4,
                bodies: [
                  for (var index = 0; index < 4; index++)
                    SystemBody(
                      id: 10 + index,
                      name: 'Colonia ${vertical ? 'ABCD'[index] : index + 1}',
                      kind: kind,
                      parents: [
                        for (
                          var level = math.max(0, index - 1);
                          level < levels;
                          level++
                        )
                          BodyParent('Null', level),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      );

      final diagram = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.child is Stack,
      );
      double clearance() {
        final size = tester.getSize(diagram);
        return vertical ? size.width : size.height;
      }

      await show(0);
      final noBracketSize = clearance();
      await show(1);
      final oneBracketSize = clearance();
      expect(oneBracketSize, greaterThan(noBracketSize));
      await show(3);
      expect(clearance() - oneBracketSize, closeTo(16, 0.001));

      final centers = tester
          .widgetList<BodyGlyph>(find.byType(BodyGlyph))
          .map((glyph) => tester.getCenter(find.byWidget(glyph)))
          .toList();
      final bodyAxis = vertical ? centers.first.dx : centers.first.dy;
      for (final center in centers) {
        expect(vertical ? center.dx : center.dy, bodyAxis);
      }

      final lanes = <double>[];
      for (final line in _orbitSegments(tester, diagram)) {
        if (line.width > 0 && line.height > 0) {
          lanes.add(vertical ? line.left : line.top);
        }
      }
      lanes.sort();
      expect(lanes, hasLength(3));
      expect(lanes.first, greaterThanOrEqualTo(0));
      for (var index = 1; index < lanes.length; index++) {
        expect(lanes[index] - lanes[index - 1], closeTo(8, 0.001));
      }
    });
  }

  testWidgets('numbered stars share the planet row between A and BC', (
    tester,
  ) async {
    const system = 'Phroea Hype DH-L d8-12';
    const snapshotKey = ValueKey('circumbary-orbits');
    const outerParents = [BodyParent('Null', 0)];
    const innerParents = [BodyParent('Null', 2), ...outerParents];
    // The T Tauri stars in slots 1, 3 and 7 arrive before their partners.
    final stars = [
      for (final (id, suffix) in [(1, 'A'), (3, 'B'), (4, 'C')])
        SystemBody(
          id: id,
          name: '$system $suffix',
          kind: BodyKind.star,
          parents: id == 1 ? outerParents : innerParents,
        ),
    ];
    final row = [
      for (final (number, id, pair) in [
        (1, 6, 5),
        (2, 7, 5),
        (3, 9, 8),
        (4, 10, 8),
        (5, 12, 11),
        (6, 13, 11),
        (7, 15, 14),
        (8, 16, 14),
        (9, 17, null),
      ])
        SystemBody(
          id: id,
          name: '$system ABC $number',
          kind: const {1, 3, 7}.contains(number)
              ? BodyKind.star
              : BodyKind.planet,
          parents: [
            if (pair != null) BodyParent('Null', pair),
            ...outerParents,
          ],
        ),
    ];
    final early = BodyTree.orbital([
      ...stars,
      ...row.where((body) => body.kind == BodyKind.star),
    ], system: system);
    final children = early.roots.single.children;
    expect(children.where((n) => n.predicted).map((n) => n.name), [
      for (final number in [2, 4, 5, 6]) '$system ABC $number',
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: snapshotKey,
              child: SystemOrbits(
                system: system,
                bodyCount: 12,
                bodies: [...stars, ...row.reversed],
              ),
            ),
          ),
        ),
      ),
    );

    final diagram = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.child is Stack,
    );
    final lines = _orbitSegments(tester, diagram);
    // The painter's paths are in diagram units, before fitting the viewport.
    final plane = tester.renderObject<RenderBox>(diagram);
    Offset center(final String key) => plane.globalToLocal(
      tester.getCenter(
        find.descendant(
          of: find.byKey(ValueKey('orbit-body-$key')),
          matching: find.byType(BodyGlyph),
        ),
      ),
    );
    final a = center('star-1');
    final b = center('star-3');
    final c = center('star-4');
    final positions = [
      for (final body in row) center('${body.kind.name}-${body.id}'),
    ];
    final planet = positions.first;
    expect([b.dx, c.dx], everyElement(a.dx));
    expect(planet.dy, greaterThan(a.dy));
    expect(planet.dy, lessThan(b.dy));
    expect(c.dy, greaterThan(b.dy));
    var previous = a.dx;
    for (final p in positions) {
      expect(p.dx, greaterThan(previous));
      expect(p.dy, closeTo(planet.dy, 0.001));
      previous = p.dx;
    }
    for (var i = 0; i < 8; i += 2) {
      final bracket = lines.singleWhere(
        (line) =>
            (line.left - positions[i].dx).abs() < .001 &&
            (line.right - positions[i + 1].dx).abs() < .001,
      );
      expect(bracket.bottom, closeTo(planet.dy, .001));
      expect(bracket.top, lessThan(planet.dy));
      expect(
        lines,
        contains(
          rectMoreOrLessEquals(
            Rect.fromPoints(positions[i + 1], positions[i + 2]),
            epsilon: 0.001,
          ),
        ),
      );
    }

    final rails =
        lines.where((line) => line.height > 8 && line.left < a.dx).toList()
          ..sort((a, b) => a.left.compareTo(b.left));
    expect(rails, hasLength(2));
    final outer = rails.first;
    final inner = rails.last;
    expect(outer.top, closeTo(a.dy, 0.001));
    expect(outer.bottom, closeTo(inner.center.dy, 0.001));
    final cross = Offset(a.dx, planet.dy);
    final diagonals = lines.where(
      (line) => line.width == 8 && line.height == 8,
    );
    expect(diagonals, hasLength(2));
    for (final diagonal in diagonals) {
      expect(diagonal.center, offsetMoreOrLessEquals(cross, epsilon: 0.001));
    }
    final lead = lines.singleWhere(
      (line) => (line.right - planet.dx).abs() < 0.001 && line.width > 0,
    );
    expect(
      lead,
      rectMoreOrLessEquals(Rect.fromPoints(cross, planet), epsilon: 0.001),
    );

    await tester.runAsync(() async {
      final snapshot = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(snapshotKey),
      );
      final joint = plane.localToGlobal(
        Offset(outer.left, planet.dy),
        ancestor: snapshot,
      );
      final image = await snapshot.toImage();
      try {
        final bytes = (await image.toByteData())!;
        final x = joint.dx.round();
        final y = joint.dy.round();
        List<int> railCoverage(final int row) => [
          for (final column in [x - 1, x])
            bytes.getUint8(4 * (row * image.width + column) + 3),
        ];
        final before = railCoverage(y - 12);
        expect(before.any((alpha) => alpha > 0), isTrue);
        expect(railCoverage(y + 12), before);
      } finally {
        image.dispose();
      }
    });
  });

  testWidgets('diagram scales visible discs by orbit and physical radius', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemOrbits(
            system: 'Example',
            bodies: const [
              SystemBody(
                id: 0,
                name: 'Example A',
                kind: BodyKind.star,
                solarRadii: 1,
              ),
              SystemBody(
                id: 1,
                name: 'Example B',
                kind: BodyKind.star,
                solarRadii: 148,
              ),
              SystemBody(
                id: 2,
                name: 'Example C',
                kind: BodyKind.star,
                solarRadii: .000015,
              ),
              SystemBody(
                id: 3,
                name: 'Example A 1',
                kind: BodyKind.planet,
                radiusKm: 6378,
                parents: [BodyParent('Star', 0)],
              ),
              SystemBody(
                id: 4,
                name: 'Example A 1 a',
                kind: BodyKind.planet,
                radiusKm: 1738,
                parents: [BodyParent('Planet', 3)],
              ),
              SystemBody(
                id: 5,
                name: 'Example A 2',
                kind: BodyKind.star,
                solarRadii: 46334 / 695700,
                parents: [BodyParent('Star', 0)],
              ),
            ],
          ),
        ),
      ),
    );
    double radius(BodyKind kind, int id) {
      final tile = find.byKey(ValueKey('orbit-body-${kind.name}-$id'));
      final glyph = find.descendant(of: tile, matching: find.byType(BodyGlyph));
      return BodyGlyph.discRadius(kind, tester.getSize(glyph).width);
    }

    final unit = radius(BodyKind.star, 0) / 3.4;
    expect(radius(BodyKind.star, 1) / unit, closeTo(6.94, .01));
    expect(radius(BodyKind.star, 2) / unit, closeTo(1, .001));
    expect(radius(BodyKind.planet, 3) / unit, closeTo(.283, .001));
    expect(radius(BodyKind.planet, 4) / unit, closeTo(.193, .001));
    expect(radius(BodyKind.star, 5) / unit, closeTo(1.051, .001));
  });

  testWidgets('the arrival star glows beyond the edge of the diagram', (
    tester,
  ) async {
    const snapshot = ValueKey('star-glow');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RepaintBoundary(
            key: snapshot,
            child: SystemOrbits(
              system: 'Colonia',
              bodies: [
                const SystemBody(
                  id: 0,
                  name: 'Colonia',
                  kind: BodyKind.star,
                  subType: 'A',
                  solarRadii: 1,
                ),
                // These widths put the last tile a rounding error past the
                // right edge, which used to clip the whole diagram.
                for (final id in [1, 2])
                  SystemBody(
                    id: id,
                    name: 'Colonia $id',
                    kind: BodyKind.planet,
                    radiusKm: 3000,
                    parents: const [BodyParent('Star', 0)],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final star = find.byType(BodyGlyph).first;
    final center = tester.getCenter(star).dx.floor();
    final top = tester.getTopLeft(star).dy.floor();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(snapshot),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        final data = (await image.toByteData())!;
        // A strip just above the glyph must be lit even between grid lines.
        final row = (top - 4) * image.width;
        for (var x = center - 5; x <= center + 5; x++) {
          expect(data.getUint8(4 * (row + x)), greaterThan(15));
        }
      } finally {
        image.dispose();
      }
    });
  });

  testWidgets('journal discs look the same for every commander', (
    tester,
  ) async {
    const snapshotKey = ValueKey('orbit-snapshot');
    Future<void> show(final bool showSurveyProgress) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: snapshotKey,
              child: SystemOrbits(
                system: 'Colonia',
                bodyCount: 2,
                showSurveyProgress: showSurveyProgress,
                bodies: const [
                  SystemBody(
                    id: 1,
                    name: 'Colonia 1',
                    kind: BodyKind.planet,
                    parents: [BodyParent('Null', 0)],
                  ),
                  SystemBody(
                    id: 2,
                    name: 'Colonia 2',
                    kind: BodyKind.planet,
                    parents: [BodyParent('Null', 0)],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future<List<int>> discPixel() async => (await tester.runAsync(() async {
      final boundary = find.byKey(snapshotKey);
      final center =
          tester.getCenter(find.byType(BodyGlyph).first) -
          tester.getTopLeft(boundary);
      final image = await tester
          .renderObject<RenderRepaintBoundary>(boundary)
          .toImage();
      try {
        // The bracket connects to the centre of the disc from above.
        final pixel =
            4 * ((center.dy - 6).floor() * image.width + center.dx.floor());
        final bytes = (await image.toByteData())!;
        return [
          for (var index = 0; index < 4; index++) bytes.getUint8(pixel + index),
        ];
      } finally {
        image.dispose();
      }
    }))!;

    await show(false);
    final ordinary = await discPixel();
    await show(true);
    final exploration = await discPixel();
    expect(ordinary.last, 255);
    expect(exploration, ordinary);
  });

  testWidgets('ringed glyphs share the same drawing and detail data', (
    tester,
  ) async {
    const body = SystemBody(
      id: 1,
      name: 'Colonia 1',
      kind: BodyKind.planet,
      subType: 'Class I gas giant',
      radiusKm: 60000,
      rings: [
        BodyRing(name: 'Colonia 1 A Ring', type: 'Rocky', mapped: false),
        BodyRing(name: 'Colonia 1 B Ring', type: 'Icy', mapped: true),
        BodyRing(name: 'Colonia 1 C Ring', type: 'Icy'),
      ],
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            map: SystemMap(name: 'Colonia', bodies: [body]),
          ),
        ),
      ),
    );
    final glyph = find.byType(BodyGlyph);
    expect(tester.widget<BodyGlyph>(glyph).rings, body.rings);
    await _tapBody(tester, glyph);
    expect(find.text('Colonia 1 A Ring'), findsOneWidget);
    expect(find.text('Colonia 1 B Ring'), findsOneWidget);
    expect(find.text('Colonia 1 C Ring'), findsOneWidget);
    expect(find.text('Mapping status'), findsNothing);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SystemBodiesPanel(
            map: SystemMap(name: 'Colonia', bodies: [body]),
            showSurveyProgress: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tapBody(tester, glyph);
    expect(find.text('Mapping status'), findsNWidgets(2));
    expect(find.text('Mapped'), findsOneWidget);
    expect(find.text('Not mapped'), findsOneWidget);
  });

  testWidgets(
    'surface atmospheres and landable bodies have separate outlines',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SystemOrbits(
              system: 'Colonia',
              bodies: [
                SystemBody(
                  id: 1,
                  name: 'Colonia 1',
                  kind: BodyKind.planet,
                  atmosphere: 'Thin methane',
                  landable: true,
                ),
                SystemBody(
                  id: 2,
                  name: 'Colonia 2',
                  kind: BodyKind.planet,
                  atmosphere: 'No atmosphere',
                  terraformState: 'Terraformable',
                ),
                SystemBody(id: 3, name: 'Colonia 3', kind: BodyKind.planet),
                SystemBody(
                  id: 4,
                  name: 'Colonia 4',
                  kind: BodyKind.planet,
                  subType: 'Gas giant with ammonia based life',
                  atmosphereComposition: {'Hydrogen': 67},
                ),
                SystemBody(
                  id: 5,
                  name: 'Colonia 5',
                  kind: BodyKind.planet,
                  landable: true,
                  atmosphere: 'No atmosphere',
                  pressureAtm: 33.262383 / 101325,
                ),
              ],
            ),
          ),
        ),
      );
      Iterable<Invocation> draw(final int id) {
        final glyph = find.descendant(
          of: find.byKey(ValueKey('orbit-body-planet-$id')),
          matching: find.byType(BodyGlyph),
        );
        final painting = find.descendant(
          of: glyph,
          matching: find.byType(CustomPaint),
        );
        final canvas = TestRecordingCanvas();
        tester
            .widget<CustomPaint>(painting)
            .painter!
            .paint(canvas, tester.getSize(painting));
        return canvas.invocations.map((record) => record.invocation);
      }

      List<double> circles(int id) => [
        for (final call in draw(id))
          if (call.memberName == #drawCircle)
            call.positionalArguments[1] as double,
      ];
      for (final id in [2, 3, 4, 5]) {
        expect(circles(id), hasLength(1));
      }
      final [atmosphereRadius, disc] = circles(1);
      expect(atmosphereRadius, closeTo(disc * BodyGlyph.atmosphereScale, .01));
      // A gas giant has atmospheric composition but no separate halo.
      for (final id in [1, 2, 3, 4, 5]) {
        final body = find.byKey(ValueKey('orbit-body-planet-$id'));
        final glyph = find.descendant(
          of: body,
          matching: find.byType(BodyGlyph),
        );
        final label = find.descendant(of: body, matching: find.text('$id'));
        final box = tester.renderObject<RenderBox>(glyph);
        final top = _labelInkTop(tester, label).dy;
        final inner = circles(id).first + 1;
        final outer = id == 1 || id == 5
            ? inner + math.min(2.0, inner * .095)
            : circles(id).first;
        final limb = box.localToGlobal(
          box.size.center(Offset.zero) + Offset(0, outer),
        );
        expect(top - limb.dy, closeTo(3 * BodyBrackets.diagramStroke, .01));
      }
      for (final id in [1, 5]) {
        final calls = draw(id);
        final arc = calls.singleWhere(
          (call) =>
              call.memberName == #drawPath &&
              (call.positionalArguments.first as Path).fillType !=
                  PathFillType.evenOdd,
        );
        final path = arc.positionalArguments.first as Path;
        final paint = arc.positionalArguments.last as Paint;
        expect(paint.color.toARGB32(), 0xFF3BA7C5);
        final outerDisc = calls.firstWhere(
          (call) => call.memberName == #drawCircle,
        );
        final center = outerDisc.positionalArguments[0] as Offset;
        final limb = id == 1 ? atmosphereRadius : disc;
        bool contains(final double degrees, final double distance) =>
            path.contains(
              center +
                  Offset.fromDirection(
                    degrees * math.pi / 180,
                    limb + distance,
                  ),
            );
        expect(contains(215, 0.95), isFalse);
        expect(contains(215, 1.05), isTrue);
        expect(contains(215, 2.4), isTrue);
        for (final tip in [120.0, 310.0]) {
          expect(contains(tip, 1.05), isTrue);
          expect(contains(tip, 1.5), isFalse);
        }
      }
    },
  );

  testWidgets('only the left mouse button pans the system diagram', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SystemOrbits(
            system: 'Colonia',
            bodies: [
              SystemBody(id: 1, name: 'Colonia 1', kind: BodyKind.planet),
            ],
          ),
        ),
      ),
    );
    final planet = find.byType(BodyGlyph);
    Future<Offset> drag(int buttons) async {
      final before = tester.getCenter(planet);
      await tester.dragFrom(
        const Offset(80, 80),
        const Offset(80, 40),
        kind: PointerDeviceKind.mouse,
        buttons: buttons,
      );
      await tester.pumpAndSettle();
      return tester.getCenter(planet) - before;
    }

    expect(await drag(kSecondaryMouseButton), Offset.zero);
    expect(await drag(kMiddleMouseButton), Offset.zero);
    final moved = await drag(kPrimaryMouseButton);
    expect(moved.dx, greaterThan(0));
    expect(moved.dy, greaterThan(0));
  });

  testWidgets('hover brackets frame the planet and leave its label clear', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(
            name: 'Colonia',
            bodies: [
              SystemBody(
                id: 1,
                name: 'Colonia 1',
                kind: BodyKind.planet,
                landable: true,
              ),
            ],
          ),
        ),
      ),
    );
    final brackets = find.byKey(const ValueKey('orbit-body-hover'));
    final center = tester.getCenter(find.byType(BodyGlyph));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    expect(brackets, findsNothing);
    await mouse.moveTo(center);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getCenter(brackets), offsetMoreOrLessEquals(center));
    final frame = tester.getRect(brackets);
    expect(frame.width, closeTo(frame.height, .01));
    final size = tester.getRect(find.byType(BodyGlyph)).width;
    final radius = BodyGlyph.discRadius(BodyKind.planet, size);
    final stroke = _bracketStroke(tester, brackets);
    final arc =
        tester.getRect(find.byType(BodyGlyph)).width /
        tester.getSize(find.byType(BodyGlyph)).width;
    final outer = radius + arc * (1 + math.min(2.0, (radius / arc + 1) * .095));
    expect(frame.width / 2 - outer, closeTo(2 * stroke, .01));
    final labelTop = _labelInkTop(tester, find.text('1')).dy;
    expect(labelTop - frame.bottom, closeTo(stroke, .01));
    final outline = find.byWidgetPredicate(
      (w) =>
          w is RichText &&
          w.text.style?.foreground?.style == PaintingStyle.stroke,
    );
    expect(outline, findsNothing);
    expect(find.byKey(const ValueKey('orbit-body-details')), findsNothing);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(brackets, findsNothing);
    await mouse.removePointer();
  });

  testWidgets('belt brackets and labels use the same stroke gap as planets', (
    tester,
  ) async {
    const star = SystemBody(
      id: 0,
      name: 'Colonia',
      kind: BodyKind.star,
      rings: [BodyRing(name: 'Colonia A Belt', isBelt: true)],
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: SystemBodiesPanel(
          map: SystemMap(name: 'Colonia', bodies: [star]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final belt = tester.getRect(find.byType(BeltGlyph));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: belt.center);
    addTearDown(mouse.removePointer);
    await tester.pump();
    final brackets = find.byKey(const ValueKey('orbit-body-hover'));
    final frame = tester.getRect(brackets);
    final stroke = _bracketStroke(tester, brackets);
    expect(frame, rectMoreOrLessEquals(belt.inflate(stroke), epsilon: .01));
    final labelTop = _labelInkTop(tester, find.text('A Belt')).dy;
    expect(labelTop - frame.bottom, closeTo(stroke, .01));
  });

  testWidgets('Nav/System opens scrollable body details over the map', (
    tester,
  ) async {
    // Keep the star reachable beside the open planet card when switching bodies.
    await tester.binding.setSurfaceSize(const Size(1100, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final arrival = {...starScan, 'WasDiscovered': false, 'WasMapped': false};
    final scan = {
      ...planetScan,
      'PlanetClass': 'High metal content body',
      'Landable': true,
      'AtmosphereType': 'Oxygen',
      'SurfaceTemperature': 180.0,
    };
    final planet = SystemBody.fromScan(scan)!;
    const geologyEntry = {
      'event': 'CodexEntry',
      'BodyID': 1,
      'EntryID': 1400108,
      'Name_Localised': 'Water Fumarole',
    };
    final tracker = SurveyTracker()
      ..apply(jump)
      ..apply(arrival)
      ..apply(scan)
      ..apply({
        'event': 'FSSBodySignals',
        'BodyID': 1,
        'Signals': [
          {'Type': r'$SAA_SignalType_Biological;', 'Count': 2},
          {'Type': r'$SAA_SignalType_Geological;', 'Count': 3},
        ],
      })
      ..apply({'event': 'CodexEntry', 'BodyID': 1, 'EntryID': 2320901})
      ..apply(geologyEntry);
    expect(tracker.apply(geologyEntry), isFalse);
    final survey = SystemSurvey.tryFromJson(
      jsonDecode(jsonEncode(tracker.survey.toJson())),
    );
    final map = SystemMap(
      name: 'Colonia',
      bodyCount: 32,
      edsm: EdsmStatus.ok,
      bodies: [SystemBody.fromScan(arrival)!, planet],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(map: map, survey: survey),
        ),
      ),
    );
    expect(
      tester.widget<SystemBodiesPanel>(find.byType(SystemBodiesPanel)).topLeft,
      isNull,
    );
    expect(
      tester.widget<SystemOrbits>(find.byType(SystemOrbits)).showSurveyProgress,
      isFalse,
    );
    expect(find.byType(ExpansionTile), findsNothing);

    // The centre of the entire tile, including the caption, can hit the ring.
    final planetIcon = find.descendant(
      of: find.byKey(const ValueKey('orbit-body-planet-1')),
      matching: find.byType(BodyGlyph),
    );
    final details = find.byKey(const ValueKey('orbit-body-details'));
    final viewport = tester.getRect(find.byType(SystemBodiesPanel));
    final planetRect = tester.getRect(planetIcon);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(planetRect.center);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(details, findsNothing);

    // The hover brackets now cover the glyph inside the same tap target.
    await tester.tapAt(planetRect.center);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    final panel = tester.getRect(details);
    expect(panel.topRight, viewport.topRight + const Offset(0, 10));
    expect(panel.bottomRight, viewport.bottomRight - const Offset(0, 10));
    expect(panel.left, greaterThan(viewport.left));
    final card = tester.widget<Material>(details);
    expect(card.color!.a, 1);
    final frame = card.shape! as Border;
    expect(frame.top.style, BorderStyle.solid);
    expect(frame.left, frame.top);
    expect(frame.bottom, frame.top);
    expect(frame.right, BorderSide.none);
    expect(tester.getRect(planetIcon), planetRect);
    expect(find.text('Colonia 1'), findsOneWidget);
    expect(find.text('High metal content world'), findsOneWidget);
    expect(find.text('Gravity'), findsOneWidget);
    expect(find.text('Iron'), findsOneWidget);
    expect(find.text('ATMOSPHERIC COMPOSITION'), findsOneWidget);
    expect(find.text('Carbon Dioxide'), findsOneWidget);
    expect(find.text('Scan value'), findsNothing);
    expect(find.text('Scan + efficient mapping'), findsNothing);
    expect(find.text('Formula by MattG'), findsNothing);
    expect(find.text('BIOLOGICAL SIGNALS'), findsOneWidget);
    expect(find.text('Possible species'), findsNothing);
    expect(find.text('Stratum Tectonicas · 19,010,800 CR'), findsNothing);
    expect(find.text('Bacterium Volu - Lime'), findsOneWidget);
    expect(find.text('1 of 2 logged in Codex'), findsOneWidget);
    expect(find.text('0/3 samples'), findsOneWidget);
    expect(find.text('GEOLOGICAL SIGNALS'), findsOneWidget);
    expect(find.text('Detected signals'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Volcanism'), findsOneWidget);
    expect(find.text('Major Silicate Vapour Geysers'), findsOneWidget);
    expect(find.text('Water Fumarole'), findsOneWidget);

    final title = tester.getRect(find.text('Colonia 1'));
    final close = tester.getRect(find.byTooltip('Close'));
    await mouse.moveTo(panel.center);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: panel.center,
        scrollDelta: const Offset(0, 500),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pumpAndSettle();
    final scroller = find.descendant(
      of: details,
      matching: find.byType(Scrollable),
    );
    expect(
      tester.state<ScrollableState>(scroller).position.pixels,
      greaterThan(0),
    );
    expect(tester.getRect(find.text('Colonia 1')), title);
    expect(tester.getRect(find.byTooltip('Close')), close);
    expect(tester.getRect(planetIcon), planetRect);
    await mouse.removePointer();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(details, findsOneWidget);
    await tester.tapAt(viewport.centerLeft + const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    expect(tester.getRect(planetIcon), planetRect);

    await _tapBody(tester, find.byKey(const ValueKey('orbit-body-star-0')));
    expect(find.textContaining('First discovered by you'), findsNothing);
    expect(find.textContaining('First to map'), findsNothing);
    expect(find.text('Scan + efficient mapping'), findsNothing);
    expect(find.text('Absolute magnitude'), findsOneWidget);
    expect(find.text('2.45'), findsOneWidget);
    expect(find.text('BIOLOGICAL SIGNALS'), findsNothing);
    expect(find.text('GEOLOGICAL SIGNALS'), findsNothing);

    // The Explore Activity can also show the unconfirmed habitat matches
    // for the very same observations.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemBodiesPanel(
            map: map,
            surveyBodies: survey.bodies,
            showSurveyProgress: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tapBody(tester, planetIcon);
    final firstDiscovery = estimateScanValue(planet, firstDiscovered: true)!;
    expect(find.text('≈ ${formatCredits(firstDiscovery)}'), findsOneWidget);
    expect(find.text('Scan value'), findsOneWidget);
    expect(find.text('Scan + efficient mapping'), findsOneWidget);
    expect(find.text('Possible species'), findsOneWidget);
    expect(find.text('Stratum Tectonicas · 19,010,800 CR'), findsOneWidget);
    expect(find.text('Bacterium Volu - Lime'), findsOneWidget);
    await _tapBody(tester, find.byKey(const ValueKey('orbit-body-star-0')));
    expect(find.text('Arrival star · First discovered by you'), findsOneWidget);
  });

  testWidgets('tapping a body opens its details on narrow screens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            map: SystemMap(
              name: 'Colonia',
              bodies: [
                SystemBody.fromScan({
                  ...planetScan,
                  'AtmosphereType': 'CarbonDioxideRich',
                  'AtmosphereComposition': [
                    {'Name': 'SulphurDioxide', 'Percent': 0.7},
                    {'Name': 'CarbonDioxide', 'Percent': 99.3},
                  ],
                })!,
              ],
            ),
          ),
        ),
      ),
    );
    final details = find.byKey(const ValueKey('orbit-body-details'));
    await _tapBody(tester, find.byKey(const ValueKey('orbit-body-planet-1')));
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getRect(details), const Rect.fromLTRB(0, 10, 360, 390));
    expect(find.text('Colonia 1'), findsOneWidget);
    expect(find.text('Carbon Dioxide Rich'), findsOneWidget);
    expect(find.text('Major Silicate Vapour Geysers'), findsOneWidget);
    for (final (label, amount) in [
      ('Carbon Dioxide', '99.3%'),
      ('Sulphur Dioxide', '0.7%'),
    ]) {
      expect(
        tester.getTopLeft(find.text(label)).dy,
        tester.getTopLeft(find.text(amount)).dy,
      );
    }
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
