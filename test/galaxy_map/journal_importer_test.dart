import 'dart:io' show Directory, File, FileMode, Platform, Process;

import 'package:edna/galaxy_map/journal_importer.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/mining/edtools_res.dart' show ResKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  test('only matching signals from the same visit resolve SurfaceStation', () async {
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
      expect({for (final s in stations) s.name: s.resolvedType}, {
        'Renamed': 'Dodec',
        'Elsewhere': null,
        'Unconfirmed': null,
      });
      visited.importerVersion++;
    }
  });

  test(
    'v12 preserves the cursor and later observations supersede station edits',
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
      expect(await readBy(), isNotNull);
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

  test(
    'swapping station names and replaying keeps each market',
    () async {
      String port(
        String time,
        String name,
        int market, [
        String details = '',
      ]) => _line(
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
    },
  );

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

  test('the app is version 4 of the importer', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await loadJournalImporterVersion(), 4);
  });

  group('migrations', () {
    test(
      'v14 drops old signal totals without losing scans or the journal cursor',
      () async {
        await visited.openPath();
        await visited.close();
        final old = await raw();
        try {
          await old.execute(
            'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
          );
          await old.execute("INSERT INTO commander(id,fid) VALUES(7,'F1')");
          await old.execute(
            'INSERT INTO commander_system(commander_id,system_address,body_count,non_body_count) VALUES(7,42,40,58)',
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
          expect((await db.query('journal_read')).single['offset'], 123);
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
      'v14 resets the v10 cursor and imports earlier stations once at startup',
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
          expect(await upgraded.getVersion(), 14);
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
          'commander_id': 7,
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
          await old.execute('INSERT INTO commander (id, fid) VALUES (7, ?)', [
            'F1',
          ]);
          await old.insert('journal_read', cursor);
          await old.execute('DROP TABLE station');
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
            {'user_version': 14},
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
          14,
        );
      } finally {
        await upgraded.close();
      }
    });
  });
}
