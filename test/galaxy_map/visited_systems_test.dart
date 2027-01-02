import 'dart:async' show Completer;
import 'dart:io' show Directory, File, FileMode;

import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxyMap, GalaxySystem;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show OpenDatabaseOptions, databaseFactoryFfi, sqfliteFfiInit;

import 'catalogue_fixture.dart';
import 'live_journal.dart';

String _jump(
  final String time,
  final String system,
  final double x, {
  final String event = 'FSDJump',
}) =>
    '{"timestamp":"2026-12-01T$time","event":"$event","StarSystem":"$system",'
    '"SystemAddress":${1000000000 + x.round()},"StarPos":[$x,0.0,0.0]}\n';

String _location(final String time, final String system, final double x) =>
    '{"timestamp":"2026-12-01T$time","event":"Location","StarSystem":"$system",'
    '"SystemAddress":${1000000000 + x.round()},"StarPos":[$x,0.0,0.0]}\n';

String _commander(final String time, final String fid) =>
    '{"timestamp":"2026-12-01T$time","event":"Commander","FID":"$fid",'
    '"Name":"Cmdr $fid"}\n';

String _scan(final int id, {final int? address}) =>
    '{"timestamp":"2026-12-01T10:06:00Z","event":"Scan","BodyID":$id,'
    '${address != null ? '"SystemAddress":$address,' : ''}'
    '"BodyName":"Star $id","PlanetClass":"Rocky body","ScanType":"Detailed",'
    '"Radius":2200000}\n';

void main() {
  late Directory dir;
  late Directory journal;
  late VisitedSystems visited;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_visited');
    journal = Directory('${dir.path}/journal')..createSync();
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
  });
  tearDown(() async {
    await visited.close();
    dir.deleteSync(recursive: true);
  });

  File log(final String name) => File('${journal.path}/$name');

  test(
    'catalogue counts inserts without returning cells for an idle map',
    () async {
      const known = GalaxySystem(address: 1, name: 'Local', x: 1, y: 0, z: 0);
      const other = GalaxySystem(address: 2, name: 'Other', x: 100, y: 0, z: 0);
      await visited.upsertSystems([known]);
      final revision = visited.cellChanges.revision;
      final date = DateTime.utc(2026, 12, 15);
      final sectors = <int>{};
      CatalogueBatch block(List<GalaxySystem> systems) =>
          VisitedSystems.encodeCatalogueBatch(systems, seenSectors: sectors);
      await visited.importCatalogue(
        (write) async {
          expect(visited.cellChanges.hasCellListeners, isFalse);
          expect(
            await write([
              block([known, other, other]),
              block([other]),
            ]),
            [1, 0],
          );
          expect(visited.cellChanges.revision, revision + 1);
          expect(
            await write([
              block([known, other]),
            ]),
            [0],
          );
          expect(visited.cellChanges.revision, revision + 1);
        },
        date,
        cancelled: () => false,
        checkedAt: date,
      );
    },
  );

  test(
    'one catalogue transaction counts each block and publishes once',
    () async {
      final events = <Set<int>>[];
      final subscription = visited.cellChanges.stream.listen(events.add);
      addTearDown(subscription.cancel);
      final sectors = <int>{};
      CatalogueBatch block(List<GalaxySystem> systems) =>
          VisitedSystems.encodeCatalogueBatch(systems, seenSectors: sectors);
      const first = GalaxySystem(address: 1, name: 'First', x: 1, y: 0, z: 0);
      const duplicate = GalaxySystem(
        address: 1,
        name: 'Duplicate',
        x: 80,
        y: 0,
        z: 0,
      );
      const last = GalaxySystem(address: 2, name: 'Last', x: 160, y: 0, z: 0);
      final date = DateTime.utc(2026, 12, 15);
      await visited.importCatalogue(
        (write) async {
          final added = await write([
            block([first]),
            block([duplicate]),
            block([duplicate, last]),
          ]);
          expect(added, [1, 0, 1]);
        },
        date,
        cancelled: () => false,
        checkedAt: date,
      );
      expect((await visited.position(1))?.name, 'First');
      expect(events, [
        {galaxyCell(1, 0, 0), galaxyCell(160, 0, 0)},
      ]);
    },
  );

  test(
    'a failed catalogue write restores the shared writer for retry',
    () async {
      final db = await databaseFactoryFfi.openDatabase(
        await visited.openPath(),
      );
      await db.rawQuery('PRAGMA wal_autocheckpoint = 137');
      await db.execute(
        "CREATE TRIGGER reject BEFORE INSERT ON system WHEN NEW.address = 2 "
        "BEGIN SELECT RAISE(ABORT, 'test failure'); END",
      );
      const stars = [
        GalaxySystem(address: 1, name: 'First', x: 1, y: 0, z: 0),
        GalaxySystem(address: 2, name: 'Second', x: 2, y: 0, z: 0),
      ];
      final date = DateTime.utc(2026, 12, 15);
      // The failure in the second block must roll back the first as well.
      await expectLater(
        visited.importCatalogue(
          (write) async {
            await write([
              for (final star in stars)
                VisitedSystems.encodeCatalogueBatch([star], seenSectors: {}),
            ]);
          },
          date,
          cancelled: () => false,
          checkedAt: date,
        ),
        throwsA(isA<Exception>()),
      );
      expect(await visited.position(1), isNull);
      expect(await db.query('spansh_catalogue'), isEmpty);
      expect(
        (await db.rawQuery('PRAGMA wal_autocheckpoint')).single.values.single,
        137,
      );
      expect(
        (await db.rawQuery('PRAGMA database_list')).map((row) => row['name']),
        isNot(contains('catalogue')),
      );

      await db.execute('DROP TRIGGER reject');
      await importCatalogue(visited, stars);
      expect((await visited.position(2))?.name, 'Second');
    },
  );

  test(
    'scans read committed data while catalogue writes wait their turn',
    () async {
      const address = 1000000000;
      log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
        _commander('10:00:00Z', 'F1') +
            _location('10:00:01Z', 'Sol', 0) +
            _scan(1),
      );
      await visited.importJournals(journal);
      final db = await databaseFactoryFfi.openDatabase(
        await visited.openPath(),
      );
      final started = Completer<void>();
      final release = Completer<void>();
      final transaction = db.transaction((txn) async {
        await txn.rawUpdate(
          'UPDATE body SET name = ? WHERE system_address = ? AND body_id = 1',
          ['Updated', address],
        );
        started.complete();
        await release.future;
      });
      await started.future;
      // Keep a full 64-bit address through the bulk INSERT.
      const wide = 19919648686512641;
      final catalogue = importCatalogue(visited, const [
        GalaxySystem(address: address, name: 'External name', x: 1, y: 1, z: 1),
        GalaxySystem(address: wide, name: 'Imported', x: 2, y: 2, z: 2),
      ]);
      try {
        final scans = await visited
            .scans(address, 'F1')
            .timeout(const Duration(seconds: 3));
        expect(scans.bodies.single.name, 'Star 1');
        expect(scans.progress.single['BodyID'], 1);
      } finally {
        release.complete();
        await transaction;
        await catalogue;
      }
      expect(
        (await visited.scans(address, 'F1')).bodies.single.name,
        'Updated',
      );
      expect((await visited.position(address))!.name, 'Sol');
      expect((await visited.position(wide))!.name, 'Imported');
    },
  );

  test(
    'a position correction notifies both cells and a no-op notifies neither',
    () async {
      final events = <Set<int>>[];
      final subscription = visited.cellChanges.stream.listen(events.add);
      addTearDown(subscription.cancel);
      const original = GalaxySystem(name: 'Star', address: 1, x: 0, y: 0, z: 0);
      const moved = GalaxySystem(name: 'Star', address: 1, x: 80, y: 0, z: 0);
      await visited.upsertSystems([original]);
      await visited.insertExternalSystems([moved]);
      await visited.upsertSystems([moved]);
      await visited.upsertSystems([moved]);
      await Future<void>.delayed(Duration.zero);
      expect(events, [
        {galaxyCell(0, 0, 0)},
        {galaxyCell(0, 0, 0), galaxyCell(80, 0, 0)},
      ]);
    },
  );

  test('every log file is read, each visit kept with its commander', () async {
    log('Journal.2026-11-30T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') +
          _location('10:00:01Z', 'Sol', 0) +
          _jump('10:05:00Z', 'Alpha Centauri', 3) +
          // Logging in again where the player was is no visit.
          _location('10:06:00Z', 'Alpha Centauri', 3) +
          _jump('10:10:00Z', 'Sol', 0),
    );
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('11:00:00Z', 'F2') + _jump('11:05:00Z', 'Barnard\'s Star', 6),
    );
    final progress = <JournalImport>[];
    expect(await visited.importJournals(journal, progress: progress.add), 4);
    expect(progress.last, (done: 2, files: 2));

    final first = await visited.all(commander: 'F1');
    expect(first.map((s) => s.name), ['Sol', 'Alpha Centauri']);
    expect(first.first.visits, 2);
    expect((await visited.all(commander: 'F2')).single.name, "Barnard's Star");
    expect(await visited.all(), hasLength(3));
  });

  test(
    'how the commander got to a system is told by their last visit',
    () async {
      final taxi = _jump(
        '10:04:00Z',
        'Lave',
        9,
      ).replaceFirst('{', '{"Taxi":true,');
      log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
        _commander('10:00:00Z', 'F1') +
            _location('10:00:01Z', 'Sol', 0) +
            _jump('10:02:00Z', 'Diso', 3) +
            _jump('10:03:00Z', 'Leesti', 6) +
            taxi +
            _jump('10:05:00Z', 'Diso', 3, event: 'CarrierJump').replaceFirst(
              '{',
              '{"StationType":"FleetCarrier","StationName":"X7Z-B3L",',
            ),
      );
      await visited.importJournals(journal);
      expect(
        {for (final s in await visited.all()) s.name: s.transport},
        {'Diso': 'carrier', 'Lave': 'taxi', 'Leesti': 'ship', 'Sol': null},
      );
      final diso = (await visited.all()).first;
      expect(GalaxySystem.tryFromJson(diso.toJson())!.transport, 'carrier');
      expect(GalaxySystem.tryFromJson(diso.toJson())!.carrier, 'X7Z-B3L');
    },
  );

  test('last visit uses the destination address and the active FID', () async {
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') +
          _jump('10:01:00Z', 'Sol', 0) +
          _jump('10:02:00Z', 'Lave', 75) +
          _jump('10:03:00Z', 'Sol', 0, event: 'CarrierJump') +
          _jump('10:04:00Z', 'Lave', 75),
    );
    log('Journal.2026-12-01T110000.01.log').writeAsStringSync(
      _commander('11:00:00Z', 'F2') + _jump('11:01:00Z', 'Sol', 0),
    );
    await visited.importJournals(journal);
    expect(
      await visited.lastVisit(1000000000, 'F1'),
      DateTime.utc(2026, 12, 1, 10, 3),
    );
    expect(
      await visited.lastVisit(1000000000, 'F2'),
      DateTime.utc(2026, 12, 1, 11, 1),
    );
    expect(await visited.lastVisit(1000000075, 'F2'), isNull);
    expect(await visited.lastVisit(1000000000, 'unknown'), isNull);
  });

  test('a new session at the same address only refreshes the system', () async {
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Original', 0),
    );
    log('Journal.2026-12-01T110000.01.log').writeAsStringSync(
      _commander('11:00:00Z', 'F1') +
          _location('11:00:01Z', 'Renamed', 0.125) +
          _location('11:05:00Z', 'Lave', 75) +
          _jump('11:10:00Z', 'Lave', 75) +
          _jump('11:15:00Z', 'Lave', 75, event: 'CarrierJump'),
    );

    expect(await visited.importJournals(journal), 4);
    final systems = await visited.all(commander: 'F1');
    expect(systems.map((s) => (s.name, s.visits)), [
      ('Lave', 3),
      ('Renamed', 1),
    ]);
    expect(systems.last.x, 0.125);
    expect(systems.last.lastVisit, DateTime.utc(2026, 12, 1, 10, 5));
  });

  test(
    'telepresence preserves visits, scan context and fleet through restarts and parts',
    () async {
      const base = 'Journal.2026-12-01T100000';
      final file = log('$base.01.log')
        ..writeAsStringSync(
          '${_commander('10:00:00Z', 'F1')}'
          '${_location('10:00:01Z', 'Sol', 0)}'
          '{"event":"CarrierLocation","CarrierID":7,"StarSystem":"Sol","SystemAddress":1000000000}\n'
          '{"event":"JoinACrew","Telepresence":true}\n',
        );
      expect(await visited.importJournals(journal), 1);
      await visited.close();
      file.writeAsStringSync(
        '${_location('10:01:00Z', 'Remote', 1)}'
        '${_jump('10:02:00Z', 'Other', 2)}'
        '${_scan(1)}',
        mode: FileMode.append,
      );
      expect(
        await visited.importJournals(journal, live: () => readTo(file)),
        0,
      );
      await visited.close();
      log('$base.02.log').writeAsStringSync(
        '{"event":"Fileheader","part":2}\n'
        '${_jump('10:03:00Z', 'Another', 3, event: 'CarrierJump')}'
        '{"event":"Docked","MarketID":7,"StarSystem":"Another","SystemAddress":1000000003}\n'
        '{"event":"QuitACrew"}\n'
        '${_scan(2)}'
        '${_location('10:04:00Z', 'Sol', 0)}',
      );
      expect(await visited.importJournals(journal), 0);
      final sol = (await visited.all(commander: 'F1')).single;
      expect(sol.name, 'Sol');
      expect(sol.visits, 1);
      expect(sol.lastVisit, DateTime.utc(2026, 12, 1, 10, 0, 1));
      expect((await visited.scans(1000000000, 'F1')).bodies.single.id, 2);
      expect((await visited.fleetLocations('F1')).single.system, 'Sol');
    },
  );

  test(
    'physical crew and hosting still count after an interrupted join',
    () async {
      log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
        '${_commander('10:00:00Z', 'F1')}'
        '{"event":"JoinACrew","Telepresence":true}\n'
        '${_location('10:01:00Z', 'Remote', 1)}'
        '{"event":"LoadGame","FID":"F1"}\n'
        '${_location('10:02:00Z', 'Sol', 0)}'
        '{"event":"JoinACrew","Telepresence":false}\n'
        '{"timestamp":"2026-12-01T10:03:00Z","event":"FSDJump","Multicrew":true,'
        '"StarSystem":"Lave","SystemAddress":1000000075,"StarPos":[75,0,0]}\n'
        '{"event":"QuitACrew"}\n'
        '{"event":"CrewMemberJoins","Telepresence":true}\n'
        '${_jump('10:04:00Z', 'Diso', 72)}',
      );
      expect(await visited.importJournals(journal), 3);
      expect((await visited.all(commander: 'F1')).map((s) => s.name), [
        'Diso',
        'Lave',
        'Sol',
      ]);
    },
  );

  test('a restart after another commander preserves both histories', () async {
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') + _location('10:00:01Z', 'Sol', 0),
    );
    log('Journal.2026-12-01T110000.01.log').writeAsStringSync(
      _commander('11:00:00Z', 'F2') +
          _location('11:00:01Z', 'Sol', 0) +
          _jump('11:05:00Z', 'Lave', 75),
    );
    expect(await visited.importJournals(journal), 3);
    await visited.close();

    log('Journal.2026-12-01T120000.01.log').writeAsStringSync(
      _commander('12:00:00Z', 'F1') + _location('12:00:01Z', 'Sol', 0),
    );
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    expect(await visited.importJournals(journal), 0);
    final sol = (await visited.all(commander: 'F1')).single;
    expect(sol.visits, 1);
    expect(sol.lastVisit, DateTime.utc(2026, 12, 1, 10, 0, 1));
    expect((await visited.all(commander: 'F2')).map((s) => s.name), [
      'Lave',
      'Sol',
    ]);
  });

  test('only what was written since is read again', () async {
    final file = log('Journal.2026-12-01T100000.01.log')
      ..writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Sol', 0),
      );
    expect(await visited.importJournals(journal), 1);
    // The game writes on; its last line is not complete yet.
    file.writeAsStringSync(
      '${_jump('10:10:00Z', 'Lave', 75)}{"timestamp":"2026-12-01T10:1',
      mode: FileMode.append,
    );
    expect(await visited.importJournals(journal), 1);
    file.writeAsStringSync(
      '5:00Z","event":"FSDJump","StarSystem":"Diso",'
      '"SystemAddress":1000000072,"StarPos":[72,48,70]}\n',
      mode: FileMode.append,
    );
    // The commander of the file is remembered with how far it was read.
    expect(await visited.importJournals(journal), 1);
    expect((await visited.all(commander: 'F1')).map((s) => s.name), [
      'Diso',
      'Lave',
      'Sol',
    ]);

    // A new run reads nothing twice.
    await visited.close();
    expect(await visited.importJournals(journal), 0);
    expect(await visited.all(commander: 'F1'), hasLength(3));
  });

  test('Frontier\'s visited systems add to those of the journal', () async {
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Sol', 0),
    );
    expect(await visited.importJournals(journal), 1);
    await visited.upsertSystems([
      const GalaxySystem(address: 1000000075, name: 'Lave', x: 75, y: 0, z: 0),
    ]);
    final stored = await visited.storeFrontierVisits('F1', [
      1000000000,
      1000000075,
      99,
    ], DateTime(2026, 12, 21));
    expect((stored?.systems, stored?.newSystems), (3, 2));
    expect(await visited.lastFrontierVisits(), stored);
    expect(await visited.visitHistory(1000000000, 'F1'), (
      lastVisit: DateTime.utc(2026, 12, 1, 10, 5),
      frontierVisit: true,
    ));
    expect(await visited.visitHistory(99, 'F1'), (
      lastVisit: null,
      frontierVisit: true,
    ));
    expect(await visited.visitHistory(99, 'F2'), (
      lastVisit: null,
      frontierVisit: false,
    ));
    // Sol once, with its arrival; Lave without; 99 has no position yet.
    expect(
      (await visited.all(commander: 'F1')).map((s) => (s.name, s.visits)),
      [('Sol', 1), ('Lave', null)],
    );
    expect(await visited.all(), hasLength(2));
  });

  test('the friends of old journals are kept, until the game removes '
      'them', () async {
    final original = visitedSystemsFile;
    addTearDown(() => visitedSystemsFile = original);
    visitedSystemsFile = () => visited.databaseFile;
    String friend(final String time, final String name, final String status) =>
        '{"timestamp":"2026-12-01T$time","event":"Friends",'
        '"Status":"$status","Name":"$name"}\n';
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') +
          friend('10:01:00Z', 'Ann', 'Online') +
          friend('10:01:00Z', 'Bob', 'Online') +
          _jump('10:05:00Z', 'Sol', 0) +
          friend('10:06:00Z', 'Bob', 'Lost'),
    );
    Future<List<String>> friends() async => [
      for (final f in await (await visited.commanders())!.friends()) f.name,
    ];
    await VisitedSystems.importAtStartup(journal, onBytes: (_) {});
    expect(await friends(), ['Ann']);
    await visited.readJournalsAgain(journal, onBytes: (_) {});
    expect(await friends(), ['Ann']);
  });

  test('startup measures file sizes but commits only complete lines', () async {
    const firstName = 'Journal.210103125647.01.log';
    const nextName = 'Journal.2026-12-01T120000.01.log';
    final first = log(firstName)
      ..writeAsStringSync(_commander('10:00:00Z', 'F1'));
    await visited.importJournals(journal);
    final offset = first.lengthSync();
    first.writeAsStringSync(
      _jump('10:01:00Z', 'Léon', 5),
      mode: FileMode.append,
    );
    final tail = first.lengthSync() - offset;
    final next = log(nextName)
      ..writeAsStringSync(
        _commander('12:00:00Z', 'F1') +
            '{"event":"Ignored","text":"🌑"}\r\n' * 8192 +
            _jump('12:01:00Z', 'Sol', 0),
      );
    final append = _jump('12:02:00Z', 'Lave', 75);
    next.writeAsStringSync(append.substring(0, 20), mode: FileMode.append);
    final total = tail + next.lengthSync();

    final updates = <JournalByteProgress>[];
    final added = await visited.importJournals(
      journal,
      onBytes: (p) {
        if (updates.isEmpty) {
          next.writeAsStringSync(append.substring(20), mode: FileMode.append);
        }
        updates.add(p);
      },
    );
    expect(added, 2);
    expect(updates.first, (
      file: firstName,
      index: 1,
      files: 2,
      bytes: 0,
      totalBytes: total,
    ));
    expect(updates.last, (
      file: nextName,
      index: 2,
      files: 2,
      bytes: total,
      totalBytes: total,
    ));
    expect(updates.firstWhere((p) => p.file == nextName).bytes, tail);
    expect(updates.any((p) => p.bytes > tail && p.bytes < total), isTrue);
    expect(updates.map((p) => p.bytes), isSorted<num>());
    expect(updates.map((p) => p.totalBytes), everyElement(total));

    updates.clear();
    expect(await visited.importJournals(journal, onBytes: updates.add), 1);
    expect(updates.first.totalBytes, append.length);
    expect(updates.last.bytes, append.length);
    updates.clear();
    expect(await visited.importJournals(journal, onBytes: updates.add), 0);
    expect(updates, isEmpty);
  });

  test(
    'startup reports each file and resumes a split CRLF on the live writer',
    () async {
      final original = visitedSystemsFile;
      addTearDown(() => visitedSystemsFile = original);
      visitedSystemsFile = () => visited.databaseFile;
      final first = log('Journal.2026-12-01T120000.01.log')
        ..writeAsStringSync(
          _commander('12:00:00Z', 'F1') +
              '{"event":"Ignored","text":"🌑"}\n' * 8192 +
              _jump('12:00:01Z', 'Sol', 0),
        );
      final jump = _jump('12:01:00Z', 'Lave', 75).trimRight();
      final next = log('Journal.2026-12-01T120000.02.log')
        ..writeAsStringSync('$jump\r');
      final updates = <JournalByteProgress>[];
      expect(
        await VisitedSystems.importAtStartup(journal, onBytes: updates.add),
        1,
      );
      final total = first.lengthSync() + next.lengthSync();
      expect(updates.map((p) => p.bytes), [0, first.lengthSync(), total]);
      expect(updates.map((p) => p.index), [1, 2, 2]);
      expect(updates.map((p) => p.totalBytes), everyElement(total));
      expect((await visited.all()).single.name, 'Sol');
      next.writeAsStringSync('\n', mode: FileMode.append);
      expect(await visited.importJournals(journal), 1);
      expect((await visited.all(commander: 'F1')).first.name, 'Lave');
      expect(await visited.importJournals(journal), 0);
    },
  );

  test('startup and live tail writes match a complete live replay', () async {
    final original = visitedSystemsFile;
    addTearDown(() => visitedSystemsFile = original);
    visitedSystemsFile = () => visited.databaseFile;
    const base = 'Journal.2026-12-01T100000';
    final jump = _jump('10:05:00Z', 'Lave', 75);
    log('$base.01.log').writeAsStringSync(
      '${_commander('10:00:00Z', 'F1')}'
      '${_location('10:00:01Z', 'Sol', 0)}'
      '{"event":"FSDTarget","Name":"Lave","SystemAddress":1000000075,"StarClass":"K"}\n'
      '$jump$jump'
      '{"event":"FSSDiscoveryScan","BodyCount":130,"Progress":0.5}\n'
      '${List.generate(129, (i) => _scan(i + 1)).join()}',
    );
    final tail = log('$base.02.log')
      ..writeAsStringSync(
        '${_location('10:07:00Z', 'Lave', 75)}'
        '{"event":"FSSBodySignals","BodyID":1,"Signals":[{"Type":"Biological","Count":2}]}\n'
        '{"event":"SAAScanComplete","BodyID":1,"ProbesUsed":3}\n'
        '{"event":"Scan","BodyID":1,"ScanType":"AutoScan","WasMapped":true}\n'
        '${_scan(130).trimRight()}',
      );
    expect(await VisitedSystems.importAtStartup(journal, onBytes: (_) {}), 2);
    expect((await visited.scans(1000000075, 'F1')).bodies, hasLength(129));
    tail.writeAsStringSync(
      '\n${_jump('10:08:00Z', 'Sol', 0, event: 'CarrierJump')}',
      mode: FileMode.append,
    );
    expect(await visited.importJournals(journal), 1);
    expect((await visited.scans(1000000075, 'F1')).bodies, hasLength(130));

    final replay = VisitedSystems(file: () => File('${dir.path}/replay.db'));
    addTearDown(replay.close);
    expect(await replay.importJournals(journal), 3);
    final actual = await databaseFactoryFfi.openDatabase(
      await visited.openPath(),
    );
    final expected = await databaseFactoryFfi.openDatabase(
      await replay.openPath(),
    );
    for (final table in [
      'commander',
      'system',
      'sector',
      'visit',
      'commander_fleet',
      'commander_ship',
      'body',
      'commander_system',
      'commander_body',
      'body_signal',
      'journal_read',
    ]) {
      // When a reading of every journal began and ended: times of day.
      final columns = table == 'journal_read'
          ? [
              for (final c in await actual.rawQuery(
                'PRAGMA table_info(journal_read)',
              ))
                if (!'${c['name']}'.startsWith('full_read_')) '${c['name']}',
            ]
          : null;
      expect(
        await actual.query(table, columns: columns),
        unorderedEquals(await expected.query(table, columns: columns)),
        reason: table,
      );
    }
    expect(await actual.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('startup retries a failed batch with all its commanders', () async {
    final original = visitedSystemsFile;
    addTearDown(() => visitedSystemsFile = original);
    visitedSystemsFile = () => visited.databaseFile;
    await visited.all();
    await visited.close();

    String fileName(int i) =>
        "Journal.2026-12-01T1000${i.toString().padLeft(2, '0')}.01.log";
    for (var i = 0; i < 52; i++) {
      final time = "10:00:${i.toString().padLeft(2, '0')}Z";
      log(fileName(i)).writeAsStringSync(
        _commander(time, i == 50 ? 'F2' : 'F1') +
            _jump(time, 'System $i', i.toDouble()),
      );
    }
    final db = await databaseFactoryFfi.openDatabase(
      visited.databaseFile.path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    await db.execute(
      "CREATE TRIGGER fail_last BEFORE INSERT ON journal_read "
      "WHEN NEW.file = '${fileName(51)}' BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    Future<int> run() =>
        VisitedSystems.importAtStartup(journal, onBytes: (_) {});
    expect(await run(), 50);
    expect((await db.query('journal_read')).single['file'], fileName(49));
    expect(await db.query('visit'), hasLength(50));
    expect((await db.query('player_state')).single['commander_id'], 'F1');

    await db.execute('DROP TRIGGER fail_last');
    expect(await run(), 2);
    expect(await db.query('visit'), hasLength(52));
    expect((await db.query('journal_read')).single['file'], fileName(51));
    final states = await db.query('player_state', orderBy: 'commander_id');
    expect(states.map((row) => row['commander_id']), ['F1', 'F2']);
    expect(
      states.last['last_at'],
      DateTime.utc(2026, 12, 1, 10, 0, 50).millisecondsSinceEpoch,
    );
    expect(await run(), 0);
  });

  test(
    'a failed startup cursor write rolls back the tail and retries from the saved offset',
    () async {
      final original = visitedSystemsFile;
      addTearDown(() => visitedSystemsFile = original);
      visitedSystemsFile = () => visited.databaseFile;
      final file = log('Journal.2026-12-01T100000.01.log')
        ..writeAsStringSync(
          _commander('10:00:00Z', 'F1') + _jump('10:01:00Z', 'Léon', 5),
        );
      expect(await visited.importJournals(journal), 1);
      await visited.close();
      final offset = file.lengthSync();
      file.writeAsStringSync(
        '${_scan(1)}${_jump('10:05:00Z', 'Lave', 75)}${_scan(2)}'
        '{"event":"JoinACrew","Telepresence":true}\n',
        mode: FileMode.append,
      );
      final db = await databaseFactoryFfi.openDatabase(
        visited.databaseFile.path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      addTearDown(db.close);
      await db.execute(
        'CREATE TRIGGER fail_cursor AFTER INSERT ON journal_read BEGIN '
        "SELECT RAISE(ABORT, 'cursor write failed'); END",
      );
      final updates = <JournalByteProgress>[];
      expect(
        await VisitedSystems.importAtStartup(journal, onBytes: updates.add),
        0,
      );
      expect(updates.last.bytes, 0);
      expect((await db.query('journal_read')).single['offset'], offset);
      expect((await db.query('journal_read')).single['telepresence'], 0);
      expect((await db.query('system')).single['name'], 'Léon');
      expect(await db.query('visit'), hasLength(1));
      expect(await db.query('body'), isEmpty);
      expect(await db.query('commander_body'), isEmpty);

      await db.execute('DROP TRIGGER fail_cursor');
      updates.clear();
      expect(
        await VisitedSystems.importAtStartup(journal, onBytes: updates.add),
        1,
      );
      expect(updates.last.bytes, file.lengthSync() - offset);
      expect((await db.query('journal_read')).single['telepresence'], 1);
      expect(
        (await db.query('journal_read')).single['offset'],
        file.lengthSync(),
      );
      expect((await visited.scans(1000000005, 'F1')).bodies.single.id, 1);
      expect((await visited.scans(1000000075, 'F1')).bodies.single.id, 2);
      expect(await visited.importJournals(journal), 0);
    },
  );

  test(
    'the block filter isolates records with nested keys and mixed line endings',
    () async {
      final file = log('Journal.2026-12-01T100000.01.log');
      final jump = _jump(
        '10:01:00Z',
        'Léon',
        5,
      ).replaceFirst('"event":', '"nested":{"event":"Scan"},"event" \t: ');
      file.writeAsStringSync(
        '${_commander('10:00:00Z', 'F1').trimRight()}\r'
        '${_location('10:00:01Z', 'Sol', 0).trimRight()}\r\n'
        '{"event":"FSDJump",bad JSON}\n'
        '{"event":"Ignored","nested":{"event":"FSDJump"}}\n'
        '$jump'
        '${_scan(1)}'
        '{"event":"Ignored"}\n',
      );
      expect(await visited.importJournals(journal), 2);
      expect((await visited.all()).map((s) => s.name), ['Léon', 'Sol']);
      expect((await visited.scans(1000000005, 'F1')).bodies.single.id, 1);
      expect(await visited.importJournals(journal), 0);
    },
  );

  test(
    'a journal record spanning multiple blocks keeps its UTF-8 bytes',
    () async {
      final name = 'Léon 🌑' * 18000;
      final file = log('Journal.2026-12-01T120000.01.log')
        ..writeAsStringSync(
          _commander('12:00:00Z', 'F1') +
              _jump('12:01:00Z', name, 12).trimRight(),
        );
      expect(await visited.importJournals(journal), 0);
      file.writeAsStringSync('\r\n', mode: FileMode.append);
      expect(await visited.importJournals(journal), 1);
      expect((await visited.all()).single.name, name);
      expect(await visited.importJournals(journal), 0);
    },
  );

  test('a short read leaves the journal cursor before the file', () async {
    final file = log('Journal.2026-12-01T100000.01.log');
    final commander = _commander('10:00:00Z', 'F1');
    final data = commander + _jump('10:01:00Z', 'Sol', 0);
    file.writeAsStringSync(data);
    final updates = <JournalByteProgress>[];
    expect(
      await visited.importJournals(
        journal,
        onBytes: (p) {
          updates.add(p);
          if (p.bytes == 0) file.writeAsStringSync(commander);
        },
      ),
      0,
    );
    expect(updates.single.bytes, 0);
    file.writeAsStringSync(data);
    expect(await visited.importJournals(journal, onBytes: updates.add), 1);
    expect(updates.last.totalBytes, data.length);
    expect(updates.last.bytes, data.length);
  });

  test(
    'a repeat visit notifies listeners after commit without touching cells',
    () async {
      final file = log('Journal.2026-12-01T100000.01.log')
        ..writeAsStringSync(
          _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Sol', 0),
        );
      await visited.importJournals(journal);
      final cells = <Set<int>>[];
      final subscription = visited.cellChanges.stream.listen(cells.add);
      addTearDown(subscription.cancel);
      final committed = visited.cellChanges.visits.first.then(
        (_) => visited.all(),
      );
      file.writeAsStringSync(
        _jump('10:10:00Z', 'Sol', 0),
        mode: FileMode.append,
      );
      expect(await visited.importJournals(journal), 1);
      expect((await committed).single.visits, 2);
      expect(cells, isEmpty);
    },
  );

  test(
    'jump targets preserve star classes across a restart before arrival',
    () async {
      final file = log('Journal.2026-12-01T100000.01.log')
        ..writeAsStringSync(
          '${_commander('10:00:00Z', 'F1')}'
          '{"event":"StartJump","JumpType":"Hyperspace","StarSystem":"First",'
          '"SystemAddress":1000000001,"StarClass":"K"}\n'
          '{"event":"FSDTarget","Name":"Next","SystemAddress":1000000002,'
          '"StarClass":"M"}\n',
        );
      expect(await visited.importJournals(journal), 0);
      expect(await visited.all(), isEmpty);
      await visited.close();

      file.writeAsStringSync(
        _jump('10:05:00Z', 'First', 1) + _jump('10:10:00Z', 'Next', 2),
        mode: FileMode.append,
      );
      expect(await visited.importJournals(journal), 2);
      var systems = await visited.all(commander: 'F1');
      expect(systems.map((system) => system.starClass), ['M', 'K']);
      expect(systems.map((system) => system.x), [2.0, 1.0]);

      file.writeAsStringSync(
        '{"event":"FSDTarget","Name":"Renamed","SystemAddress":1000000001,'
        '"StarClass":"A"}\n',
        mode: FileMode.append,
      );
      expect(await visited.importJournals(journal), 0);
      systems = await visited.all(commander: 'F1');
      expect(systems.last.name, 'Renamed');
      expect(systems.last.starClass, 'A');
      expect(systems.last.x, 1.0);
      expect(systems.last.visits, 1);
    },
  );

  test('a failed cursor write rolls back the entire journal file', () async {
    const firstName = 'Journal.2026-12-01T100000.01.log';
    const secondName = 'Journal.2026-12-01T110000.01.log';
    final first = log(firstName)
      ..writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Sol', 0),
      );
    final jump = _jump('11:05:00Z', 'Lave', 75);
    final second = log(secondName)
      ..writeAsStringSync(_commander('11:00:00Z', 'F2') + jump + jump);
    expect(await visited.all(), isEmpty);

    final db = await databaseFactoryFfi.openDatabase(
      '${dir.path}/galaxy.db',
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      // Inject the failure at the last write, after the system and visit.
      await db.execute(
        'CREATE TRIGGER fail_cursor AFTER INSERT ON journal_read '
        "WHEN NEW.file = '$secondName' BEGIN "
        "SELECT RAISE(ABORT, 'cursor write failed'); END",
      );
      final updates = <JournalByteProgress>[];
      expect(await visited.importJournals(journal, onBytes: updates.add), 1);
      expect(updates.last.bytes, first.lengthSync());
      expect(updates.last.bytes, lessThan(updates.last.totalBytes));
      expect((await visited.all()).single.name, 'Sol');
      expect(await db.query('system', columns: ['name']), [
        {'name': 'Sol'},
      ]);
      expect(await db.query('commander', columns: ['fid']), [
        {'fid': 'F1'},
      ]);
      expect(await db.query('journal_read', columns: ['file', 'offset']), [
        {'file': firstName, 'offset': first.lengthSync()},
      ]);

      await visited.close();
      await db.execute('DROP TRIGGER fail_cursor');
      expect(await visited.importJournals(journal), 1);
      expect((await visited.all(commander: 'F2')).single.name, 'Lave');
      expect(await db.query('journal_read', columns: ['file', 'offset']), [
        {'file': secondName, 'offset': second.lengthSync()},
      ]);
      expect(await visited.importJournals(journal), 0);
    } finally {
      await db.close();
    }
  });

  test(
    'the saved cursor uses journal time and part after moving the directory',
    () async {
      const oldName = 'Journal.161101103947.01.log';
      const latestName = 'Journal.2026-12-13T003205.01.log';
      log(oldName).writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:10:00Z', 'Old', 1),
      );
      log('Journal.210103125647.01.log').writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:20:00Z', 'Legacy', 2),
      );
      log(latestName).writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:30:00Z', 'New', 3),
      );
      expect(await visited.importJournals(journal), 3);
      await visited.close();
      journal = journal.renameSync('${dir.path}/moved-journal');

      // Both old files sort after the cursor if their names are compared as text.
      log(oldName).writeAsStringSync(
        _jump('10:35:00Z', 'Ignored', 4),
        mode: FileMode.append,
      );
      log('Journal.210103125647.02.log').writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:40:00Z', 'Copy', 5),
      );
      log(latestName).writeAsStringSync(
        _jump('10:45:00Z', 'Appended', 6),
        mode: FileMode.append,
      );
      log('Journal.2026-12-13T003205.02.log').writeAsStringSync(
        _location('10:46:00Z', 'Appended', 6) +
            _jump('10:50:00Z', 'Next part', 7),
      );
      final progress = <JournalImport>[];
      expect(await visited.importJournals(journal, progress: progress.add), 2);
      expect(progress, [(done: 1, files: 2), (done: 2, files: 2)]);
      expect((await visited.all(commander: 'F1')).map((s) => s.name), [
        'Next part',
        'Appended',
        'New',
        'Legacy',
        'Old',
      ]);
    },
  );

  test('version 22 rebuilds version 2 state from the journal', () async {
    sqfliteFfiInit();
    final old = await databaseFactoryFfi.openDatabase(
      '${dir.path}/galaxy.db',
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE system (name TEXT PRIMARY KEY, x REAL, y REAL, z REAL)',
          );
          await db.execute(
            'CREATE TABLE visit (commander TEXT, system TEXT, at INTEGER)',
          );
          await db.execute(
            'CREATE TABLE journal_read (file TEXT PRIMARY KEY, offset INTEGER, commander TEXT)',
          );
        },
      ),
    );
    const filename = 'Journal.2026-12-01T100000.01.log';
    final current = log(filename)
      ..writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Sol', 0),
      );
    await old.execute('INSERT INTO system VALUES (?, 0, 0, 0)', ['Old']);
    await old.execute('INSERT INTO visit VALUES (?, ?, 0)', ['F1', 'Old']);
    await old.execute('INSERT INTO journal_read VALUES (?, ?, ?)', [
      filename,
      current.lengthSync(),
      'F1',
    ]);
    await old.close();

    expect(await visited.importJournals(journal), 1);
    expect((await visited.all()).single.name, 'Sol');
    await visited.close();
    final upgraded = await databaseFactoryFfi.openDatabase(
      '${dir.path}/galaxy.db',
    );
    try {
      expect(
        (await upgraded.rawQuery('PRAGMA user_version')).single.values.single,
        VisitedSystems.schemaVersion,
      );
      expect(await upgraded.query('system', columns: ['name']), [
        {'name': 'Sol'},
      ]);
    } finally {
      await upgraded.close();
    }
  });

  test(
    'legacy scans follow arrivals across restarts and parts, never targets or another commander',
    () async {
      const sol = 1000000000;
      const remote = 9007199254740993;
      final file = log('Journal.2026-12-01T100000.01.log')
        ..writeAsStringSync(
          '${_commander('10:00:00Z', 'F1')}'
          '${_location('10:00:01Z', 'Sol', 0)}'
          '{"event":"FSDTarget","SystemAddress":42,"Name":"Next"}\n'
          '${_scan(1, address: remote)}',
        );
      final changes = <Set<int>>[];
      final subscription = visited.scanChanges.listen(changes.add);
      addTearDown(subscription.cancel);
      expect(await visited.importJournals(journal), 1);
      await visited.close();
      file.writeAsStringSync(_scan(2), mode: FileMode.append);
      log(
        'Journal.2026-12-01T100000.02.log',
      ).writeAsStringSync(_scan(3) + _commander('10:07:00Z', 'F2') + _scan(4));
      log(
        'Journal.2026-12-01T110000.01.log',
      ).writeAsStringSync(_scan(5) + _scan(6, address: sol));
      expect(
        await visited.importJournals(journal, live: () => readTo(file)),
        0,
      );
      expect((await visited.scans(sol, 'F1')).bodies.single.id, 2);
      final next = log('Journal.2026-12-01T110000.01.log');
      expect(
        await visited.importJournals(journal, live: () => readTo(next)),
        0,
      );
      expect(await visited.importJournals(journal), 0);
      expect(changes, [
        {remote},
        {sol},
        {sol},
        {sol},
      ]);
      final first = await visited.scans(sol, 'F1');
      expect(first.bodies.map((b) => b.id), unorderedEquals([2, 3, 6]));
      expect(
        first.progress
            .where((e) => e['event'] == 'BodyProgress' && e['Scanned'] == true)
            .map((e) => e['BodyID']),
        unorderedEquals([2, 3]),
      );
      expect((await visited.scans(sol, 'F2')).progress, isEmpty);
      expect((await visited.scans(sol, null)).progress, isEmpty);
      expect((await visited.scans(remote, 'F1')).bodies.single.id, 1);
      expect((await visited.scans(42, 'F1')).bodies, isEmpty);
    },
  );

  test(
    'a gap between parts cannot carry a stale scan address into the next part',
    () async {
      const old = 1000000000;
      const current = 1000000001;
      const base = 'Journal.2026-12-01T100000';
      log('$base.01.log').writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _location('10:00:01Z', 'Old', 0),
      );
      log('$base.02.log').writeAsStringSync(
        _commander('10:05:00Z', 'F2') + _location('10:05:01Z', 'Current', 1),
      );
      expect(await visited.importJournals(journal), 2);
      await visited.close();
      log('$base.04.log').writeAsStringSync(
        '${_commander('10:06:00Z', 'F2')}'
        '${_scan(1)}'
        '${_scan(-1, address: old)}'
        '{"event":"Scan","SystemAddress":$old}\n'
        '${_scan(2, address: current)}'
        '{"event":"Commander","Name":"Anonymous"}\n'
        '${_scan(3, address: current)}',
      );
      final changes = <Set<int>>[];
      final subscription = visited.scanChanges.listen(changes.add);
      addTearDown(subscription.cancel);
      expect(await visited.importJournals(journal), 0);
      expect((await visited.scans(old, 'F2')).bodies, isEmpty);
      final result = await visited.scans(current, 'F2');
      expect(result.bodies.map((b) => b.id), unorderedEquals([2, 3]));
      expect(result.progress.single['BodyID'], 2);
      expect((await visited.scans(current, 'F1')).progress, isEmpty);
      expect(changes, [
        {current},
      ]);
    },
  );

  for (final version in [3, 4]) {
    test('v$version catalogue and visits are discarded before replay', () async {
      const current = 'Journal.2026-12-01T100000.01.log';
      const address = 3309179996515;
      const name = 'Synuefe EN-H d11-96';
      final file = log(current)
        ..writeAsStringSync(
          '${_commander('10:00:00Z', 'F1')}'
          '{"timestamp":"2026-12-01T10:01:00Z","event":"Location",'
          '"StarSystem":"$name","SystemAddress":$address,"StarPos":[1,2,3]}\n'
          '${_scan(2)}',
        );

      sqfliteFfiInit();
      final path = visited.databaseFile.path;
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: (db, _) async {
            for (final sql in [
              'CREATE TABLE system (address INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE, '
                  'x REAL, y REAL, z REAL, cell INTEGER, star_class TEXT)',
              'CREATE INDEX system_name ON system (name)',
              'CREATE TABLE commander (id INTEGER PRIMARY KEY, fid TEXT NOT NULL UNIQUE, name TEXT)',
              'CREATE TABLE visit (commander_id INTEGER REFERENCES commander(id), '
                  'system_address INTEGER REFERENCES system(address), at INTEGER, '
                  'PRIMARY KEY (commander_id, system_address, at)) WITHOUT ROWID',
              'CREATE TABLE journal_read (id INTEGER PRIMARY KEY, file TEXT, offset INTEGER, '
                  'commander_id INTEGER, last_system_address INTEGER'
                  '${version == 4 ? ', scan_system_address INTEGER' : ''})',
              'CREATE TABLE edsm_catalogue (id INTEGER PRIMARY KEY, systems INTEGER, dump_of TEXT)',
              "INSERT INTO system VALUES ($address, 'Old', 1, 2, 3, 4, 'G')",
              "INSERT INTO system VALUES (42, 'EDSM', 2, 3, 4, 5, NULL)",
              "INSERT INTO edsm_catalogue VALUES (1, 2, '2026-12-01')",
              "INSERT INTO commander VALUES (7, 'F1', 'Latest name')",
              'INSERT INTO visit VALUES (7, $address, 123)',
              "INSERT INTO journal_read (id, file, offset) VALUES (1, '$current', ${file.lengthSync()})",
              if (version == 4)
                "INSERT INTO journal_read (id, file, offset) VALUES (2, '', 0)",
            ]) {
              await db.execute(sql);
            }
          },
        ),
      );
      await old.close();

      final db = await databaseFactoryFfi.openDatabase(
        await visited.openPath(),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        expect(
          (await db.rawQuery('PRAGMA user_version')).single.values.single,
          VisitedSystems.schemaVersion,
        );
        for (final table in [
          'system',
          'visit',
          'frontier_visit',
          'frontier_visit_import',
          'journal_read',
          'spansh_catalogue',
          'spansh_resume',
          'res',
        ]) {
          expect(await db.query(table), isEmpty, reason: table);
        }
        expect(await visited.importJournals(journal), 1);
        await visited.close();
        expect(await visited.importJournals(journal), 0);
        final star = (await visited.all(commander: 'F1')).single;
        expect((star.name, star.visits), (name, 1));
        expect((await visited.position(address))!.name, name);
        expect((await visited.scans(address, 'F1')).bodies.single.id, 2);
        expect((await db.query('system')).single['name'], isNull);
        expect((await db.query('sector')).single['name'], 'Synuefe');
        expect(await db.query('spansh_catalogue'), isEmpty);
        expect(
          (await db.query('journal_read')).single['offset'],
          file.lengthSync(),
        );
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        await db.close();
      }
    });
  }

  test(
    'the partial name index keeps only exact exceptions across all writers',
    () async {
      const address = 3309179996515;
      const canonical = GalaxySystem(
        address: address,
        name: 'Synuefe EN-H d11-96',
        x: 1,
        y: 2,
        z: 3,
      );
      const alternate = GalaxySystem(
        address: address,
        name: 'synuefe EN-H d11-96',
        x: 1,
        y: 2,
        z: 3,
      );
      final db = await databaseFactoryFfi.openDatabase(
        await visited.openPath(),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        final index = (await db.rawQuery(
          'PRAGMA index_list(system)',
        )).singleWhere((row) => row['name'] == 'system_name');
        expect(index['partial'], 1);
        expect(
          (await db.rawQuery('PRAGMA index_xinfo(system_name)')).first['coll'],
          'NOCASE',
        );
        await importCatalogue(visited, [canonical]);
        expect((await db.query('system')).single['name'], isNull);
        expect((await db.query('sector')).single['name'], 'Synuefe');
        expect((await visited.position(address))!.name, canonical.name);

        await visited.upsertSystems([alternate]);
        expect((await db.query('system')).single['name'], alternate.name);
        await visited.upsertSystems([canonical]);
        expect((await db.query('system')).single['name'], isNull);

        await db.delete('system');
        await db.delete('sector');
        await visited.insertExternalSystems([canonical]);
        expect((await db.query('system')).single['name'], isNull);
        expect((await db.query('sector')).single['name'], 'Synuefe');
        expect((await visited.position(address))!.name, canonical.name);
      } finally {
        await db.close();
      }
    },
  );

  test(
    'upserts keep visits by address and preserve known star classes',
    () async {
      final file = log('Journal.2026-12-01T100000.01.log')
        ..writeAsStringSync(
          _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Original', 0),
        );
      expect(await visited.importJournals(journal), 1);
      await visited.upsertSystems(const [
        GalaxySystem(
          address: 1000000000,
          name: 'Renamed',
          x: 4,
          y: 0,
          z: 0,
          starClass: 'M',
        ),
        GalaxySystem(address: 1000000001, name: 'Renamed', x: 1, y: 0, z: 0),
      ]);
      await visited.upsertSystems(const [
        GalaxySystem(address: 1000000000, name: 'New name', x: 8, y: 0, z: 0),
        GalaxySystem(
          address: 1000000000,
          name: 'New name',
          x: 8,
          y: 0,
          z: 0,
          starClass: '  ',
        ),
      ]);
      final prior = (await visited.all()).single;
      expect(prior.name, 'New name');
      expect(prior.x, 8);
      expect(prior.starClass, 'M');
      expect(prior.visits, 1);
      expect(prior.lastVisit, DateTime.utc(2026, 12, 1, 10, 5));

      file.writeAsStringSync(
        _jump('10:10:00Z', 'New name', 0) + _jump('10:15:00Z', 'New name', 1),
        mode: FileMode.append,
      );
      expect(await visited.importJournals(journal), 2);
      final after = await visited.all();
      expect(after.map((s) => s.address), [1000000001, 1000000000]);
      expect(after.last.starClass, 'M');
    },
  );

  test(
    'the complete visit history reaches the client beyond 5000 systems',
    () async {
      const count = 5001;
      final start = DateTime.utc(2026, 12, 1, 10);
      final entries = StringBuffer(_commander('10:00:00Z', 'F1'));
      for (var index = 0; index < count; index++) {
        final time = start.add(Duration(seconds: index + 1)).toIso8601String();
        entries.write(
          _jump(time.substring(11), 'System $index', index.toDouble()),
        );
      }
      log(
        'Journal.2026-12-01T100000.01.log',
      ).writeAsStringSync(entries.toString());
      expect(await visited.importJournals(journal), count);

      final map = GalaxyMap(visited: await visited.all(commander: 'F1'));
      final message = GameStateMessage(
        loading: false,
        running: true,
        status: Status.fromServer(
          online: true,
          flags: 0,
          flags2: 0,
          guiFocus: 0,
        ),
        journal: const {},
        galaxy: map.toJson(),
      );
      final received = GameStateMessage.tryDecode(message.encode())!;
      final systems = GalaxyMap.tryFromJson(received.galaxy)!.visited;
      expect(systems, hasLength(count));
      expect(systems.first.name, 'System 5000');
      expect(systems.last.name, 'System 0');
    },
  );

  test('a store which cannot be opened remembers nothing', () async {
    final broken = VisitedSystems(file: () => File(dir.path));
    expect(await broken.importJournals(journal), 0);
    expect(await broken.all(), isEmpty);
    await expectLater(broken.lastVisit(1000000000, 'F1'), throwsStateError);
  });
}
