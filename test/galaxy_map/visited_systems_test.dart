import 'dart:io' show Directory, File, FileMode;

import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxyMap, GalaxySystem;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show OpenDatabaseOptions, databaseFactoryFfi, sqfliteFfiInit;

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

  test('a restart after another commander preserves each v3 history', () async {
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

    // Older v3 imports already counted some logins as visits.
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/galaxy.db');
    try {
      await db.execute(
        'INSERT INTO visit SELECT commander_id, system_address, at + 60 '
        "FROM visit WHERE commander_id = (SELECT id FROM commander WHERE fid = 'F1')",
      );
    } finally {
      await db.close();
    }

    log('Journal.2026-12-01T120000.01.log').writeAsStringSync(
      _commander('12:00:00Z', 'F1') + _location('12:00:01Z', 'Sol', 0),
    );
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    expect(await visited.importJournals(journal), 0);
    final sol = (await visited.all(commander: 'F1')).single;
    expect(sol.visits, 2);
    expect(sol.lastVisit, DateTime.utc(2026, 12, 1, 10, 1, 1));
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
      expect(await visited.importJournals(journal), 1);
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

  test('version 3 rebuilds version 2 state from the journal', () async {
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
        3,
      );
      expect(await upgraded.query('system', columns: ['name']), [
        {'name': 'Sol'},
      ]);
    } finally {
      await upgraded.close();
    }
  });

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
  });
}
