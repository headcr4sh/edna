import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File, FileMode, Platform, Process;

import 'package:edna/carrier/fleet_carrier_store.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/colonisation/construction_store.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/galaxy_map/journal_importer.dart';
import 'package:edna/galaxy_map/system_address.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/mining/edtools_res.dart' show ResKind;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/system_map/station_store.dart' show StationStore;
import 'package:edna/system_map/system_station.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'live_journal.dart';

class _CountingReader extends Fake implements DatabaseExecutor {
  _CountingReader(this.db);
  final Database db;
  int queries = 0;
  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    queries++;
    return db.rawQuery(sql, arguments);
  }
}

const _kuang = 2869708727649;
const _other = 1000000000;

String _line(final String time, final String event, final String fields) =>
    '{"timestamp":"2026-12-01T$time","event":"$event"$fields}\n';

String _commander(final String time) =>
    _line(time, 'Commander', ',"FID":"F1","Name":"Cmdr F1"');

String _jump(final String time, {final String event = 'FSDJump'}) => _line(
  time,
  event,
  ',"StarSystem":"Kuang","SystemAddress":$_kuang,'
  '"StarPos":[55.0625,-93.625,90.5]',
);

String _signal(final String time, final int scenario) => _line(
  time,
  'FSSSignalDiscovered',
  ',"SystemAddress":$_kuang,'
      '"SignalName":"\$MULTIPLAYER_SCENARIO${scenario}_TITLE;"',
);

String _drop(final String time) => _line(
  time,
  'SupercruiseDestinationDrop',
  r',"Type":"$MULTIPLAYER_SCENARIO79_TITLE;","Threat":2',
);

String _exit(final String time) => _line(
  time,
  'SupercruiseExit',
  ',"StarSystem":"Kuang","SystemAddress":$_kuang,'
      '"Body":"Kuang 4 A Ring","BodyID":12,"BodyType":"PlanetaryRing"',
);

String _crew(final String time, {required final bool join}) => join
    ? _line(time, 'JoinACrew', ',"Captain":"Someone","Telepresence":true')
    : _line(time, 'QuitACrew', ',"Captain":"Someone","Telepresence":true');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ConstructionMaterials.load);
  late Directory dir;
  late Directory journal;
  late VisitedSystems visited;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_importer');
    journal = Directory('${dir.path}/journal')..createSync();
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
  });
  tearDown(() async {
    await visited.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> restoreSchema14(Database db) async {
    for (final table in const [
      'colony_blueprint',
      'planned_demolition',
      'planned_facility',
      'colony_slots',
      'system_details',
      'colony',
      'commander_colonisation',
      'commander_colonisation_transferred',
      'commander_colonisation_removed',
      'construction_site',
      'construction_resource',
      'construction_contribution',
      'station_details',
    ]) {
      await db.execute('DROP TABLE $table');
    }
    await db.setVersion(14);
  }

  /// Puts the construction sites and carriers of [db] back into the JSON of
  /// the versions before 27.
  Future<void> restoreSnapshots(Database db) async {
    final sites = await ConstructionStore.load(db);
    final carriers = await FleetCarrierStore.load(db);
    for (final (table, _) in [
      ...ConstructionStore.table.withKeys(),
      ...FleetCarrierStore.table.withKeys(),
    ]) {
      await db.execute('DROP TABLE ${table.name}');
    }
    await db.execute(
      'CREATE TABLE galaxy_colonisation '
      '(commander_id TEXT PRIMARY KEY, snapshot TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE construction_site(commander_id TEXT NOT NULL, '
      'market_id INTEGER NOT NULL, priority INTEGER NOT NULL, '
      'system_address INTEGER, name TEXT, completed INTEGER NOT NULL, '
      'primary_ship INTEGER NOT NULL, planned_type TEXT, subtype TEXT, '
      'layout TEXT, parent_id INTEGER, depot TEXT NOT NULL, '
      'PRIMARY KEY(commander_id, market_id)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE TABLE fleet_carrier '
      '(commander_id TEXT PRIMARY KEY, journal TEXT NOT NULL)',
    );
    for (final MapEntry(key: id, value: tracker) in sites.entries) {
      await db.insert('galaxy_colonisation', {
        'commander_id': id,
        'snapshot': jsonEncode(tracker.snapshot()..remove('depots')),
      });
      for (final (i, site) in tracker.state.depots.indexed) {
        await db.insert('construction_site', {
          'commander_id': id,
          'market_id': site.marketId,
          'priority': i,
          'system_address': site.systemAddress,
          'name': site.station,
          'completed': site.complete ? 1 : 0,
          'primary_ship': site.primaryPort ? 1 : 0,
          'planned_type': site.plan.type,
          'subtype': site.plan.subtype,
          'layout': site.plan.layout,
          'parent_id': site.plan.parentId,
          'depot': jsonEncode(site.toJson()),
        });
      }
    }
    for (final MapEntry(key: fid, value: carrier) in carriers.entries) {
      await db.insert('fleet_carrier', {
        'commander_id': fid,
        'journal': jsonEncode(carrier.toJson()),
      });
    }
  }

  File log(final String name) => File('${journal.path}/$name');
  const first = 'Journal.2026-12-01T100000.01.log';

  Future<Database> raw() => databaseFactoryFfi.openDatabase(
    '${dir.path}/galaxy.db',
    options: OpenDatabaseOptions(singleInstance: false),
  );

  /// The version of the importer which reached the position.
  Future<int?> readBy() async {
    final db = await raw();
    try {
      return (await db.rawQuery(
            'SELECT importer_version FROM journal_read',
          )).firstOrNull?['importer_version']
          as int?;
    } finally {
      await db.close();
    }
  }

  test(
    'repeated locker snapshots still replace transfers and advance time',
    () async {
      String locker(String at) =>
          '{ "timestamp":"2026-12-01T$at", "event":"ShipLocker", '
          '"Items":[{"Name":"sample","Count":8,"Name_Localised":"Échantillon"}] }\r\n';
      final file = log(first)
        ..writeAsStringSync(
          [
            _commander('10:00:00Z'),
            locker('10:00:01Z'),
            _line(
              '10:00:02Z',
              'TransferMicroResources',
              ',"Transfers":[{"Name":"sample","Count":3,"Category":"Item","Direction":"ToBackpack"}]',
            ),
            locker('10:00:03Z'),
            '{ "timestamp":"2026-12-01T10:00:04Z", "event":"Music", "MusicTrack":"Menu" }\n',
          ].join(),
        );
      await visited.importJournals(journal);
      final db = await raw();
      try {
        final item = (await db.query('commander_locker')).single;
        expect(item['count'], 8);
        expect(item['localised'], 'Échantillon');
        expect((await db.query('commander_backpack')).single['count'], 3);
        expect(
          (await db.query('player_state')).single['last_at'],
          DateTime.utc(2026, 12, 1, 10, 0, 3).millisecondsSinceEpoch,
        );
        expect(
          (await db.query('journal_read')).single['offset'],
          file.lengthSync(),
        );
      } finally {
        await db.close();
      }
    },
  );

  test(
    'v18 keeps its cursor and learns only newly reported carrier names',
    () async {
      String signal(String at, String label) => _line(
        at,
        'FSSSignalDiscovered',
        ',"SystemAddress":$_kuang,"SignalType":"FleetCarrier","SignalName":"$label"',
      );
      final file = log(first)
        ..writeAsStringSync(
          _commander('10:00:00Z') +
              _jump('10:01:00Z') +
              signal('10:02:00Z', 'BEFORE ABC-123'),
        );
      await visited.importJournals(journal);
      await visited.close();
      final old = await raw();
      final cursor = (await old.query('journal_read')).single;
      await old.execute('DROP TABLE carrier_name');
      await old.setVersion(18);
      await old.close();

      await visited.importJournals(journal);
      const ids = ['ABC-123', 'RZH-38L'];
      expect(await visited.carrierNames(ids), isEmpty);
      final upgraded = await raw();
      expect((await upgraded.query('journal_read')).single, cursor);
      await upgraded.close();
      file.writeAsStringSync(
        signal('10:03:00Z', 'BOTANY BAY RZH-38L') +
            signal('10:04:00Z', 'RZH-38L'),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      await visited.close();
      expect(await visited.carrierNames(ids), {
        'RZH-38L': 'BOTANY BAY RZH-38L',
      });
      expect((await visited.scans(_kuang, 'F1')).stations, isEmpty);
      for (final (at, label) in [
        ('10:05:00Z', 'NEW NAME RZH-38L'),
        ('10:01:00Z', 'OLDER NAME RZH-38L'),
        ('10:06:00Z', 'RZH-38L'),
      ]) {
        file.writeAsStringSync(signal(at, label), mode: FileMode.append);
        await visited.importJournals(journal);
        expect(await visited.carrierNames(ids), {
          'RZH-38L': 'NEW NAME RZH-38L',
        });
      }
    },
  );

  test(
    'v14 backfills system reserves before replay and handles missing scans',
    () async {
      String scan(int id, String? level) => _line(
        '10:00:02Z',
        'Scan',
        ',"SystemAddress":$_kuang,"BodyID":$id,"BodyName":"Kuang $id",'
            '"PlanetClass":"Icy body"'
            '${level == null ? '' : ',"ReserveLevel":"$level"'}',
      );
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _jump('10:00:01Z') +
            scan(1, 'PristineResources') +
            scan(2, null),
      );
      await visited.importJournals(journal);
      expect((await visited.scans(_kuang, null)).reserveLevel, 'Pristine');
      await visited.close();
      final old = await raw();
      await restoreSchema14(old);
      await old.close();

      expect((await visited.scans(_kuang, 'F2')).reserveLevel, 'Pristine');
      final upgraded = await raw();
      expect(await upgraded.query('journal_read'), isEmpty);
      await upgraded.close();
      await visited.importJournals(journal);
      expect(await visited.editSystemReserves(_kuang, 'Major'), isTrue);
      expect(await visited.editSystemReserves(_kuang, 'Invalid'), isFalse);
      await visited.close();
      log(first).writeAsStringSync(scan(3, null), mode: FileMode.append);
      await visited.importJournals(journal);
      expect((await visited.scans(_kuang, 'F1')).reserveLevel, 'Major');
      log(
        first,
      ).writeAsStringSync(scan(4, 'CommonResources'), mode: FileMode.append);
      await visited.importJournals(journal);
      expect((await visited.scans(_kuang, 'F1')).reserveLevel, 'Common');
      expect((await visited.scans(_other, null)).reserveLevel, isNull);
    },
  );

  Future<void> legacyStations(Database db) async {
    await db.execute('DROP TABLE station');
    await db.execute('''
      CREATE TABLE station (
        id INTEGER PRIMARY KEY, system_address INTEGER NOT NULL,
        name TEXT NOT NULL COLLATE NOCASE, market_id INTEGER,
        first_seen TEXT, last_seen TEXT, identified INTEGER, signal_type TEXT,
        UNIQUE(system_address, market_id))
    ''');
    await db.execute(
      'CREATE INDEX station_name ON station(system_address, name)',
    );
    await db.execute('''
      INSERT INTO station (id, system_address, name, market_id, identified, signal_type) VALUES
      (7, $_kuang, 'Port', 42, 1, NULL),
      (100, $_kuang, 'Ghost', NULL, 1, 'Installation'),
      (101, $_kuang, 'Site', NULL, NULL, NULL),
      (102, $_kuang, 'Unknown', 0, 1, NULL),
      (103, $_kuang, 'Unconfirmed drop', 47, NULL, NULL)
    ''');
  }

  test(
    'only matching signals from the same visit resolve SurfaceStation',
    () async {
      String signal(String name, int address) => _line(
        '10:00:02Z',
        'FSSSignalDiscovered',
        ',"SystemAddress":$address,"SignalName":"$name",'
            '"SignalType":"StationDodec","IsStation":true',
      );
      String location(String time, String name, int market) => _line(
        time,
        'Location',
        ',"StarSystem":"Kuang","SystemAddress":$_kuang,"Docked":true,'
            '"StationName":"$name","MarketID":$market,"StationType":"SurfaceStation"',
      );

      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            signal('Aurelian Grand', _kuang) +
            signal('Unconfirmed', _kuang) +
            signal('Elsewhere', _other) +
            location('10:00:02Z', 'Aurelian Grand', 42) +
            location('10:00:02Z', 'Elsewhere', 43) +
            _line('10:00:03Z', 'StartJump', ',"JumpType":"Hyperspace"') +
            location('10:00:03Z', 'Unconfirmed', 44) +
            location('10:00:04Z', 'Renamed', 42),
      );
      for (var pass = 0; pass < 2; pass++) {
        await visited.importJournals(journal);
        final stations = (await visited.scans(_kuang, null)).stations;
        expect(
          {for (final s in stations) s.name: s.resolvedType},
          {'Renamed': 'Dodec', 'Elsewhere': null, 'Unconfirmed': null},
        );
        expect(await visited.stationType(42), 'Dodec');
        expect(await visited.stationType(43), isNull);
        expect(await visited.stationType(99), isNull);
        visited.importerVersion++;
      }
    },
  );

  test('the signals of a visit are kept with the cursor', () async {
    final signal = _line(
      '10:00:02Z',
      'FSSSignalDiscovered',
      ',"SystemAddress":$_kuang,"SignalName":"Aurelian Grand",'
          '"SignalType":"StationDodec","IsStation":true',
    );
    final file = log(first)
      ..writeAsStringSync(_commander('10:00:00Z') + signal);
    await visited.importJournals(journal);
    await visited.close();
    // The type is not read from the journal again: it is not there any more.
    file.writeAsStringSync(
      _commander('10:00:00Z') +
          signal.replaceFirst('StationDodec', 'StationOther') +
          _line(
            '10:00:03Z',
            'Location',
            ',"StarSystem":"Kuang","SystemAddress":$_kuang,"Docked":true,'
                '"StationName":"Aurelian Grand","MarketID":42,'
                '"StationType":"SurfaceStation"',
          ),
    );
    final again = VisitedSystems(file: () => visited.databaseFile);
    addTearDown(again.close);
    await again.importJournals(journal);
    expect(await again.stationType(42), 'Dodec');
  });

  test('the signals of a visit an older version read are read once', () async {
    String visit(final String type) =>
        _commander('10:00:00Z') +
        _line(
          '10:00:02Z',
          'FSSSignalDiscovered',
          ',"SystemAddress":$_kuang,"SignalName":"Aurelian Grand",'
              '"SignalType":"$type","IsStation":true',
        );
    final file = log(first)..writeAsStringSync(visit('StationDodec'));
    await visited.importJournals(journal);
    await visited.close();
    var db = await raw();
    await db.execute('DROP TABLE station_hint');
    await db.execute('ALTER TABLE journal_read DROP COLUMN station_hints');
    // Of an unreleased version, and a context which is no JSON.
    await db.execute('ALTER TABLE journal_read ADD COLUMN station_types TEXT');
    await db.execute("UPDATE journal_read SET encounter_context = '{'");
    await db.setVersion(36);
    final cursor = (await db.query('journal_read')).single['offset'];
    await db.close();
    // There is nothing new to read.
    final next = VisitedSystems(file: () => visited.databaseFile);
    await next.importJournals(journal);
    await next.close();
    db = await raw();
    final row = (await db.query('journal_read')).single;
    expect(row['offset'], cursor);
    expect(row['station_hints'], 1);
    expect(row, isNot(contains('station_types')));
    expect(await db.query('station_hint'), [
      {'system_address': _kuang, 'name': 'Aurelian Grand', 'type': 'Dodec'},
    ]);
    await db.close();

    file.writeAsStringSync(
      visit('StationOther') +
          _line(
            '10:00:03Z',
            'Location',
            ',"StarSystem":"Kuang","SystemAddress":$_kuang,"Docked":true,'
                '"StationName":"Aurelian Grand","MarketID":42,'
                '"StationType":"SurfaceStation"',
          ),
    );
    final last = VisitedSystems(file: () => visited.databaseFile);
    addTearDown(last.close);
    await last.importJournals(journal);
    expect(await last.stationType(42), 'Dodec');
  });

  test(
    'v12 replays the journal and later observations supersede station edits',
    () async {
      final file = log(first)
        ..writeAsStringSync(
          _commander('10:00:00Z') +
              _jump('10:00:01Z') +
              _line(
                '10:00:02Z',
                'Docked',
                ',"StationName":"Port","MarketID":42,"StationType":"Orbis"',
              ),
        );
      await visited.importJournals(journal);
      await visited.close();
      final db = await raw();
      try {
        await db.execute('DROP TABLE station_edit');
        await db.execute(
          'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
        );
        await db.setVersion(12);
      } finally {
        await db.close();
      }
      await visited.openPath();
      expect(await readBy(), isNull);
      final changed = visited.scanChanges.first;
      expect(await visited.editStation(42, 'New name'), isTrue);
      expect(await changed, {_kuang});
      visited.importerVersion++;
      await visited.importJournals(journal);
      expect(
        (await visited.scans(_kuang, null)).stations.single.name,
        'New name',
      );
      expect(await visited.editStation(42, null), isTrue);
      visited.importerVersion++;
      await visited.importJournals(journal);
      expect((await visited.scans(_kuang, null)).stations, isEmpty);
      file.writeAsStringSync(
        _line(
          '10:00:05Z',
          'Docked',
          ',"StationName":"Reopened","MarketID":42,"StationType":"Orbis"',
        ).replaceFirst('2026-', '2099-'),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect(
        (await visited.scans(_kuang, null)).stations.single.name,
        'Reopened',
      );
    },
  );

  test(
    'the v11 upgrade rebuilds stations by market ID from the journal',
    () async {
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _jump('10:00:01Z') +
            _line(
              '10:00:02Z',
              'Docked',
              ',"StationName":"Port","MarketID":42,"StationType":"Orbis"',
            ),
      );
      await visited.importJournals(journal);
      await visited.close();
      final db = await raw();
      try {
        await legacyStations(db);
        await db.execute(
          'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
        );
        await db.setVersion(11);
      } finally {
        await db.close();
      }
      await visited.openPath();
      expect(await readBy(), isNull);
      await visited.importJournals(journal);
      final upgraded = await raw();
      try {
        expect(await upgraded.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        expect((await upgraded.query('station')).single['market_id'], 42);
        final columns = await upgraded.rawQuery('PRAGMA table_info(station)');
        expect(columns.where((c) => c['pk'] == 1).single['name'], 'market_id');
        expect(columns.map((c) => c['name']), isNot(contains('id')));
        expect(columns.map((c) => c['name']), isNot(contains('signal_type')));
        for (final invalid in [null, 0, -1, 'invalid']) {
          await expectLater(
            upgraded.insert('station', {
              'system_address': _kuang,
              'market_id': invalid,
              'name': 'Invalid',
            }),
            throwsA(isA<DatabaseException>()),
          );
        }
      } finally {
        await upgraded.close();
      }
    },
  );

  test('a station catalogue reads ordered lists in three queries', () async {
    await visited.openPath();
    final db = await raw();
    addTearDown(db.close);
    final batch = db.batch();
    for (var i = 1; i <= 30; i++) {
      batch.execute(
        'INSERT INTO station (market_id,system_address,name) VALUES (?,?,?)',
        [i, i == 30 ? _other : _kuang, 'Station $i'],
      );
      if (i.isEven) continue;
      for (final n in [1, 0]) {
        batch.execute('INSERT INTO station_service VALUES (?,?,?)', [
          i,
          n,
          'service $i.$n',
        ]);
        batch.execute('INSERT INTO station_economy VALUES (?,?,?,?,?)', [
          i,
          n,
          'key$n',
          'economy $i.$n',
          0.5,
        ]);
      }
    }
    await batch.commit(noResult: true);
    final reader = _CountingReader(db);
    final stations = await StationStore.read(reader, _kuang);
    expect(reader.queries, 3);
    expect(stations, hasLength(29));
    for (final station in stations) {
      final i = station.marketId;
      expect(
        station.services,
        i.isEven ? isEmpty : ['service $i.0', 'service $i.1'],
      );
      expect(
        station.economies.map((e) => e.name),
        i.isEven ? isEmpty : ['economy $i.0', 'economy $i.1'],
      );
    }
  });

  test('swapping station names and replaying keeps each market', () async {
    String port(String time, String name, int market, [String details = '']) =>
        _line(
          time,
          'Docked',
          ',"StationName":"$name","MarketID":$market$details',
        );
    final file = log(first)
      ..writeAsStringSync(
        _commander('10:00:00Z') +
            _jump('10:00:01Z') +
            port('10:00:02Z', 'Alpha', 42, ',"StationType":"Orbis"') +
            port('10:00:03Z', 'Beta', 43, ',"StationType":"Outpost"'),
      );
    await visited.importJournals(journal);
    final rows = (await visited.scans(_kuang, null)).stations;
    final alpha = rows.first;
    final beta = rows.last;
    file.writeAsStringSync(
      port('10:00:04Z', 'Beta', 42) +
          _line(
            '10:00:05Z',
            'FSSSignalDiscovered',
            ',"SignalName":"Beta","SignalType":"Installation","SystemAddress":$_kuang',
          ),
      mode: FileMode.append,
    );
    await visited.importJournals(journal);
    expect((await visited.scans(_kuang, null)).stations.map((s) => s.name), [
      'Beta',
      'Beta',
    ]);
    file.writeAsStringSync(
      port('10:00:06Z', 'Alpha', 43),
      mode: FileMode.append,
    );
    await visited.importJournals(journal);
    for (final replay in [false, true]) {
      if (replay) await visited.readJournalsAgain(journal, onBytes: (_) {});
      final current = (await visited.scans(_kuang, null)).stations;
      expect(current.map((s) => (s.marketId, s.name, s.stationType)), [
        (beta.marketId, 'Alpha', 'Outpost'),
        (alpha.marketId, 'Beta', 'Orbis'),
      ]);
      expect(current.last.lastSeen, DateTime.utc(2026, 12, 1, 10, 0, 4));
    }
  });

  test(
    'a relocated market only keeps its current system and position across replay',
    () async {
      const market = 128679559;
      final file = log(first)
        ..writeAsStringSync(
          _commander('10:00:00Z') +
              _jump('10:00:01Z') +
              _line(
                '10:00:02Z',
                'ApproachSettlement',
                ',"Name":"Palin Research Centre","MarketID":$market,"BodyID":3,"Latitude":12',
              ),
        );
      await visited.importJournals(journal);
      expect((await visited.scans(_kuang, null)).stations.single.parentId, 3);
      final changed = visited.scanChanges.first;
      file.writeAsStringSync(
        _line(
          '10:00:05Z',
          'Docked',
          ',"StationName":"Abel Laboratory","StationType":"CraterPort","MarketID":$market,"SystemAddress":$_other',
        ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect(await changed, containsAll([_kuang, _other]));
      expect((await visited.scans(_kuang, null)).stations, isEmpty);
      // An older event encountered later must not repopulate the former site.
      file.writeAsStringSync(
        _line(
          '10:00:03Z',
          'ApproachSettlement',
          ',"Name":"Palin Research Centre","MarketID":$market,"BodyID":3,"Latitude":12',
        ),
        mode: FileMode.append,
      );
      await visited.readJournalsAgain(journal, onBytes: (_) {});
      expect((await visited.scans(_kuang, null)).stations, isEmpty);
      final current = (await visited.scans(_other, null)).stations.single;
      expect(current.marketId, market);
      expect(current.name, 'Abel Laboratory');
      expect(current.parentId, isNull);
      expect(current.latitude, isNull);
    },
  );

  test(
    'station services are kept without political or construction state',
    () async {
      const obsolete = [
        'station_state',
        'faction',
        'faction_state',
        'government',
        'government_label',
        'allegiance',
      ];
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _jump('10:00:01Z') +
            _line(
              '10:00:02Z',
              'Docked',
              ',"StationName":"Port","MarketID":42,"StationServices":["repair"],'
                  '"StationFaction":{"Name":"Old","FactionState":"Boom"},'
                  '"StationState":"Construction","StationGovernment":"Corporate",'
                  '"StationGovernment_Localised":"Corporate","StationAllegiance":"Federation"',
            ),
      );
      await visited.importJournals(journal);
      final station = (await visited.scans(_kuang, null)).stations.single;
      expect(station.services, ['repair']);
      expect(
        station.toJson().keys.toSet().intersection(obsolete.toSet()),
        isEmpty,
      );
      final db = await raw();
      try {
        final columns = await db.rawQuery('PRAGMA table_info(station)');
        expect(
          columns.map((c) => c['name']),
          isNot(anyElement(isIn(obsolete))),
        );
      } finally {
        await db.close();
      }
    },
  );

  test('station identities and placement survive a split drop and replay', () async {
    final file = log(first)
      ..writeAsStringSync(
        _commander('10:00:00Z') +
            _jump('10:00:01Z') +
            _line(
              '10:00:02Z',
              'FSSSignalDiscovered',
              ',"SystemAddress":$_kuang,"SignalName":"Relay","SignalType":"Installation"',
            ) +
            _line(
              '10:00:03Z',
              'SupercruiseDestinationDrop',
              ',"Type":"Relay","MarketID":4100000000',
            ),
      );
    await visited.importJournals(journal);
    expect((await visited.scans(_kuang, null)).stations, isEmpty);
    await visited.close();
    file.writeAsStringSync(
      _line(
            '10:00:04Z',
            'SupercruiseExit',
            ',"Body":"Kuang","BodyID":0,"BodyType":"Star","SystemAddress":$_kuang',
          ) +
          _line(
            '10:00:05Z',
            'SupercruiseDestinationDrop',
            ',"Type":"Relay","MarketID":4100000000',
          ) +
          _line(
            '10:00:06Z',
            'SupercruiseExit',
            ',"Body":"Relay","BodyID":22,"BodyType":"Station","SystemAddress":$_kuang',
          ) +
          _line(
            '10:00:07Z',
            'FSSSignalDiscovered',
            ',"SignalName":"Relay II","SignalType":"Installation","SystemAddress":$_kuang',
          ) +
          _line(
            '10:00:08Z',
            'Docked',
            ',"StationName":"Relay II","MarketID":4100000000,"StationServices":["repair"],"LandingPads":{"Small":2}',
          ) +
          _line(
            '10:00:09Z',
            'FSSSignalDiscovered',
            ',"SignalName":"Relay II","SignalType":"Installation","SystemAddress":$_kuang',
          ),
      mode: FileMode.append,
    );
    for (final version in [0, 3]) {
      visited.importerVersion = version;
      final change = visited.scanChanges.first;
      await visited.importJournals(journal);
      expect(await change, contains(_kuang));
      final row = (await visited.scans(_kuang, null)).stations.single;
      expect(row.marketId, 4100000000);
      expect(row.name, 'Relay II');
      expect(row.stationBodyId, 22);
      expect(row.parentId, 0);
      expect(row.parentSource, 'SupercruiseExit');
      expect(row.small, 2);
      expect(row.services, ['repair']);
    }
  });

  test(
    'surface fixes outrank exits, exclude carriers and never move a drop across systems',
    () async {
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _jump('10:00:01Z') +
            _line(
              '10:00:02Z',
              'ApproachSettlement',
              ',"Name":"Port","MarketID":42,"BodyID":6,"BodyName":"Kuang 5 a","Latitude":-32.5,"Longitude":3.0',
            ) +
            _line(
              '10:00:03Z',
              'Docked',
              ',"StationName":"Port","StationType":"CraterPort","MarketID":42,"StationEconomies":[{"Name":"Industrial","Proportion":3.5}]',
            ) +
            _line(
              '10:00:04Z',
              'SupercruiseDestinationDrop',
              ',"Type":"Port","MarketID":42',
            ) +
            _line(
              '10:00:05Z',
              'SupercruiseExit',
              ',"BodyID":1,"BodyType":"Planet","SystemAddress":$_kuang',
            ) +
            _line(
              '10:00:06Z',
              'FSSSignalDiscovered',
              ',"SignalName":"Other ABC-123","IsStation":true',
            ) +
            _line(
              '10:00:07Z',
              'FSSSignalDiscovered',
              ',"SignalName":"Other","IsStation":true,"SignalType":"FleetCarrier"',
            ) +
            _line(
              '10:00:08Z',
              'Docked',
              ',"StationName":"Other","MarketID":44,"StationType":"SquadronCarrier"',
            ) +
            _line(
              '10:00:09Z',
              'SupercruiseDestinationDrop',
              ',"Type":"Beacon","MarketID":43',
            ) +
            _line(
              '10:00:10Z',
              'SupercruiseExit',
              ',"BodyID":3,"BodyType":"Planet","SystemAddress":$_other',
            ) +
            _line(
              '10:00:11Z',
              'FSSSignalDiscovered',
              ',"SignalName":"Beacon","SystemAddress":$_other,"SignalType":"Installation"',
            ),
      );
      await visited.importJournals(journal);
      final site = (await visited.scans(_kuang, 'F1')).stations.single;
      expect(site.parentId, 6);
      expect(site.parentSource, 'ApproachSettlement');
      expect(site.latitude, -32.5);
      expect(site.stationType, 'CraterPort');
      expect(site.economies.single.share, 3.5);
      expect((await visited.scans(_other, 'F1')).stations, isEmpty);
    },
  );

  test('a fresh importer restores FSS types before the saved offset', () async {
    final file = log(first);
    String signal(String name) => _line(
      '10:00:02Z',
      'FSSSignalDiscovered',
      ',"SystemAddress":$_kuang,"SignalName":"$name","SignalType":"Installation"',
    );
    String drop(String name, int market) => _line(
      '10:00:03Z',
      'SupercruiseDestinationDrop',
      ',"Type":"$name","MarketID":$market',
    );
    String exit(int id) => _line(
      '10:00:04Z',
      'SupercruiseExit',
      ',"SystemAddress":$_kuang,"BodyID":$id,"BodyType":"Planet"',
    );
    file.writeAsStringSync(
      _commander('10:00:00Z') +
          _jump('10:00:01Z') +
          signal('Blake Beacon') +
          signal('Tietjen Beacon') +
          drop('Blake Beacon', 41) +
          exit(2) +
          drop('Tietjen Beacon', 42),
    );
    await visited.importJournals(journal);
    await visited.close();
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    file.writeAsStringSync(exit(8), mode: FileMode.append);
    await visited.importJournals(journal, live: () => readTo(file));
    final stations = (await visited.scans(_kuang, null)).stations;
    expect(
      {for (final s in stations) s.name: (s.stationType, s.parentId)},
      {
        'Blake Beacon': ('Installation', 2),
        'Tietjen Beacon': ('Installation', 8),
      },
    );
  });

  test('a live import takes the FSS types over from the worker', () async {
    final signal = _line(
      '10:00:02Z',
      'FSSSignalDiscovered',
      ',"SystemAddress":$_kuang,"SignalName":"Blake Beacon","SignalType":"Installation"',
    );
    final before = _commander('10:00:00Z') + _jump('10:00:01Z');
    final drop = _line(
      '10:00:03Z',
      'SupercruiseDestinationDrop',
      ',"Type":"Blake Beacon","MarketID":41',
    );
    final file = log(first)..writeAsStringSync(before + signal + drop);
    await visited.readJournalsAgain(journal, onBytes: (_) {});
    // What is imported is not read again: nobody misses the signal.
    file.writeAsStringSync(
      '$before${' ' * (signal.length - 1)}\n$drop'
      '${_line('10:00:04Z', 'SupercruiseExit', ',"SystemAddress":$_kuang,"BodyID":2,"BodyType":"Planet"')}',
    );
    await visited.importJournals(journal, live: () => readTo(file));
    final station = (await visited.scans(_kuang, null)).stations.single;
    expect((station.stationType, station.parentId), ('Installation', 2));
  });

  test('a marketless observation cannot update even a unique name', () async {
    log(first).writeAsStringSync(
      _commander('10:00:00Z') +
          _jump('10:00:01Z') +
          _line('10:00:01Z', 'Docked', ',"StationName":"Relay","MarketID":41') +
          _line(
            '10:00:01Z',
            'ApproachSettlement',
            ',"Name":"Invalid","BodyID":1,"MarketID":0',
          ) +
          _line(
            '10:00:01Z',
            'DockingRequested',
            ',"StationName":"Invalid","MarketID":-1',
          ) +
          _line(
            '10:00:02Z',
            'FSSSignalDiscovered',
            ',"SignalName":"Relay","SignalType":"Installation"',
          ) +
          _line('10:00:03Z', 'SupercruiseDestinationDrop', ',"Type":"Relay"') +
          _line(
            '10:00:04Z',
            'SupercruiseExit',
            ',"BodyID":7,"BodyType":"Planet"',
          ) +
          _line('10:00:05Z', 'SupercruiseDestinationDrop', ',"Type":"Debris"') +
          _line(
            '10:00:06Z',
            'SupercruiseExit',
            ',"BodyID":4,"BodyType":"Planet"',
          ) +
          _line(
            '10:00:07Z',
            'Docked',
            ',"StationName":"Relay","LandingPads":{"Small":9}',
          ) +
          _line(
            '10:00:08Z',
            'FSSSignalDiscovered',
            ',"SignalName":"Debris","SignalType":"Installation"',
          ),
    );
    await visited.importJournals(journal);
    final rows = (await visited.scans(_kuang, null)).stations;
    expect(rows.single.parentId, isNull);
    expect(rows.single.marketId, 41);
    expect(rows.single.small, isNull);
    expect(rows.single.lastSeen, DateTime.utc(2026, 12, 1, 10, 0, 1));
  });

  test(
    'FSS and construction sites leave no rows before a confirmed drop',
    () async {
      final file = log(first)
        ..writeAsStringSync(
          _commander('10:00:00Z') +
              _jump('10:00:01Z') +
              _line(
                '10:00:02Z',
                'SupercruiseDestinationDrop',
                ',"Type":"Orbital Construction Site: Relay","MarketID":23',
              ) +
              _line(
                '10:00:03Z',
                'SupercruiseExit',
                ',"BodyID":8,"BodyType":"Planet","SystemAddress":$_kuang',
              ),
        );
      await visited.importJournals(journal);
      expect((await visited.scans(_kuang, null)).stations, isEmpty);
      file.writeAsStringSync(
        _line(
          '10:00:04Z',
          'FSSSignalDiscovered',
          ',"SignalName":"Relay","SignalType":"Installation","SystemAddress":$_kuang',
        ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      final db = await raw();
      try {
        expect(await db.query('station'), isEmpty);
      } finally {
        await db.close();
      }
      file.writeAsStringSync(
        _line(
              '10:00:05Z',
              'SupercruiseDestinationDrop',
              ',"Type":"Relay","MarketID":24',
            ) +
            _line(
              '10:00:06Z',
              'SupercruiseExit',
              ',"BodyID":2,"BodyType":"Planet","SystemAddress":$_kuang',
            ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      final site = (await visited.scans(_kuang, null)).stations.single;
      expect(site.parentId, 2);
      expect(site.marketId, 24);
      expect(site.resolvedType, 'Installation');
      expect(site.firstSeen, DateTime.utc(2026, 12, 1, 10, 0, 6));
      expect(site.parentSource, 'SupercruiseExit');
    },
  );

  test('the import keeps the RES the journal tells of', () async {
    // The game writes the signals of a system before the jump into it.
    log(first).writeAsStringSync(
      _commander('10:00:00Z') +
          _signal('10:00:30Z', 78) +
          _jump('10:01:00Z') +
          _signal('10:01:10Z', 14) +
          _signal('10:01:20Z', 80) +
          _drop('10:05:00Z') +
          _exit('10:05:00Z'),
    );
    final changes = visited.resChanges.value;
    await visited.importJournals(journal);
    expect(visited.resChanges.value, changes + 1);
    final kept = await visited.resSightings();
    expect(
      {for (final s in kept) (s.kind, s.shortRing)},
      {
        (ResKind.high, null),
        (ResKind.medium, null),
        (ResKind.hazardous, '4 A Ring'),
      },
    );
    expect(kept.map((s) => s.system?.name), everyElement('Kuang'));
  });

  test('a drop and its exit may be read in different passes', () async {
    final file = log(first)
      ..writeAsStringSync(
        _commander('10:00:00Z') + _jump('10:01:00Z') + _drop('10:05:00Z'),
      );
    await visited.importJournals(journal);
    expect(await visited.resSightings(), isEmpty);
    file.writeAsStringSync(_exit('10:05:01Z'), mode: FileMode.append);
    await visited.importJournals(journal);
    expect((await visited.resSightings()).single.shortRing, '4 A Ring');
  });

  test('RES seen in multicrew count, travel does not', () async {
    log(first).writeAsStringSync(
      _commander('10:00:00Z') +
          _jump('10:01:00Z') +
          _crew('10:02:00Z', join: true) +
          // The pilot's ship: in another system, then a RES there.
          _line(
            '10:03:00Z',
            'FSDJump',
            ',"StarSystem":"Elsewhere","SystemAddress":$_other,'
                '"StarPos":[0.0,0.0,0.0]',
          ) +
          _signal('10:03:10Z', 77) +
          // A drop on the pilot's ship is no drop of our own next exit.
          _drop('10:04:00Z') +
          _crew('10:04:30Z', join: false) +
          _exit('10:05:00Z'),
    );
    await visited.importJournals(journal);
    final kept = await visited.resSightings();
    expect(kept.single.kind, ResKind.low);
    expect(kept.single.address, _kuang, reason: 'the signal names it');
    final visits = (await visited.all(commander: 'F1')).map((s) => s.name);
    expect(visits, ['Kuang'], reason: 'the pilot travelled, not F1');
  });

  test('a new importer reads every journal again, once', () async {
    log(first).writeAsStringSync(
      _commander('10:00:00Z') +
          _jump('10:01:00Z') +
          _line(
            '10:02:00Z',
            'Location',
            ',"StarSystem":"Kuang","SystemAddress":$_kuang,'
                '"StarPos":[55.0625,-93.625,90.5]',
          ) +
          _signal('10:01:10Z', 79),
    );
    // A build which kept no RES yet, and knew no importer version.
    await visited.importJournals(journal);
    final visits = (await visited.all(commander: 'F1')).single.visits;
    final db = await raw();
    await db.delete('res');
    await db.close();
    expect(await readBy(), 0);

    // Version 1 of the importer: everything is read again.
    visited.importerVersion = 1;
    await visited.importJournals(journal);
    expect(await visited.resSightings(), hasLength(1));
    expect(await readBy(), 1);
    expect(
      (await visited.all(commander: 'F1')).single.visits,
      visits,
      reason: 'reading again adds no visit',
    );

    // Done for 1: the next start reads on from where it was.
    final again = await raw();
    await again.delete('res');
    await again.close();
    await visited.importJournals(journal);
    expect(await visited.resSightings(), isEmpty);

    // Unless the player asks for it: read in a worker, telling how far.
    final before = (await visited.lastFullRead())!;
    final changes = visited.resChanges.value;
    final read = <JournalByteProgress>[];
    await visited.readJournalsAgain(journal, onBytes: read.add);
    expect(read, isNotEmpty);
    expect(read.last.bytes, read.last.totalBytes);
    expect(visited.resChanges.value, greaterThan(changes));
    expect(await visited.resSightings(), hasLength(1));
    expect(await readBy(), 1);
    expect((await visited.lastFullRead())!.isAfter(before), isTrue);
  });

  test('a reading which stopped goes on from where it was', () async {
    log(first).writeAsStringSync(
      _commander('10:00:00Z') + _jump('10:01:00Z') + _signal('10:01:10Z', 79),
    );
    final second = log('Journal.2026-12-01T110000.01.log')
      ..writeAsStringSync(
        _commander('11:00:00Z') + _jump('11:01:00Z') + _signal('11:01:10Z', 77),
      );
    // The second journal cannot be read: the reading stops before it.
    Process.runSync('chmod', ['000', second.path]);
    visited.importerVersion = 1;
    await visited.importJournals(journal);
    expect((await visited.resSightings()).map((s) => s.kind), [
      ResKind.hazardous,
    ]);
    expect(await readBy(), 1);
    expect(
      await visited.lastFullRead(),
      isNull,
      reason: 'not through every journal yet',
    );

    Process.runSync('chmod', ['644', second.path]);
    final db = await raw();
    await db.delete('res');
    await db.close();
    await visited.importJournals(journal);
    expect((await visited.resSightings()).map((s) => s.kind), [
      ResKind.low,
    ], reason: 'the first journal is not read again');
    expect(await visited.lastFullRead(), isNotNull);
  }, skip: Platform.isWindows ? 'chmod' : null);

  test('the app knows the version of its importer', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await loadJournalImporterVersion(), greaterThanOrEqualTo(8));
  });

  test(
    'ownership survives completion and manual changes until replay',
    () async {
      const system = ',"StarSystem":"Kuang","SystemAddress":42';
      const ship =
          r',"MarketID":7,"StationName":"$EXT_PANEL_ColonisationShip; Pioneer"';
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line('10:01:00Z', 'ColonisationSystemClaim', system) +
            _line('10:02:00Z', 'Docked', system + ship) +
            _line(
              '10:03:00Z',
              'ColonisationConstructionDepot',
              ',"MarketID":7,"ConstructionComplete":true',
            ),
      );
      await visited.importJournals(journal);
      final initial = (await visited.colonisation('F1'))!;
      expect(initial.claim, isNull);
      expect(initial.ownedSystems, {'42'});
      expect(initial.depots.single.complete, isTrue);
      expect((await visited.colonisation('F2'))!.ownedSystems, isEmpty);
      await visited.colonisation('F1', claim: (address: 42, claimed: false));
      const wide = 9007199254740993;
      await visited.colonisation('F1', claim: (address: wide, claimed: true));
      await visited.close();
      await visited.importJournals(journal);
      final manual = (await visited.colonisation('F1'))!;
      expect(manual.ownedSystems, {'$wide'});
      expect(manual.depots.single.complete, isTrue);
      await visited.readJournalsAgain(journal, onBytes: (_) {});
      expect((await visited.colonisation('F1'))!.ownedSystems, {'42', '$wide'});
      final second = await visited.colonisation(
        'F2',
        claim: (address: wide, claimed: true),
      );
      expect(second!.isEmpty, isFalse);
      expect(ColonisationState.tryFromJson(second.toJson()).ownedSystems, {
        '$wide',
      });
      expect((await visited.colonisation('F1'))!.ownedSystems, {'42'});
      await visited.colonisation('F1', claim: (address: wide, claimed: false));
      expect((await visited.colonisation('F2'))!.ownedSystems, {'$wide'});
    },
  );

  group('colony planning', () {
    const system = ',"StarSystem":"Kuang","SystemAddress":42';
    const hub = PlannedFacility(
      id: 0,
      parentId: 5,
      name: 'Shao Hub',
      type: 'Hub',
      subtype: 'Extraction',
      layout: 'Tartarus',
    );

    setUp(() {
      final data = RemoteData.instance;
      final old = data.remote;
      addTearDown(() => data.remote = old);
      data.remote = (kind, params) async {
        expect(kind, DataKind.colonyPlan);
        final address = parseSystemAddress(params['address'])!;
        return (await visited.colonyPlan('F1', address, params)).toJson();
      };
    });

    test('manual claims seed scanned bodies before opening the map', () async {
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'Scan',
              '$system,"BodyID":0,"BodyName":"Kuang","StarType":"G"',
            ),
      );
      await visited.importJournals(journal);
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      expect((await ColonyPlan.load('42')).slots[0], (orbit: 2, surface: 0));
    });

    test(
      'journal claims seed scanned bodies and keep corrections through replay',
      () async {
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Scan',
                '$system,"BodyID":0,"BodyName":"Kuang","StarType":"G"',
              ) +
              _line('10:02:00Z', 'ColonisationSystemClaim', system),
        );
        await visited.importJournals(journal);
        expect((await ColonyPlan.load('42')).slots[0], (orbit: 2, surface: 0));
        await ColonyPlan.setSlots(42, 0, (orbit: 0, surface: 0));
        const slots = (orbit: 1, surface: 2);
        await ColonyPlan.load(42, predictions: {0: slots, 5: slots});
        final created = (await ColonyPlan.save(42, hub)).facilities.single;
        expect(created.id, isPositive);
        await visited.readJournalsAgain(journal, onBytes: (_) {});
        final restored = await ColonyPlan.load(42);
        expect(restored.slots, {0: (orbit: 0, surface: 0), 5: slots});
        expect(restored.facilities.single.toJson(), created.toJson());
      },
    );

    test(
      'edits require ownership and cannot cross commanders or systems',
      () async {
        const wide = 9007199254740993;
        await visited.colonisation('F1', claim: (address: wide, claimed: true));
        await visited.colonisation('F1', claim: (address: 42, claimed: true));
        await ColonyPlan.setSlots('$wide', 5, (orbit: 0, surface: 2));
        final created = (await ColonyPlan.save('$wide', hub)).facilities.single;
        final renamed = PlannedFacility.fromJson({
          ...created.toJson(),
          'name': 'Shao II',
        });
        await expectLater(ColonyPlan.save(42, renamed), throwsStateError);
        await ColonyPlan.delete(42, created.id);
        final edited = await ColonyPlan.save('$wide', renamed);
        expect(edited.facilities.single.name, 'Shao II');
        await visited.colonisation('F2', claim: (address: wide, claimed: true));
        await expectLater(ColonyPlan.load('$wide'), throwsStateError);
        final other = await visited.colonyPlan('F2', wide, {
          'delete': created.id,
        });
        expect(other.facilities, isEmpty);
        expect(other.slots, isEmpty);
        await visited.colonisation('F1', claim: (address: wide, claimed: true));
        expect(
          (await ColonyPlan.load('$wide')).facilities.single.id,
          created.id,
        );
        expect(
          (await ColonyPlan.delete('$wide', created.id)).facilities,
          isEmpty,
        );
        await expectLater(
          ColonyPlan.setSlots(42, 0, (orbit: -1, surface: 0)),
          throwsArgumentError,
        );
      },
    );

    test(
      'v19 upgrade preserves plans and the cursor and identifies stored depots',
      () async {
        await visited.colonisation('F1', claim: (address: 42, claimed: true));
        await ColonyPlan.save(42, hub);
        final amounts = ConstructionMaterials.current.requirements(
          'Installation',
          'Relay',
        );
        final resources = [
          for (final item in amounts.entries)
            {
              'Name': '\$${item.key}_name;',
              'RequiredAmount': item.value,
              'ProvidedAmount': 1,
            },
        ];
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Docked',
                '$system,"StationName":"Orbital Construction Site: Relay One","StationType":"SpaceConstructionDepot","MarketID":7',
              ) +
              _line(
                '10:02:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":7,"ResourcesRequired":${jsonEncode(resources)}',
              ),
        );
        await visited.readJournalsAgain(journal, onBytes: (_) {});
        expect(
          (await visited.colonisation('F1'))!.depots.single.plan.subtype,
          'Relay',
        );
        await visited.close();
        final old = await raw();
        final cursor = (await old.query('journal_read')).single;
        await old.execute('ALTER TABLE planned_facility DROP COLUMN paused');
        await old.execute(
          'ALTER TABLE planned_facility DROP COLUMN primary_port',
        );
        await restoreSnapshots(old);
        await old.execute(
          'UPDATE construction_site SET planned_type=NULL, subtype=NULL',
        );
        await old.setVersion(19);
        await old.close();
        final state = (await visited.colonisation('F1'))!;
        expect(state.depots.single.plan.subtype, 'Relay');
        expect(state.plans['42']!.single.paused, isFalse);
        final db = await raw();
        expect((await db.query('journal_read')).single, cursor);
        await db.close();
      },
    );

    test('carriers and sites saved as JSON are taken over', () async {
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'ColonisationSystemClaim',
              ',"StarSystem":"Home","SystemAddress":42',
            ) +
            _line(
              '10:02:00Z',
              'ApproachSettlement',
              ',"Name":"Planetary Construction Site: Shao Hub","MarketID":7,"SystemAddress":42,"BodyID":3,"Latitude":1.5,"Longitude":-2.5',
            ) +
            _line(
              '10:03:00Z',
              'Docked',
              '$system,"StationName":"Planetary Construction Site: Shao Hub","StationType":"PlanetaryConstructionDepot","MarketID":7,'
                  '"DistFromStarLS":12.5,"LandingPads":{"Small":4,"Medium":4,"Large":2},"StationServices":["dock","autodock"]',
            ) +
            _line(
              '10:04:00Z',
              'ColonisationConstructionDepot',
              ',"MarketID":7,"ConstructionProgress":0.25,"ResourcesRequired":[{"Name":"steel","RequiredAmount":123,"ProvidedAmount":23,"Payment":5}]',
            ) +
            _line(
              '10:05:00Z',
              'ColonisationContribution',
              ',"MarketID":7,"Contributions":[{"Name":"steel","Amount":3}]',
            ) +
            _line(
              '10:06:00Z',
              'CarrierStats',
              ',"CarrierID":42,"Callsign":"A1B-2CD","FuelLevel":500,"JumpRangeCurr":480.5,'
                  '"SpaceUsage":{"TotalCapacity":25000,"Cargo":10,"FreeSpace":20000,"ShipPacks":0,"ModulePacks":5},'
                  '"Finance":{"CarrierBalance":1000,"TaxRate_refuel":10},"ShipPacks":[],'
                  '"Crew":[{"CrewRole":"Refuel","Activated":true,"Enabled":false,"CrewName":"Ada"}]',
            ) +
            _line(
              '10:07:00Z',
              'CarrierTradeOrder',
              ',"CarrierID":42,"BlackMarket":false,"Commodity":"gold","PurchaseOrder":20,"Price":9000',
            ) +
            _line(
              '10:08:00Z',
              'CarrierJumpRequest',
              ',"CarrierID":42,"SystemName":"Lave","SystemAddress":43,"BodyID":1,"DepartureTime":"2099-01-01T00:00:00Z"',
            ),
      );
      await visited.importJournals(journal);
      Future<List<Object?>> stored(final Database db) async => [
        {
          for (final MapEntry(:key, :value) in (await ConstructionStore.load(
            db,
          )).entries)
            key: value.snapshot(),
        },
        {
          for (final MapEntry(:key, :value) in (await FleetCarrierStore.load(
            db,
          )).entries)
            key: value.toJson(),
        },
      ];
      await visited.close();
      final old = await raw();
      final before = await stored(old);
      final site = (before.first! as Map)['F1'] as Map;
      expect(site['approach'], isNotNull);
      expect(site['dock'], isNotNull);
      expect((site['depots'] as List).single, containsPair('progress', .25));
      expect(
        (before.last! as Map)['F1'],
        containsPair('shipPacks', {'space': 0, 'packs': <String>[]}),
      );
      await restoreSnapshots(old);
      await old.setVersion(26);
      await old.close();
      await visited.openPath();
      await visited.close();
      final upgraded = await raw();
      try {
        expect(await stored(upgraded), before);
        expect(
          await upgraded.rawQuery(
            "SELECT name FROM sqlite_master WHERE name = 'galaxy_colonisation'",
          ),
          isEmpty,
        );
      } finally {
        await upgraded.close();
      }
    });

    test(
      'paused plans survive saving, loading and replacement by a real site',
      () async {
        await visited.colonisation('F1', claim: (address: 42, claimed: true));
        await ColonyPlan.setSlots(42, 5, (orbit: 0, surface: 2));
        final proposal = (await ColonyPlan.save(42, hub)).facilities.single;
        final paused = await ColonyPlan.pause(42, proposal.id, true);
        final saved = await ColonyPlan.blueprint(42, {
          'blueprint': 'save',
          'name': 'Later',
          'revision': paused.revision,
        });
        expect(saved.dirty, isFalse);
        final running = await ColonyPlan.pause(42, proposal.id, false);
        expect(running.dirty, isTrue);
        expect(
          (await visited.colonisation('F1'))!.plans['42']!.single.paused,
          isFalse,
        );
        final preview = await ColonyPlan.blueprint(42, {
          'blueprint': 'preview',
          'id': saved.activeId,
          'revision': running.revision,
        });
        final restored = await ColonyPlan.blueprint(42, {
          'blueprint': 'load',
          'id': saved.activeId,
          'revision': running.revision,
          'token': preview.preview!.token,
        });
        expect(restored.facilities.single.paused, isTrue);
        expect(restored.dirty, isFalse);
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Docked',
                '$system,"StationName":"Planetary Construction Site: Shao Hub","StationType":"PlanetaryConstructionDepot","MarketID":7',
              ) +
              _line(
                '10:02:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":7,"ResourcesRequired":[{"Name":"steel","RequiredAmount":123,"ProvidedAmount":23}]',
              ),
        );
        await visited.importJournals(journal);
        final state = (await visited.colonisation('F1'))!;
        expect(state.plans, isEmpty);
        expect(state.depots.single.paused, isTrue);
        expect(state.depots.single.remaining, 100);
        expect(state.depots.single.plan.subtype, 'Extraction');
      },
    );

    test(
      'the colonisation ship replaces only its system’s planned primary port',
      () async {
        const port = PlannedFacility(
          name: 'Grand Port',
          id: 0,
          parentId: 2,
          type: 'Dodec',
          layout: 'Dodec',
          primary: true,
        );
        await visited.colonisation('F1', claim: (address: 42, claimed: true));
        final work = await ColonyPlan.save(42, port);
        expect(work.facilities.single.primary, isTrue);
        await ColonyPlan.pause(42, work.facilities.single.id, true);
        await expectLater(
          ColonyPlan.save(
            42,
            PlannedFacility.fromJson({...port.toJson(), 'name': 'Other'}),
          ),
          throwsStateError,
        );
        await ColonyPlan.save(42, hub);
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Docked',
                '$system,"StationName":"\$EXT_PANEL_ColonisationShip; Temporary","MarketID":7',
              ) +
              _line(
                '10:02:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":7',
              ),
        );
        await visited.importJournals(journal);
        final state = (await visited.colonisation('F1'))!;
        expect(state.plans['42']!.single.name, hub.name);
        expect(state.depots.single.primaryPort, isTrue);
        expect(state.depots.single.paused, isTrue);
        expect(state.depots.single.plan.toJson(), port.plan.toJson());
      },
    );

    test('real depots take plan details but keep their journal body', () async {
      for (final address in [42, 43]) {
        await visited.colonisation(
          'F1',
          claim: (address: address, claimed: true),
        );
        await ColonyPlan.save(address, hub);
      }
      const market = ',"MarketID":7,"SystemAddress":42';
      const name = 'Planetary Construction Site: SHAO HUB';
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'ApproachSettlement',
              '$market,"Name":"$name","BodyID":6,"Latitude":42,"Longitude":55',
            ) +
            _line(
              '10:02:00Z',
              'Docked',
              '$market,"StationName":"$name","StationType":"PlanetaryConstructionDepot"',
            ) +
            _line('10:03:00Z', 'ColonisationConstructionDepot', market),
      );
      await visited.importJournals(journal);
      final depot = (await visited.colonisation('F1'))!.depots.single;
      expect(depot.plan.toJson(), hub.plan.withParent(6).toJson());
      expect((await ColonyPlan.load(42)).facilities, isEmpty);
      expect((await ColonyPlan.load(43)).facilities.single.name, hub.name);
      await expectLater(ColonyPlan.save(42, hub), throwsStateError);
    });

    test('a nameless depot inherits its plan when docked later', () async {
      const outpost = PlannedFacility(
        id: 0,
        parentId: 5,
        name: 'Willis Hub',
        type: 'Outpost',
        subtype: 'Commercial',
        layout: 'Plutus',
      );
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      await ColonyPlan.save(42, outpost);
      const site = 'Orbital Construction Site: Willis Hub';
      for (final batch in [
        _commander('10:00:00Z') +
            _line(
              '10:00:20Z',
              'ColonisationConstructionDepot',
              ',"MarketID":7',
            ),
        _line(
          '10:01:00Z',
          'SupercruiseDestinationDrop',
          ',"MarketID":7,"Type":"$site"',
        ),
        _line(
          '10:01:01Z',
          'SupercruiseExit',
          '$system,"BodyType":"Planet","BodyID":2',
        ),
      ]) {
        log(first).writeAsStringSync(batch, mode: FileMode.append);
        await visited.importJournals(journal);
        expect(
          (await ColonyPlan.load(42)).facilities.single.name,
          outpost.name,
        );
      }
      log(first).writeAsStringSync(
        _line(
          '10:02:00Z',
          'Docked',
          '$system,"MarketID":7,"StationName":"$site","StationType":"SpaceConstructionDepot"',
        ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      final depot = (await visited.colonisation('F1'))!.depots.single;
      expect(depot.plan.toJson(), outpost.plan.withParent(2).toJson());
      expect((await ColonyPlan.load(42)).facilities, isEmpty);
      log(first).writeAsStringSync(
        _line('10:03:00Z', 'CompleteConstruction', ',"MarketID":7') +
            _line(
              '10:04:00Z',
              'Docked',
              '$system,"MarketID":33,"StationName":"Willis Hub","StationType":"Outpost"',
            ),
        mode: FileMode.append,
      );
      await visited.readJournalsAgain(journal, onBytes: (_) {});
      final station = (await visited.scans(42, 'F1')).stations.single;
      expect(station.marketId, 33);
      expect(station.subtype, outpost.subtype);
      expect(station.layout, outpost.layout);
      expect(station.parentId, 2);
    });

    test('a finished installation can inherit directly from a plan', () async {
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      await ColonyPlan.save(
        42,
        const PlannedFacility(
          id: 0,
          parentId: 5,
          name: 'Relay One',
          type: 'Installation',
          subtype: 'Relay',
          layout: 'Enodia',
        ),
      );
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'SupercruiseDestinationDrop',
              ',"MarketID":33,"Type":"RELAY ONE"',
            ) +
            _line(
              '10:01:01Z',
              'SupercruiseExit',
              '$system,"BodyType":"Star","BodyID":0',
            ),
      );
      await visited.importJournals(journal);
      expect((await ColonyPlan.load(42)).facilities, isEmpty);
      await visited.readJournalsAgain(journal, onBytes: (_) {});
      final station = (await visited.scans(42, 'F1')).stations.single;
      expect(station.resolvedType, 'Installation');
      expect(station.subtype, 'Relay');
      expect(station.layout, 'Enodia');
      expect(station.parentId, 0);
    });

    test('a shared market cannot inherit from competing private plans', () async {
      for (final fid in ['F1', 'F2']) {
        await visited.colonisation(fid, claim: (address: 42, claimed: true));
        await visited.colonyPlan(fid, 42, {
          'facility': {...hub.toJson(), 'parentId': fid == 'F1' ? 5 : 6},
        });
      }
      await visited.colonisation('F2', claim: (address: 42, claimed: false));
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'Docked',
              '$system,"MarketID":33,"StationName":"Shao Hub","StationType":"Hub"',
            ),
      );
      await visited.importJournals(journal);
      final station = (await visited.scans(42, 'F1')).stations.single;
      expect(station.parentId, isNull);
      expect(station.subtype, isNull);
      expect(station.layout, isNull);
    });

    test('planned demolition follows a real depot to the new station', () async {
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      final file = log(first)
        ..writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Docked',
                '$system,"MarketID":7,"StationName":"Planetary Construction Site: Shao Hub","StationType":"PlanetaryConstructionDepot"',
              ) +
              _line(
                '10:02:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":7',
              ),
        );
      await visited.importJournals(journal);
      expect((await ColonyPlan.demolish(42, 7, true)).demolitions, {7});
      final session = (await visited.colonisation('F1'))!;
      expect(session.depots.single.active, isTrue);
      expect(session.demolitions, {7});
      expect(ColonisationState.tryFromJson(session.toJson()).demolitions, {7});
      await ColonyPlan.demolish(42, 7, false);
      expect((await visited.colonisation('F1'))!.demolitions, isEmpty);
      await ColonyPlan.demolish(42, 7, true);
      file.writeAsStringSync(
        _line(
              '10:03:00Z',
              'ColonisationConstructionDepot',
              ',"MarketID":7,"ConstructionComplete":true',
            ) +
            _line(
              '10:04:00Z',
              'Docked',
              '$system,"MarketID":33,"StationName":"Shao Hub","StationType":"CraterPort"',
            ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect((await ColonyPlan.load(42)).demolitions, {33});
      await visited.readJournalsAgain(journal, onBytes: (_) {});
      expect((await ColonyPlan.load(42)).demolitions, {33});
      expect((await ColonyPlan.demolish(42, 33, false)).demolitions, isEmpty);
      expect((await visited.scans(42, 'F1')).stations.single.marketId, 33);
    });

    test(
      'primary ports and planned demolitions are mutually exclusive',
      () async {
        const ship =
            r',"MarketID":7,"StationName":"$EXT_PANEL_ColonisationShip; Venture","StationType":"SpaceConstructionDepot"';
        const port =
            ',"MarketID":33,"StationName":"Atlas","StationType":"Orbis"';
        final file = log(first)
          ..writeAsStringSync(
            _commander('10:00:00Z') +
                _line('10:01:00Z', 'ColonisationSystemClaim', system) +
                _line('10:02:00Z', 'Docked', system + ship) +
                _line(
                  '10:03:00Z',
                  'ColonisationConstructionDepot',
                  ',"MarketID":7',
                ),
          );
        await visited.importJournals(journal);
        final site = (await visited.colonisation('F1'))!.depots.single;
        expect(site.active && site.primaryPort, isTrue);
        await expectLater(ColonyPlan.demolish(42, 7, true), throwsStateError);

        file.writeAsStringSync(
          _line(
                '10:04:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":7,"ConstructionComplete":true',
              ) +
              _line('10:05:00Z', 'DockingRequested', system + port),
          mode: FileMode.append,
        );
        await visited.importJournals(journal);
        await ColonyPlan.demolish(42, 33, true);
        expect(
          await visited.editFacility('F1', 33, {'primary': true}),
          isFalse,
        );
        file.writeAsStringSync(
          _line('10:06:00Z', 'Docked', system + port),
          mode: FileMode.append,
        );
        await visited.importJournals(journal);
        expect(
          (await visited.scans(42, 'F1')).stations.single.primaryPort,
          isFalse,
        );
        expect((await visited.colonisation('F1'))!.depots, hasLength(1));
        expect((await ColonyPlan.load(42)).demolitions, {33});

        await ColonyPlan.demolish(42, 33, false);
        expect(await visited.editFacility('F1', 33, {'primary': true}), isTrue);
        await expectLater(ColonyPlan.demolish(42, 33, true), throwsStateError);
        expect((await ColonyPlan.load(42)).demolitions, isEmpty);
        expect(
          (await visited.scans(42, 'F1')).stations.single.primaryPort,
          isTrue,
        );
      },
    );

    test('demolitions are private and scoped to existing facilities', () async {
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      await visited.colonisation('F1', claim: (address: 43, claimed: true));
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'Docked',
              '$system,"MarketID":33,"StationName":"Shao Hub","StationType":"CraterPort"',
            ),
      );
      await visited.importJournals(journal);
      await expectLater(ColonyPlan.demolish(43, 33, true), throwsStateError);
      await ColonyPlan.demolish('42', 33, true);
      await visited.close();
      expect((await ColonyPlan.load(42)).demolitions, {33});
      await visited.colonisation('F2', claim: (address: 42, claimed: true));
      await expectLater(ColonyPlan.demolish(42, 33, false), throwsStateError);
      expect((await visited.colonyPlan('F2', 42, {})).demolitions, isEmpty);
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      expect((await ColonyPlan.load(42)).demolitions, {33});
      await visited.editStation(33, null);
      expect((await ColonyPlan.load(42)).demolitions, isEmpty);
      await expectLater(ColonyPlan.demolish(42, 33, true), throwsStateError);
    });

    test(
      'a finished station cancels the plan even without a depot event',
      () async {
        await visited.colonisation('F1', claim: (address: 42, claimed: true));
        await ColonyPlan.save(42, hub);
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Docked',
                '$system,"MarketID":33,"StationName":"Shao Hub","StationType":"CraterPort"',
              ),
        );
        await visited.readJournalsAgain(journal, onBytes: (_) {});
        expect((await ColonyPlan.load(42)).facilities, isEmpty);
        final station = (await visited.scans(42, 'F1')).stations.single;
        expect(station.resolvedType, 'CraterPort');
        expect(station.subtype, isNull);
        expect(station.layout, isNull);
        expect(station.parentId, hub.parentId);
        await expectLater(ColonyPlan.save(42, hub), throwsStateError);
      },
    );

    test('replay ignores a station name that has since changed', () async {
      await visited.colonisation('F1', claim: (address: 42, claimed: true));
      String dock(String at, String name) => _line(
        at,
        'Docked',
        '$system,"MarketID":33,"StationName":"$name","StationType":"CraterPort"',
      );
      log(first).writeAsStringSync(
        _commander('10:00:00Z') + dock('10:01:00Z', hub.name),
      );
      log('Journal.2026-12-01T110000.01.log').writeAsStringSync(
        _commander('11:00:00Z') + dock('11:01:00Z', 'New Name'),
      );
      await visited.importJournals(journal);
      await ColonyPlan.save(42, hub);
      await visited.readJournalsAgain(journal, onBytes: (_) {});
      expect((await ColonyPlan.load(42)).facilities.single.name, hub.name);
    });

    for (final version in [15, 16, 17]) {
      test(
        'v$version upgrades plans without resetting the journal cursor',
        () async {
          log(first).writeAsStringSync(
            _commander('10:00:00Z') +
                _line('10:01:00Z', 'ColonisationSystemClaim', system),
          );
          await visited.importJournals(journal);
          if (version >= 16) await ColonyPlan.save(42, hub);
          await visited.close();
          final db = await raw();
          final cursor = (await db.query('journal_read')).single;
          await db.execute('DROP TABLE colony_blueprint');
          if (version < 17) await db.execute('DROP TABLE planned_demolition');
          if (version < 16) {
            await db.execute('DROP TABLE planned_facility');
            await db.execute('DROP TABLE colony_slots');
          }
          await db.setVersion(version);
          await db.close();
          final plan = await ColonyPlan.load(42);
          expect(plan.demolitions, isEmpty);
          expect(plan.facilities.map((f) => f.name), [
            if (version >= 16) hub.name,
          ]);
          await visited.close();
          final upgraded = await raw();
          try {
            expect(await upgraded.getVersion(), VisitedSystems.schemaVersion);
            expect((await upgraded.query('journal_read')).single, cursor);
          } finally {
            await upgraded.close();
          }
        },
      );
    }
  });

  test('release clears only the matching claim, including on replay', () async {
    const system = ',"StarSystem":"Kuang","SystemAddress":42';
    final file = log(first)
      ..writeAsStringSync(
        _commander('10:00:00Z') +
            _line('10:01:00Z', 'ColonisationSystemClaim', system),
      );
    await visited.importJournals(journal);
    expect((await visited.colonisation('F1'))!.ownedSystems, {'42'});
    await visited.close();
    file.writeAsStringSync(
      _line(
            '10:02:00Z',
            'ColonisationSystemClaimRelease',
            ',"StarSystem":"Kuang"',
          ) +
          _line(
            '10:03:00Z',
            'ColonisationSystemClaim',
            ',"StarSystem":"New","SystemAddress":43',
          ),
      mode: FileMode.append,
    );
    await visited.importJournals(journal);
    expect((await visited.colonisation('F1'))!.ownedSystems, {'43'});
    await visited.readJournalsAgain(journal, onBytes: (_) {});
    expect((await visited.colonisation('F1'))!.ownedSystems, {'43'});
  });

  test('v14 imports system ownership once', () async {
    log(first).writeAsStringSync(
      _commander('10:00:00Z') +
          _line(
            '10:01:00Z',
            'ColonisationSystemClaim',
            ',"StarSystem":"Kuang","SystemAddress":42',
          ),
    );
    await visited.importJournals(journal);
    await visited.close();
    final db = await raw();
    await restoreSchema14(db);
    await db.close();
    await visited.importJournals(journal);
    expect((await visited.colonisation('F1'))!.ownedSystems, {'42'});
    await visited.colonisation('F1', claim: (address: 42, claimed: false));
    await visited.close();
    await visited.importJournals(journal);
    expect((await visited.colonisation('F1'))!.ownedSystems, isEmpty);
  });

  test(
    'construction visits span imports, edits and completion at the dock',
    () async {
      final file = log(first)
        ..writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'Docked',
                ',"StarSystem":"Kuang","SystemAddress":42,"MarketID":7,"StationType":"SpaceConstructionDepot","StationName":"Orbital Construction Site: Flemyng Beacon"',
              ),
        );
      await visited.importJournals(journal);
      await visited.close();
      void depot(String time) => file.writeAsStringSync(
        _line(
          time,
          'ColonisationConstructionDepot',
          ',"MarketID":7,"ConstructionComplete":false,"ResourcesRequired":[{"Name":"Steel","RequiredAmount":100,"ProvidedAmount":40}]',
        ),
        mode: FileMode.append,
      );
      depot('10:02:00Z');
      await visited.importJournals(journal);
      final site = (await visited.colonisation('F1'))!.depots.single;
      expect(site.systemAddress, 42);
      expect(site.siteName, 'Flemyng Beacon');
      expect(site.remaining, 60);
      expect((await visited.colonisation('F2'))!.depots, isEmpty);
      await visited.colonisation(
        'F1',
        edit: (t) => t.remove(7, now: DateTime.utc(2026, 12, 1, 10, 3)),
      );
      await visited.close();
      expect((await visited.colonisation('F1'))!.depots, isEmpty);
      depot('10:03:15Z');
      await visited.importJournals(journal);
      expect((await visited.colonisation('F1'))!.depots, isEmpty);
      file.writeAsStringSync(
        _line('10:03:30Z', 'Undocked', '') +
            _line(
              '10:03:55Z',
              'Docked',
              ',"StarSystem":"Kuang","SystemAddress":42,"MarketID":7,"StationType":"SpaceConstructionDepot","StationName":"Orbital Construction Site: Flemyng Beacon"',
            ),
        mode: FileMode.append,
      );
      depot('10:04:00Z');
      await visited.importJournals(journal);
      expect((await visited.colonisation('F1'))!.depots.single.active, isTrue);
      file.writeAsStringSync(
        _line('10:05:00Z', 'CompleteConstruction', ''),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect(
        (await visited.colonisation('F1'))!.depots.single.complete,
        isTrue,
      );
    },
  );

  group('construction handover', () {
    test(
      'a surface site keeps approach coordinates across journal batches',
      () async {
        const site = 'Planetary Construction Site: Shao Hub';
        const market = ',"MarketID":4413560067,"SystemAddress":42';
        for (final batch in [
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'ApproachSettlement',
                '$market,"Name":"$site","BodyID":6,"Latitude":42.712471,"Longitude":162.028671',
              ),
          _line(
            '10:02:00Z',
            'Docked',
            '$market,"StationName":"$site","StationType":"PlanetaryConstructionDepot",'
                '"DistFromStarLS":1143.134256,"LandingPads":{"Small":2,"Medium":2,"Large":3},"StationServices":["dock","rearm"]',
          ),
          _line('10:03:00Z', 'ColonisationConstructionDepot', market),
          _line('10:04:00Z', 'Undocked', market),
          _line('10:05:00Z', 'ColonisationConstructionDepot', market),
        ]) {
          log(first).writeAsStringSync(batch, mode: FileMode.append);
          await visited.importJournals(journal);
        }
        final depot = (await visited.colonisation('F1'))!.depots.single;
        expect(depot.position, (
          body: 6,
          latitude: 42.712471,
          longitude: 162.028671,
        ));
        expect(depot.hasCoordinates, isTrue);
        expect(depot.distanceLs, 1143.134256);
        expect((depot.small, depot.medium, depot.large), (2, 2, 3));
        expect(depot.services, ['dock', 'rearm']);
        expect(
          depot.copyWith(plan: const FacilityData(parentId: 7)).hasCoordinates,
          isFalse,
        );
        expect((await visited.scans(42, 'F1')).stations, isEmpty);
      },
    );

    test(
      'replay backfills an existing site without a new depot report',
      () async {
        const market = ',"MarketID":7,"SystemAddress":42';
        const name = 'Planetary Construction Site: Shao Hub';
        final dock =
            _line(
              '10:02:00Z',
              'Docked',
              '$market,"StationName":"$name","StationType":"PlanetaryConstructionDepot"',
            ) +
            _line('10:03:00Z', 'ColonisationConstructionDepot', market);
        log(first).writeAsStringSync(_commander('10:00:00Z') + dock);
        await visited.importJournals(journal);
        expect(
          (await visited.colonisation('F1'))!.depots.single.hasCoordinates,
          isFalse,
        );
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'ApproachSettlement',
                '$market,"Name":"$name","BodyID":6,"Latitude":0,"Longitude":0',
              ) +
              dock,
        );
        visited.importerVersion++;
        await visited.importJournals(journal);
        final site = (await visited.colonisation('F1'))!.depots.single;
        expect(site.parentId, 6);
        expect(site.hasCoordinates, isTrue);
      },
    );

    test('a depot keeps its star from a paired drop across live batches', () async {
      const site = 'Orbital Construction Site: Relay One';
      for (final batch in [
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'SupercruiseDestinationDrop',
              ',"MarketID":7,"Type":"$site"',
            ),
        _line(
          '10:01:01Z',
          'SupercruiseExit',
          ',"SystemAddress":42,"BodyType":"Star","BodyID":0',
        ),
        _line(
          '10:02:00Z',
          'Docked',
          ',"SystemAddress":42,"MarketID":7,"StationName":"$site","StationType":"SpaceConstructionDepot"',
        ),
        _line('10:03:00Z', 'ColonisationConstructionDepot', ',"MarketID":7'),
      ]) {
        log(first).writeAsStringSync(batch, mode: FileMode.append);
        await visited.importJournals(journal);
      }
      final depot = (await visited.colonisation('F1'))!.depots.single;
      expect(depot.parentId, 0);
      expect((await visited.scans(42, 'F1')).stations, isEmpty);
      await visited.colonisation(
        'F1',
        edit: (t) => t.edit(7, const FacilityData(parentId: 3)),
      );
      await visited.close();
      log(first).writeAsStringSync(
        _line('10:04:00Z', 'ColonisationConstructionDepot', ',"MarketID":7'),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect((await visited.colonisation('F1'))!.depots.single.parentId, 3);
      log(first).writeAsStringSync(
        _line(
          '10:05:00Z',
          'Location',
          ',"MarketID":7,"StationName":"$site","SystemAddress":42,"Docked":true,"BodyID":4,"BodyType":"Planet"',
        ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect((await visited.colonisation('F1'))!.depots.single.parentId, 4);
      await visited.colonisation(
        'F1',
        edit: (t) => t.edit(7, const FacilityData()),
      );
      expect(
        (await visited.colonisation('F1'))!.depots.single.parentId,
        isNull,
      );
    });

    Future<void> start({bool ship = false}) async {
      final name = ship
          ? r'$EXT_PANEL_ColonisationShip; Venture'
          : 'Orbital Construction Site: Relay One';
      log(first).writeAsStringSync(
        _commander('10:00:00Z') +
            _line(
              '10:01:00Z',
              'Docked',
              ',"StarSystem":"Kuang","SystemAddress":42,"MarketID":7,"StationName":"$name","StationType":"SpaceConstructionDepot"',
            ) +
            _line(
              '10:02:00Z',
              'ColonisationConstructionDepot',
              ',"MarketID":7',
            ),
      );
      await visited.importJournals(journal);
      await visited.colonisation(
        'F1',
        edit: (t) => t.edit(
          7,
          ship
              ? const FacilityData(type: 'Orbis', layout: 'Apollo', parentId: 3)
              : const FacilityData(
                  type: 'Installation',
                  subtype: 'Relay',
                  layout: 'Enodia',
                  parentId: 3,
                ),
        ),
      );
      log(first).writeAsStringSync(
        _line(
          '10:03:00Z',
          'ColonisationConstructionDepot',
          ',"MarketID":7,"ConstructionComplete":true',
        ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
      expect(
        (await visited.colonisation('F1'))!.depots.single.complete,
        isTrue,
      );
    }

    Future<void> see(
      int market,
      String type,
      String name, {
      int address = 42,
      String event = 'Docked',
      String extra = '',
    }) async {
      log(first).writeAsStringSync(
        _line(
          '10:04:00Z',
          event,
          ',"StarSystem":"Kuang","SystemAddress":$address,"MarketID":$market,"StationType":"$type","StationName":"$name"$extra',
        ),
        mode: FileMode.append,
      );
      await visited.importJournals(journal);
    }

    test(
      'only a same-system name match takes the plan, journal body wins',
      () async {
        await start();
        await see(88, 'Installation', 'Relay One', address: 99);
        expect((await visited.colonisation('F1'))!.depots, hasLength(1));
        await see(89, 'Installation', 'RELAY ONE', event: 'DockingGranted');
        expect((await visited.colonisation('F1'))!.depots, isEmpty);
        final station = (await visited.scans(42, 'F1')).stations.single;
        expect(station.subtype, 'Relay');
        expect(station.layout, 'Enodia');
        expect(station.parentId, 3);
        await see(
          89,
          'Installation',
          'Relay One',
          event: 'Location',
          extra: ',"Docked":true,"BodyType":"Planet","BodyID":5',
        );
        await see(89, 'Installation', 'Relay One');
        expect((await visited.scans(42, 'F1')).stations.single.parentId, 5);
      },
    );
    test(
      'a primary designation fills gaps without replacing prior edits',
      () async {
        await start(ship: true);
        await see(88, 'Outpost', 'Other', event: 'DockingGranted');
        await see(89, 'Orbis', 'Port');
        await visited.editFacility('F1', 89, {
          'layout': 'Artemis',
          'parentId': 0,
        });
        await visited.editFacility('F1', 89, {'primary': true});
        final station = (await visited.scans(
          42,
          'F1',
        )).stations.singleWhere((s) => s.primaryPort);
        expect(station.parentId, 0);
        expect(station.layout, 'Artemis');
        expect((await visited.colonisation('F1'))!.depots, isEmpty);
      },
    );

    test(
      'the primary port resolves only its own highest-tier link tie',
      () async {
        await start();
        for (final (id, type, body) in [
          (81, 'Dodec', 0),
          (82, 'Orbis', 0),
          (83, 'Bernal', 0),
          (84, 'Coriolis', 0),
          (85, 'CraterPort', 0),
          (86, 'CraterPort', 0),
          (87, 'Outpost', 1),
          (88, 'Outpost', 1),
        ]) {
          await see(id, type, 'Port $id');
          expect(
            await visited.editFacility('F1', id, {'parentId': body}),
            isTrue,
          );
        }
        Future<bool> choose(int market) =>
            visited.editFacility('F1', market, {'linkReceiver': true});
        Future<Set<int>> receivers() async => {
          for (final s in (await visited.scans(42, 'F1')).stations)
            if (s.linkReceiver) s.marketId,
        };
        expect(await visited.editFacility('F1', 84, {'primary': true}), isTrue);
        expect(await choose(84), isFalse);
        expect(await choose(85), isTrue);
        expect(await choose(87), isTrue);
        expect(await choose(81), isTrue);
        expect(await choose(82), isTrue);
        expect(await receivers(), {82, 85, 87});
        expect(await visited.editFacility('F1', 81, {'primary': true}), isTrue);
        expect(await receivers(), {85, 87});
        expect(await choose(81), isFalse);
        expect(await choose(82), isFalse);
        expect(await visited.editFacility('F1', 84, {'primary': true}), isTrue);
        expect(await choose(83), isTrue);
        await visited.editFacility('F1', 83, {'layout': 'Ocellus'});
        await visited.close();
        final db = await raw();
        await db.delete('journal_read');
        await db.close();
        await visited.importJournals(journal);
        expect(await receivers(), {83, 85, 87});
        final stations = (await visited.scans(42, 'F1')).stations;
        expect(stations.singleWhere((s) => s.primaryPort).marketId, 84);
        expect(stations.singleWhere((s) => s.marketId == 83).layout, 'Ocellus');
        await visited.editFacility('F1', 83, {'parentId': 2});
        expect(await receivers(), {85, 87});
        expect(await choose(83), isFalse);
        await visited.editFacility('F1', 85, {'linkReceiver': false});
        expect(await receivers(), {87});
        await see(
          87,
          'Outpost',
          'Port 87',
          event: 'Location',
          extra: ',"Docked":true,"BodyType":"Planet","BodyID":2',
        );
        expect(await receivers(), isEmpty);
      },
    );

    test(
      'a journal type correction drops incompatible layout details',
      () async {
        await start();
        await see(88, 'SurfaceStation', 'Relay One');
        final initial = (await visited.scans(42, 'F1')).stations.single;
        expect(initial.resolvedType, 'Installation');
        expect(initial.layout, 'Enodia');
        await see(88, 'Outpost', 'Relay One');
        final corrected = (await visited.scans(42, 'F1')).stations.single;
        expect(corrected.resolvedType, 'Outpost');
        expect(corrected.subtype, isNull);
        expect(corrected.layout, isNull);
        expect(corrected.parentId, 3);
      },
    );

    test(
      'manual station type survives restart until a specific journal type arrives',
      () async {
        await start();
        await see(88, 'Orbis', 'Example');
        Future<SystemStation> station() async =>
            (await visited.scans(42, 'F1')).stations.single;
        expect(
          await visited.editFacility('F1', 88, {
            'type': 'Dodec',
            'layout': 'Quint Truss',
            'primary': true,
          }),
          isTrue,
        );
        await visited.close();
        expect((await station()).resolvedType, 'Dodec');
        expect((await station()).layout, 'Quint Truss');
        expect(
          await visited.editFacility('F1', 88, {
            'type': 'Installation',
            'subtype': 'Relay',
            'layout': 'Enodia',
          }),
          isTrue,
        );
        await see(88, 'SurfaceStation', 'Example');
        expect((await station()).resolvedType, 'Installation');
        expect((await station()).primaryPort, isFalse);
        expect((await station()).subtype, 'Relay');
        await see(88, 'Orbis', 'Example');
        expect((await station()).resolvedType, 'Orbis');
        expect((await station()).layout, isNull);
        expect((await station()).subtype, isNull);
        expect(await visited.editFacility('F1', 88, {'primary': true}), isTrue);
        await see(88, 'Installation', 'Example');
        expect((await station()).primaryPort, isFalse);
      },
    );

    test(
      'station parents can be changed or cleared until observed again',
      () async {
        await start();
        Future<SystemStation> station() async =>
            (await visited.scans(42, 'F1')).stations.single;
        Future<void> land() => see(
          88,
          'CraterPort',
          'Port',
          event: 'Location',
          extra:
              ',"Docked":true,"BodyType":"Planet","BodyID":2,"Body":"Kuang 2"',
        );
        await land();
        expect((await station()).parentName, 'Kuang 2');
        expect(await visited.editFacility('F1', 88, {'parentId': 0}), isTrue);
        await visited.close();
        await see(88, 'CraterPort', 'Port');
        expect((await station()).parentId, 0);
        expect((await station()).parentName, isNull);
        await land();
        expect((await station()).parentId, 2);
        expect(
          await visited.editFacility('F1', 88, {'parentId': null}),
          isTrue,
        );
        expect((await station()).parentId, isNull);
        await land();
        expect((await station()).parentId, 2);
      },
    );

    test('only docking at the sole port assigns a completed ship', () async {
      await start(ship: true);
      await see(88, 'Installation', 'Relay');
      await see(89, 'Orbis', 'New Port', event: 'DockingRequested');
      expect((await visited.colonisation('F1'))!.depots, hasLength(1));
      await see(89, 'Orbis', 'New Port');
      final port = (await visited.scans(
        42,
        'F1',
      )).stations.singleWhere((s) => s.primaryPort);
      expect(port.marketId, 89);
      expect(port.layout, 'Apollo');
      expect((await visited.colonisation('F1'))!.depots, isEmpty);
    });
    test(
      'two candidates need a manual primary, with only one flag after replay',
      () async {
        await start(ship: true);
        await see(88, 'Outpost', 'Other', event: 'DockingGranted');
        await see(89, 'Orbis', 'Port');
        expect((await visited.colonisation('F1'))!.depots, hasLength(1));
        expect(await visited.editFacility('F1', 89, {'primary': true}), isTrue);
        expect((await visited.colonisation('F1'))!.depots, isEmpty);
        final station = (await visited.scans(
          42,
          'F1',
        )).stations.singleWhere((s) => s.primaryPort);
        expect(station.parentId, 3);
        expect(station.layout, 'Apollo');
        await visited.editFacility('F1', 88, {'primary': true});
        await visited.close();
        final db = await raw();
        await db.delete('journal_read');
        await db.close();
        await visited.importJournals(journal);
        expect((await visited.colonisation('F1'))!.depots, isEmpty);
        expect(
          (await visited.scans(
            42,
            'F1',
          )).stations.singleWhere((s) => s.primaryPort).marketId,
          88,
        );
      },
    );
  });
  group('migrations', () {
    test(
      'v14 adopts site preferences only for visited sites on replay',
      () async {
        await visited.openPath();
        await visited.close();
        final old = await raw();
        await restoreSchema14(old);
        await old.close();
        File('${dir.path}/colonisation.json').writeAsStringSync(
          '{"depots":[{"marketId":7,"updated":"2026-12-01T10:01:00Z","enabled":false}],'
          '"removed":{"8":"2026-12-01T10:15:00Z"}}',
        );
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _line(
                '10:01:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":7',
              ) +
              _line(
                '10:02:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":8',
              ) +
              _line('10:03:00Z', 'Commander', ',"FID":"F2","Name":"Second"') +
              _line(
                '10:04:00Z',
                'ColonisationConstructionDepot',
                ',"MarketID":9',
              ),
        );
        await visited.importJournals(journal);
        final firstSites = (await visited.colonisation('F1'))!;
        expect(firstSites.depots.single.enabled, isFalse);
        expect(firstSites.removed.keys, [8]);
        final secondSites = (await visited.colonisation('F2'))!;
        expect(secondSites.depots.single.marketId, 9);
        expect(secondSites.removed, isEmpty);
      },
    );

    test(
      'v15 preserves scans and resets the cursor to collect construction sites',
      () async {
        await visited.openPath();
        await visited.close();
        final old = await raw();
        try {
          await old.execute(
            'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
          );
          await old.execute("INSERT INTO commander(fid) VALUES('F1')");
          await old.execute(
            "INSERT INTO commander_system(commander_id,system_address,body_count,non_body_count) VALUES('F1',42,40,58)",
          );
          await old.execute(
            "INSERT INTO journal_read(id,file,offset) VALUES(1,'Journal.01.log',123)",
          );
          await old.setVersion(13);
        } finally {
          await old.close();
        }
        await visited.openPath();
        await visited.close();
        final db = await raw();
        try {
          final row = (await db.query('commander_system')).single;
          expect(row.containsKey('non_body_count'), isFalse);
          expect(row['body_count'], 40);
          expect(await db.query('journal_read'), isEmpty);
        } finally {
          await db.close();
        }
      },
    );

    test('a newer galaxy database stops startup before any writes', () async {
      final original = visitedSystemsFile;
      addTearDown(() => visitedSystemsFile = original);
      visitedSystemsFile = () => visited.databaseFile;
      log(
        first,
      ).writeAsStringSync(_commander('10:00:00Z') + _jump('10:01:00Z'));
      await visited.openPath();
      await visited.close();
      final db = await raw();
      final supported = await db.getVersion();
      final found = supported + 1;
      try {
        await db.rawQuery('PRAGMA journal_mode = DELETE');
        await db.setVersion(found);
      } finally {
        await db.close();
      }

      final before = await visited.databaseFile.readAsBytes();
      final incompatible = isA<GalaxySchemaTooNew>()
          .having((error) => error.found, 'found', found)
          .having((error) => error.supported, 'supported', supported);
      await expectLater(
        VisitedSystems.checkSchemaAtStartup(),
        throwsA(incompatible),
      );
      await expectLater(
        VisitedSystems.importAtStartup(
          journal,
          onBytes: (_) => fail('The journal must not be imported'),
        ),
        throwsA(incompatible),
      );
      await expectLater(visited.openPath(), throwsA(incompatible));
      expect(await visited.databaseFile.readAsBytes(), orderedEquals(before));
    });

    test(
      'v15 resets the v10 cursor and imports earlier stations once at startup',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final original = visitedSystemsFile;
        addTearDown(() => visitedSystemsFile = original);
        visitedSystemsFile = () => visited.databaseFile;
        const stationSchema =
            "SELECT name, sql FROM sqlite_schema "
            "WHERE tbl_name IN ('station', 'journal_read') ORDER BY name";
        log(first).writeAsStringSync(
          _commander('10:00:00Z') +
              _jump('10:00:01Z') +
              _line(
                '10:00:02Z',
                'Docked',
                ',"StationName":"Port","MarketID":42,"StationType":"Orbis"',
              ),
        );
        const second = 'Journal.2026-12-01T110000.01.log';
        log(second).writeAsStringSync(_commander('11:00:00Z'));
        visited.importerVersion = 2;
        await visited.importJournals(journal);
        await visited.close();
        final db = await raw();
        late final List<Map<String, Object?>> expected;
        try {
          expected = await db.rawQuery(stationSchema);
          expect((await db.query('journal_read')).single['file'], second);
          await db.execute('DROP TABLE station');
          await db.execute(
            'ALTER TABLE journal_read DROP COLUMN encounter_context',
          );
          await db.execute(
            'ALTER TABLE journal_read DROP COLUMN station_hints',
          );
          await db.execute('ALTER TABLE journal_read DROP COLUMN station_drop');
          await db.execute(
            'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
          );
          await db.execute('PRAGMA user_version = 10');
        } finally {
          await db.close();
        }

        await visited.openPath();
        await visited.close();
        final upgraded = await raw();
        try {
          expect(await upgraded.getVersion(), VisitedSystems.schemaVersion);
          expect(await upgraded.rawQuery(stationSchema), expected);
          expect(await upgraded.query('journal_read'), isEmpty);
        } finally {
          await upgraded.close();
        }

        final version = await loadJournalImporterVersion();
        final progress = <JournalByteProgress>[];
        Future<int> start() => VisitedSystems.importAtStartup(
          journal,
          importerVersion: version,
          onBytes: progress.add,
        );
        await start();
        expect(progress.first.file, first);
        expect(progress.first.bytes, 0);
        expect(progress.last.files, 2);
        expect(await readBy(), version);
        final stations = (await visited.scans(_kuang, null)).stations;
        expect(stations.single.marketId, 42);
        await visited.close();
        progress.clear();
        await start();
        expect(progress, isEmpty);
      },
    );

    test(
      'v8 upgrades to the complete carrier schema and replays its journals',
      () async {
        final file = log(first)
          ..writeAsStringSync(
            _commander('10:00:00Z') +
                _line(
                  '10:01:00Z',
                  'CarrierStats',
                  ',"CarrierID":42,"SpaceUsage":{"ShipPacks":0,"ModulePacks":5}',
                ),
          );
        final cursor = {
          'id': 1,
          'file': first,
          'offset': file.lengthSync(),
          'commander_id': 'F1',
          'importer_version': 1,
        };
        const carrierSchema =
            "SELECT type, name, sql FROM sqlite_schema WHERE name GLOB 'fleet_carrier*' ORDER BY name";
        await visited.resSightings();
        await visited.close();
        final old = await raw();
        final created = await old.rawQuery(carrierSchema);
        try {
          for (final table in created.where((row) => row['type'] == 'table')) {
            await old.execute('DROP TABLE ${table['name']}');
          }
          await old.execute('INSERT INTO commander (fid) VALUES (?)', ['F1']);
          await old.insert('journal_read', cursor);
          await old.execute('DROP TABLE station');
          await old.execute(
            'ALTER TABLE journal_read DROP COLUMN encounter_context',
          );
          await old.execute(
            'ALTER TABLE journal_read DROP COLUMN station_hints',
          );
          await old.execute(
            'ALTER TABLE journal_read DROP COLUMN station_drop',
          );
          await old.execute(
            'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
          );
          await old.execute('PRAGMA user_version = 8');
        } finally {
          await old.close();
        }

        await visited.resSightings();
        await visited.close();
        final upgraded = await raw();
        try {
          expect(await upgraded.rawQuery('PRAGMA user_version'), [
            {'user_version': VisitedSystems.schemaVersion},
          ]);
          expect(await upgraded.rawQuery(carrierSchema), created);
          expect(await upgraded.query('journal_read'), isEmpty);
        } finally {
          await upgraded.close();
        }

        visited.importerVersion = 2;
        await visited.importJournals(journal);
        expect((await visited.fleetCarrier('F1'))?.modulePackSpace, 5);
        expect(await readBy(), 2);
      },
    );

    test('a new galaxy.db looks like one upgraded from version 7', () async {
      Future<Map<String, Set<String>>> columns(final Database db) async => {
        for (final t in await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%'",
        ))
          t['name']! as String: {
            for (final c in await db.rawQuery(
              'PRAGMA table_info(${t['name']})',
            ))
              c['name']! as String,
          },
      };
      await visited.resSightings();
      await visited.close();
      final fresh = await raw();
      final created = await columns(fresh);
      // Reproduce the version 7 schema.
      for (final table in [
        'station',
        'res',
        'fleet_carrier_order',
        'fleet_carrier_observation',
        'fleet_carrier_move',
        'fleet_carrier_history',
        'fleet_carrier_frontier',
        'fleet_carrier',
      ]) {
        await fresh.execute('DROP TABLE $table');
      }
      await fresh.execute(
        'ALTER TABLE journal_read DROP COLUMN encounter_context',
      );
      await fresh.execute('ALTER TABLE journal_read DROP COLUMN station_hints');
      await fresh.execute('ALTER TABLE journal_read DROP COLUMN station_drop');
      await fresh.execute('ALTER TABLE journal_read DROP COLUMN res_drop');
      await fresh.execute(
        'ALTER TABLE journal_read DROP COLUMN importer_version',
      );
      await fresh.execute(
        'ALTER TABLE journal_read DROP COLUMN full_read_started',
      );
      await fresh.execute('ALTER TABLE journal_read DROP COLUMN full_read_at');
      await fresh.execute(
        'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
      );
      await fresh.execute('PRAGMA user_version = 7');
      await fresh.close();

      await visited.resSightings();
      await visited.close();
      final upgraded = await raw();
      try {
        expect(await columns(upgraded), created);
        expect(
          (await upgraded.rawQuery('PRAGMA user_version')).single.values.single,
          VisitedSystems.schemaVersion,
        );
      } finally {
        await upgraded.close();
      }
    });
  });
}
