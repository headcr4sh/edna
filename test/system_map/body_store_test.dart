import 'dart:convert';

import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;
import 'package:edna/system_map/body_store.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, databaseFactoryFfi, inMemoryDatabasePath, sqfliteFfiInit;

void main() {
  late Database db;
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('PRAGMA foreign_keys = ON');
    await BodyStore.create(db);
  });
  tearDown(() => db.close());

  Future<void> add(
    List<Map<String, dynamic>> events, {
    int address = 42,
  }) async {
    final batch = db.batch();
    final bodies = BodyStore(batch.execute);
    for (final event in events) {
      bodies.add(address, event);
    }
    bodies.flush();
    await batch.commit(noResult: true);
  }

  test('large batches keep inferred parents in scan order', () async {
    const first = '2026-12-13T23:15:01Z';
    const later = '2026-12-13T23:16:02Z';
    await add([
      for (var id = 1; id <= 180; id++)
        {
          'timestamp': id == 1 || id == 81 ? first : later,
          'event': 'Scan',
          'BodyID': id,
          'Parents': [
            {'Planet': id == 82 ? 81 : 0},
            {'Star': 200},
          ],
        },
      {'event': 'Scan', 'BodyID': 200, 'StarType': 'M'},
    ]);
    final star = (await db.query('body', where: 'body_id = 200')).single;
    expect(
      star['updated_at'],
      DateTime.parse(first).millisecondsSinceEpoch ~/ 1000,
    );
    expect(star['star_type'], 'M');
    final planet = (await db.query('body', where: 'body_id = 81')).single;
    expect(planet['updated_at'], star['updated_at']);
  });

  test(
    'stored stars and planets use the live scan units without personal progress',
    () async {
      const star = {
        'event': 'Scan',
        'BodyID': 0,
        'BodyName': 'Test',
        'StarType': 'M',
        'Subclass': 3,
        'Luminosity': 'V',
        'DistanceFromArrivalLS': 0,
        'Radius': 695700000,
        'StellarMass': 0.9,
        'Age_MY': 3400,
        'AbsoluteMagnitude': 4.1,
        'AxialTilt': 0.12,
        'RotationPeriod': 260000,
        'SurfaceTemperature': 4500,
      };
      const planet = {
        'event': 'Scan',
        'BodyID': 1,
        'BodyName': 'Test 1',
        'PlanetClass': 'Rocky body',
        'DistanceFromArrivalLS': 500,
        'Parents': [
          {'Star': 0},
        ],
        'MassEM': 1.2,
        'Radius': 5100000,
        'SurfaceGravity': 9.80665,
        'SurfacePressure': 101325,
        'Landable': true,
        'TidalLock': false,
        'Atmosphere': 'carbon dioxide atmosphere',
        'AtmosphereType': 'CarbonDioxide',
        'Volcanism': '',
        'ReserveLevel': 'PristineResources',
        'TerraformState': 'Terraformable',
        'SurfaceTemperature': 221,
        'SemiMajorAxis': 149597870700,
        'OrbitalPeriod': 86400,
        'Eccentricity': 0.12,
        'OrbitalInclination': 12,
        'Periapsis': -64,
        'AscendingNode': 24,
        'MeanAnomaly': 0,
        'timestamp': '2026-12-13T23:15:01Z',
        'AtmosphereComposition': [
          {'Name': 'CarbonDioxide', 'Percent': 100},
        ],
        'Composition': {'Rock': 0.8, 'Metal': 0.2},
        'Materials': [
          {'Name': 'iron', 'Percent': 15},
        ],
      };
      await add([
        star,
        {
          ...planet,
          'WasDiscovered': false,
          'WasMapped': true,
          'ScanType': 'Detailed',
        },
      ]);
      final rows = await db.query('body', where: 'body_id = 1');
      expect(rows.single['radius'], 5100000);
      expect(rows.single['surface_pressure'], 101325);
      expect(rows.single['orbital_period'], 86400);
      expect(rows.single['atmosphere_type'], 'CarbonDioxide');
      expect(rows.single['last_scan_type'], 'Detailed');
      final bodies = await BodyStore.read(db, 42);
      expect(bodies.map((b) => b.toJson()), [
        for (final event in [star, planet])
          SystemBody.fromScan(event, scannedByPlayer: false)!.toJson(),
      ]);
      expect(bodies.last.scannedByPlayer, isFalse);
      expect(bodies.last.wasMapped, isNull);
      expect(bodies.last.wasDiscovered, isNull);
    },
  );

  test(
    'beacon measurements retain their source across organic sampling',
    () async {
      await add([
        {
          'event': 'Scan',
          'BodyID': 1,
          'BodyName': 'Test 1',
          'PlanetClass': 'Rocky body',
          'ScanType': 'NavBeaconDetail',
        },
        {'event': 'ScanOrganic', 'Body': 1, 'ScanType': 'Log'},
        {'event': 'Scan', 'BodyID': 1, 'ScanType': null},
      ]);
      expect(
        (await db.query('body')).single['last_scan_type'],
        'NavBeaconDetail',
      );
      expect((await BodyStore.read(db, 42)).single.scannedByPlayer, isFalse);
    },
  );

  test(
    'a partial scan preserves fields, named components and the anomaly epoch',
    () async {
      const scan = {'event': 'Scan', 'BodyID': 12};
      await add([
        {
          ...scan,
          'BodyName': 'Test 3',
          'PlanetClass': 'Icy body',
          'Radius': 1700000,
          'Landable': true,
          'timestamp': '2026-12-14T01:00:00+01:00',
          'MeanAnomaly': 4,
          'Rings': [
            {
              'Name': 'Test 3 A Ring',
              'InnerRad': 3000,
              'MassMT': 50,
              'WasMapped': true,
            },
          ],
          'Composition': {'Ice': 0.2},
          'Materials': {'iron': 10},
        },
        {
          ...scan,
          'BodyName': null,
          'PlanetClass': null,
          'Radius': null,
          'Landable': false,
          'timestamp': '2026-12-14T02:00:00Z',
          'Rings': [
            {'Name': 'Test 3 A Ring', 'InnerRad': null, 'OuterRad': 5000},
          ],
          'Composition': {'Ice': null, 'Rock': 0.8},
          'Materials': [
            {'Name': 'zinc', 'Percent': 25},
          ],
        },
        {...scan, 'timestamp': '?', 'MeanAnomaly': 9, 'Rings': []},
      ]);
      final body = (await BodyStore.read(db, 42)).single;
      expect(body.radiusKm, 1700);
      expect(body.landable, isFalse);
      expect(body.meanAnomaly, 4);
      expect(body.anomalyEpoch, DateTime.utc(2026, 12, 14));
      expect(body.solidComposition, {'Ice': 20, 'Rock': 80});
      expect(body.materials, {'iron': 10, 'zinc': 25});
      expect(body.rings.single.innerRadiusKm, 3);
      expect(body.rings.single.outerRadiusKm, 5);
      expect(body.rings.single.massMt, 50);
      expect(body.rings.single.mapped, isNull);
      expect((await db.query('body_ring')).single.values.skip(2), [
        'Test 3 A Ring',
        null,
        50,
        3000,
        5000,
      ]);
      await add([
        {...scan, 'MeanAnomaly': 0, 'timestamp': '2026-12-14T03:00:00Z'},
      ]);
      final newer = (await BodyStore.read(db, 42)).single;
      expect(newer.meanAnomaly, 0);
      expect(newer.anomalyEpoch, DateTime.utc(2026, 12, 14, 3));
    },
  );

  test(
    'a scan places nested barycentres before or after their own scans',
    () async {
      const barycentre = {
        'event': 'ScanBaryCentre',
        'BodyID': 1,
        'OrbitalPeriod': 172800,
        'SemiMajorAxis': 149597870700,
        'MeanAnomaly': 12,
        'timestamp': '2026-12-14T00:00:00Z',
      };
      const moon = {
        'event': 'Scan',
        'BodyID': 4,
        'BodyName': 'Test A 1 a',
        'PlanetClass': 'Icy body',
        'Parents': [
          {'Planet': 3},
          {'Star': 2},
          {'Null': 1},
          {'Null': 0},
        ],
      };
      await add([barycentre, moon]);
      await add([moon, barycentre], address: 43);
      for (final address in [42, 43]) {
        final bodies = await BodyStore.read(db, address);
        expect(bodies.where((b) => b.countsForDiscovery).single.id, 4);
        expect(bodies.last.parents.map((p) => p.toJson()), moon['Parents']);
        final binary = bodies.singleWhere((b) => b.id == 1);
        expect(binary.kind, BodyKind.barycentre);
        expect(binary.orbitalPeriodDays, 2);
        expect(binary.semiMajorAxisAu, 1);
        expect(binary.parents.single.id, 0);
        expect(binary.scannedByPlayer, isFalse);
      }
    },
  );

  test(
    'live, stored and remote maps keep clusters on their measured belt',
    () async {
      const star = {
        'event': 'Scan',
        'BodyName': 'Test C',
        'BodyID': 4,
        'StarType': 'M',
        'Rings': [
          {
            'Name': 'Test C A Belt',
            'RingClass': 'eRingClass_MetalRich',
            'InnerRad': 578020000,
            'OuterRad': 1740100000,
          },
        ],
      };
      Map<String, dynamic> cluster(int number, [double? distance]) => {
        'event': 'Scan',
        'BodyID': 10 + number,
        'BodyName': 'Test C A Belt Cluster $number',
        'DistanceFromArrivalLS': ?distance,
        'Parents': [
          {'Ring': 10},
          {'Star': 4},
          {'Null': 0},
        ],
      };
      final tracker = SystemTracker();
      bool scan(Map<String, dynamic> event) => tracker.apply(
        PlayerJournalEventRecord.fromJson({
          'timestamp': '2026-12-16T22:22:44Z',
          'StarSystem': 'Test',
          'SystemAddress': 42,
          ...event,
        }),
      );
      scan({'event': 'Location'});
      scan(cluster(10, 124));
      final edsm = SystemBody.fromEdsm({
        'name': 'Test C',
        'bodyId': 4,
        'type': 'Star',
        'belts': [
          {'name': 'A Belt', 'type': 'Metal Rich'},
        ],
      })!;
      BodyRing beltOf(SystemMap map) =>
          map.bodies.singleWhere((b) => b.id == 4).rings.single;
      final preview = tracker.toMap(edsmBodies: [edsm])!;
      expect(beltOf(preview).clusters.single.number, 10);
      scan(star);
      expect(scan(cluster(2, 123)), isTrue);
      scan(cluster(2));
      final live = tracker.toMap(edsmBodies: [edsm])!;
      expect(live.knownBodies, 1);
      final belt = beltOf(live);
      expect(belt.isBelt, isTrue);
      expect(belt.hasDimensions, isTrue);
      expect(belt.innerRadiusKm, 578020);
      expect(belt.outerRadiusKm, 1740100);
      expect(belt.clusters.map((c) => c.number), [2, 10]);
      expect(belt.clusters.first.distanceLs, 123);
      await add([star, cluster(10, 124), cluster(2, 123), cluster(2)]);
      final stored = SystemMap(
        name: 'Test',
        bodies: await BodyStore.read(db, 42),
      );
      expect(stored.knownBodies, 1);
      expect(beltOf(stored).toJson(), belt.toJson());
      final packet = jsonDecode(jsonEncode(tracker.toMap(stored: stored)));
      final remote = SystemMap.tryFromJson(packet)!;
      expect(beltOf(remote).toJson(), belt.toJson());
      scan({'event': 'Location', 'SystemAddress': 43, 'StarSystem': 'Next'});
      scan({...star, 'SystemAddress': 43, 'StarSystem': 'Next'});
      expect(tracker.toMap()!.bodies.single.rings.single.clusters, isEmpty);
    },
  );

  test('a cluster orbiting a binary stays with its barycentre', () async {
    await add([
      {'event': 'Scan', 'BodyID': 1, 'BodyName': 'Test A', 'StarType': 'M'},
      {
        'event': 'Scan',
        'BodyName': 'Test AB A Belt Cluster 1',
        'BodyID': 5,
        'Parents': [
          {'Ring': 4},
          {'Null': 0},
        ],
      },
    ]);
    final bodies = await BodyStore.read(db, 42);
    expect(bodies.singleWhere((b) => b.kind == BodyKind.star).rings, isEmpty);
    final belt = bodies
        .singleWhere((b) => b.kind == BodyKind.barycentre)
        .rings
        .single;
    expect(belt.name, 'Test AB A Belt');
    expect(belt.hasDimensions, isFalse);
    expect(belt.clusters.single.id, 5);
  });

  test(
    'signal stubs, rings and clusters never appear as extra discoveries',
    () async {
      await add([
        {'event': 'FSSBodySignals', 'BodyID': 1, 'BodyName': 'Test 1'},
        {'event': 'SAASignalsFound', 'BodyID': 2, 'BodyName': 'Test 1 A Ring'},
        {'event': 'SAAScanComplete', 'BodyID': 3, 'BodyName': 'Test 3'},
        {'event': 'ScanOrganic', 'Body': 4},
        {'event': 'CodexEntry', 'BodyID': 5},
        {'event': 'Scan', 'BodyID': 6, 'BodyName': 'Test A Belt Cluster 1'},
        {'event': 'FSSSignalDiscovered', 'BodyID': 7},
        {'event': 'CodexEntry'},
        {'event': 'Scan', 'BodyName': 'Legacy'},
      ]);
      expect(await BodyStore.read(db, 42), isEmpty);
      expect((await db.query('body')).map((r) => r['body_id']), [
        1,
        2,
        3,
        4,
        5,
        6,
      ]);
      await add([
        {'event': 'Scan', 'BodyID': 1, 'PlanetClass': 'Class I gas giant'},
        {'event': 'SAAScanComplete', 'BodyID': 1},
      ]);
      final body = (await BodyStore.read(db, 42)).single;
      expect(body.name, 'Test 1');
      expect(body.rings.single.name, 'Test 1 A Ring');
      expect(body.rings.single.mapped, isNull);
    },
  );
}
