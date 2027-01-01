import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/system_map/body_store.dart';
import 'package:edna/system_map/scan_progress_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, databaseFactoryFfi, inMemoryDatabasePath, sqfliteFfiInit;

const _address = 11675733992825;
const _world = {'BodyID': 18, 'BodyName': 'Synuefe HE-G b44-5 B 2'};
const _scan = {
  'event': 'Scan',
  ..._world,
  'PlanetClass': 'Rocky body',
  'ScanType': 'Detailed',
  'WasDiscovered': false,
  'WasMapped': false,
  'WasFootfalled': false,
};
const _genus = r'$Codex_Ent_Brancae_Name;';
const _roseum = r'$Codex_Ent_Seed_Name;';
const _gypseeum = r'$Codex_Ent_SeedABCD_01_Name;';

void main() {
  late Database db;
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('PRAGMA foreign_keys = ON');
    await db.execute('CREATE TABLE commander (fid TEXT NOT NULL PRIMARY KEY)');
    await db.execute("INSERT INTO commander VALUES ('F1'), ('F2')");
    await BodyStore.create(db);
    await ScanProgressStore.create(db);
  });
  tearDown(() => db.close());

  Future<void> write(
    final String? commander,
    final List<Map<String, dynamic>> events,
  ) async {
    final batch = db.batch();
    final bodies = BodyStore(batch.execute);
    final observations = events
        .map(
          (fields) => <String, dynamic>{
            'timestamp': '2026-12-10T12:00:00Z',
            'SystemAddress': _address,
            ...fields,
          },
        )
        .toList();
    for (final event in observations) {
      bodies.add(_address, event);
    }
    bodies.flush();
    final progress = ScanProgressStore(batch.execute);
    for (final event in observations) {
      progress.add(_address, commander, event);
    }
    progress.flush();
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> read(final String? commander) =>
      ScanProgressStore.read(db, _address, commander);

  Future<SystemSurvey> survey(final String? commander) async {
    final tracker = SurveyTracker();
    tracker.restore('Synuefe HE-G b44-5', _address, (
      reserveLevel: null,
      stations: [],
      bodies: await BodyStore.read(db, _address),
      progress: await read(commander),
    ));
    return tracker.survey;
  }

  test(
    'honk, completion and scan type are personal, beacon data gives no credit',
    () async {
      await write('F1', [
        {'event': 'DiscoveryScan', 'Bodies': 1},
        {'event': 'NavBeaconScan', 'NumBodies': 20},
        {..._scan, 'ScanType': 'NavBeaconDetail'},
        {..._scan, 'ScanType': 'NavBeacon'},
        {..._scan, 'BodyID': -1},
        {'event': 'FSSSignalDiscovered', 'SignalName': 'Station'},
      ]);
      expect(await read('F1'), isEmpty);
      final system = (await db.query('commander_system')).single;
      expect(system['beacon_bodies'], 20);
      expect(system['discovery_bodies'], 1);
      await write('F1', [
        {
          'event': 'FSSDiscoveryScan',
          'BodyCount': 20,
          'NonBodyCount': 4,
          'Progress': .99,
        },
        _scan,
      ]);
      final before = await survey('F1');
      expect(before.honked, isTrue);
      expect(before.nonBodyCount, isNull);
      expect(before.allFound, isFalse);
      expect(before.bodies.single.scanned, isTrue);
      expect(before.bodies.single.mapped, isFalse);
      await write('F1', [
        {'event': 'FSSAllBodiesFound', 'Count': 20},
        {'event': 'FSSDiscoveryScan', 'NonBodyCount': null},
      ]);
      final after = await survey('F1');
      expect(after.bodyCount, 20);
      expect(after.nonBodyCount, isNull);
      expect(after.allFound, isTrue);
      expect(await read('F2'), isEmpty);
      expect((await survey('F2')).bodies.single.scanned, isFalse);
      expect(await read(null), isEmpty);
      await write('F2', [
        {'event': 'FSSDiscoveryScan', 'Progress': 1},
      ]);
      expect((await survey('F2')).allFound, isTrue);
    },
  );

  test(
    'a commander recovers scanned belt clusters without extra bodies',
    () async {
      const cluster = {
        'event': 'Scan',
        'ScanType': 'AutoScan',
        'BodyName': 'Synuefe HE-G b44-5 A Belt Cluster 1',
        'BodyID': 3,
      };
      await write('F1', [
        {'event': 'FSSDiscoveryScan', 'BodyCount': 1, 'NonBodyCount': 3},
        cluster,
        cluster,
        {...cluster, 'BodyID': 4, 'ScanType': 'NavBeaconDetail'},
      ]);
      final restored = await survey('F1');
      expect(restored.signalsFound, 1);
      expect(restored.nonBodyCount, isNull);
      expect(restored.bodies, isEmpty);
      expect((await survey('F2')).signalsFound, 0);
    },
  );

  test(
    'a later scan keeps mapping efficiency and original discovery flags',
    () async {
      const mapped = {
        'event': 'SAAScanComplete',
        ..._world,
        'ProbesUsed': 5,
        'EfficiencyTarget': 4,
      };
      await write('F1', [
        _scan,
        mapped,
        mapped,
        {...mapped, 'ProbesUsed': null, 'EfficiencyTarget': null},
        {
          ..._scan,
          'ScanType': 'AutoScan',
          'WasMapped': true,
          'WasDiscovered': true,
          'WasFootfalled': null,
        },
      ]);
      final row = (await read('F1')).single;
      expect(row['Detailed'], isTrue);
      expect(row['Mapped'], isTrue);
      expect(row['WasMapped'], isFalse);
      expect(row['WasDiscovered'], isFalse);
      expect(row['WasFootfalled'], isFalse);
      expect(row['ProbesUsed'], 5);
      expect(row['EfficiencyTarget'], 4);
      final body = (await survey('F1')).bodies.single;
      expect(body.mapped, isTrue);
      expect(body.mappingEfficient, isFalse);
      expect(body.wasMapped, isFalse);
      expect((await survey('F2')).bodies.single.mapped, isFalse);
    },
  );

  test('a mapped ring remains distinct from its parent', () async {
    await write('F1', [
      _scan,
      {
        'event': 'SAASignalsFound',
        'BodyID': 19,
        'BodyName': 'Synuefe HE-G b44-5 B 2 A Ring',
      },
    ]);
    final rows = await read('F1');
    expect(rows.map((r) => r['Mapped']), [false, true]);
    final tracker = SurveyTracker();
    final map = tracker.restore('Synuefe HE-G b44-5', _address, (
      reserveLevel: null,
      stations: [],
      bodies: await BodyStore.read(db, _address),
      progress: rows,
    ));
    expect(map.bodies.single.rings.single.mapped, isTrue);
    expect(tracker.survey.bodies.single.mapped, isFalse);
  });

  test(
    'FSS and DSS counts and geological observations survive partial updates',
    () async {
      const human = r'$SAA_SignalType_Human;';
      const geo = r'$SAA_SignalType_Geological;';
      await write(null, [
        {
          'event': 'FSSBodySignals',
          ..._world,
          'Signals': [
            {'Type': human, 'Type_Localised': 'Human', 'Count': 2},
            {'Type': geo, 'Count': 3},
          ],
        },
        {
          'event': 'SAASignalsFound',
          ..._world,
          'Signals': [
            {'Type': human, 'Type_Localised': null, 'Count': 2},
            {'Type': geo, 'Count': null},
          ],
        },
        {'event': 'CodexEntry', 'BodyID': 18, 'EntryID': 1400108},
      ]);
      final body = (await survey('F2')).bodies.single;
      expect(body.geo, 3);
      expect(body.surfaceSignals.single.name, 'Human');
      expect(body.surfaceSignals.single.count, 2);
      expect(body.geologicalFeatures.values, ['Water Fumarole']);
      expect(body.mapped, isFalse);
    },
  );

  test(
    'confirmed species are shared, analysis and Codex credit remain personal',
    () async {
      const events = [
        {
          'event': 'SAASignalsFound',
          ..._world,
          'Signals': [
            {'Type': r'$SAA_SignalType_Biological;', 'Count': 2},
          ],
          'Genuses': [
            {'Genus': _genus, 'Genus_Localised': 'Brain Trees'},
          ],
        },
        {
          'event': 'CodexEntry',
          'BodyID': 18,
          'EntryID': 2100201,
          'Name': _roseum,
        },
        {
          'event': 'ScanOrganic',
          'Body': 18,
          'Genus': _genus,
          'Species': _roseum,
          'Variant': _roseum,
          'Variant_Localised': 'Roseum Brain Tree',
          'ScanType': 'Analyse',
        },
        {
          'event': 'ScanOrganic',
          'Body': 18,
          'Genus': _genus,
          'Species': _gypseeum,
          'Variant': _gypseeum,
          'ScanType': 'Sample',
          'WasLogged': true,
        },
      ];
      await write('F1', events);
      await write('F1', events);
      await write('F1', [
        {
          'event': 'ScanOrganic',
          'Body': 18,
          'Variant': _gypseeum,
          'ScanType': 'Log',
          'WasLogged': null,
        },
      ]);
      await write('F2', [
        {
          'event': 'ScanOrganic',
          'Body': 18,
          'Genus': _genus,
          'Species': _roseum,
          'Variant': _roseum,
          'Variant_Localised': null,
          'ScanType': 'Log',
        },
      ]);
      final restored = await read('F1');
      final logged = restored.singleWhere((e) => e['Variant'] == _gypseeum);
      expect(logged['WasLogged'], isTrue);
      expect(logged['Species'], _gypseeum);
      expect(logged['Genus'], _genus);
      expect(
        restored.singleWhere((e) => e['event'] == 'CodexEntry')['EntryID'],
        2100201,
      );
      final first = (await survey('F1')).bodies.single;
      expect(first.bio, 2);
      expect(first.genuses, hasLength(2));
      expect(first.genuses.where((g) => g.done).single.symbol, _roseum);
      expect(first.genuses.every((g) => g.codexScanned), isTrue);
      expect(
        first.genuses.singleWhere((g) => g.symbol == _gypseeum).samples,
        0,
      );
      final other = (await survey('F2')).bodies.single;
      expect(
        other.genuses.map((g) => g.symbol),
        unorderedEquals([_roseum, _gypseeum]),
      );
      expect(
        other.genuses.every((g) => !g.codexScanned && g.samples == 0),
        isTrue,
      );
      expect(
        (await read('F2')).where((e) => e['event'] == 'CodexEntry'),
        isEmpty,
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );
}
