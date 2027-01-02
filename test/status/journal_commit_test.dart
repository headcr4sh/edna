import 'dart:convert' show jsonEncode, utf8;
import 'dart:io' show Directory, File, FileMode;

import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/player_journal/journal_log_file.dart'
    show JournalLineSplitter;
import 'package:edna/player_journal/journal_state.dart' show JournalState;
import 'package:edna/player_journal/player_journal_event_record_source.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/game_state_recorder.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

String _line(
  final String event, [
  final Map<String, Object?> fields = const {},
]) =>
    '${jsonEncode({'timestamp': '2026-12-31T10:00:00Z', 'event': event, ...fields})}\n';

String _jump(final int address) => _line('FSDJump', {
  'StarSystem': 'System $address',
  'SystemAddress': address,
  'StarPos': [address, 0, 0],
}).replaceFirst(':00:00Z', ':00:0${address}Z');

String _login([final String fid = 'F1']) =>
    _line('Commander', {'FID': fid, 'Name': 'Jameson'}) +
    _line('LoadGame', {'FID': fid, 'Commander': 'Jameson', 'Credits': 10});

/// A system claimed, and a construction site in it.
final _site =
    _line('ColonisationSystemClaim', {
      'StarSystem': 'Kuang',
      'SystemAddress': 42,
    }) +
    _line('Docked', {
      'StarSystem': 'Kuang',
      'SystemAddress': 42,
      'MarketID': 7,
      'StationName': 'Orbital Construction Site: Relay One',
      'StationType': 'SpaceConstructionDepot',
    }) +
    _line('ColonisationConstructionDepot', {
      'MarketID': 7,
      'ConstructionProgress': 0.5,
      'ResourcesRequired': [
        {'Name': r'$steel_name;', 'RequiredAmount': 10, 'ProvidedAmount': 1},
      ],
    });

final _missions = _line('Missions', {
  'Active': <Object?>[],
  'Failed': <Object?>[],
  'Complete': <Object?>[],
});
String _mission(final int id) =>
    _line('MissionAccepted', {'MissionID': id, 'Name': 'Mission_Courier'});

/// The journal position and the state of the game are saved together.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Directory journal;
  late VisitedSystems store;
  final session = SessionStorage();

  File log(final int hour) =>
      File('${journal.path}/Journal.2026-12-31T${hour}0000.01.log');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_journal_commit');
    journal = Directory('${dir.path}/journal')..createSync();
    store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    GameWatch.processCheck = () async => null;
  });
  tearDown(() async {
    session.clear();
    await store.close();
    dir.deleteSync(recursive: true);
  });

  /// What another connection sees: only what is committed.
  T committed<T>(final T Function(Database db) read) {
    final db = sqlite3.open('${dir.path}/galaxy.db');
    try {
      return read(db);
    } finally {
      db.close();
    }
  }

  (String, int)? position() => committed((db) {
    final row = db.select('SELECT file, offset FROM journal_read').firstOrNull;
    return row == null ? null : (row['file'] as String, row['offset'] as int);
  });
  List<int> visits() => committed(
    (db) => [
      for (final row in db.select(
        'SELECT system_address FROM visit ORDER BY at',
      ))
        row.values.single! as int,
    ],
  );
  List<int> missions() => committed(
    (db) => [
      for (final row in db.select('SELECT mission_id FROM commander_mission'))
        row.values.single! as int,
    ],
  );

  /// A session which has read [file] to [end].
  JournalState state(final File file, final int end) =>
      JournalState(position: (path: file.path, end: end));

  test('the importer goes just as far as the session', () async {
    final read = _login() + _jump(1);
    final file = log(10)..writeAsStringSync(read + _jump(2));
    await store.importJournals(journal, live: () => state(file, read.length));
    expect(position(), (file.uri.pathSegments.last, read.length));
    expect(visits(), [1]);

    await store.importJournals(
      journal,
      live: () => state(file, file.lengthSync()),
    );
    expect(position()!.$2, file.lengthSync());
    expect(visits(), [1, 2]);
  });

  test('neither is saved if one of them cannot be', () async {
    final file = log(10)..writeAsStringSync(_login() + _jump(1));
    final first = file.lengthSync();
    await store.importJournals(journal, live: () => state(file, first));
    file.writeAsStringSync(_jump(2), mode: FileMode.append);
    committed(
      (db) => db.execute(
        'CREATE TRIGGER broken BEFORE INSERT ON journal_read '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );
    JournalState next() => state(file, file.lengthSync());
    await store.importJournals(journal, live: next);
    expect(position()!.$2, first);
    expect(visits(), [1]);

    // Once it can be, nothing is missing.
    committed((db) => db.execute('DROP TRIGGER broken'));
    await store.importJournals(journal, live: next);
    expect(position()!.$2, file.lengthSync());
    expect(visits(), [1, 2]);
  });

  test('a session behind the position leaves it', () async {
    final file = log(10)..writeAsStringSync(_login() + _jump(1) + _jump(2));
    await store.importJournals(journal);
    final before = position();
    await store.importJournals(
      journal,
      live: () => state(file, _login().length),
    );
    expect(position(), before);
    expect(visits(), [1, 2]);
  });

  test('a newer file waits until the session gets to it', () async {
    final old = log(10)..writeAsStringSync(_login() + _jump(1));
    final next = log(11)..writeAsStringSync(_login() + _jump(2));
    await store.importJournals(
      journal,
      live: () => state(old, old.lengthSync()),
    );
    expect(visits(), [1]);
    expect(await store.lastFullRead(), isNull);
    // What was written to the old one last is not skipped.
    old.writeAsStringSync(_jump(3), mode: FileMode.append);
    await store.importJournals(
      journal,
      live: () => state(next, next.lengthSync()),
    );
    expect(position(), (next.uri.pathSegments.last, next.lengthSync()));
    expect(visits(), unorderedEquals([1, 2, 3]));
    expect(await store.lastFullRead(), isNotNull);
  });

  Future<void> until(final bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  /// Follows the journal as the app does.
  GameStateRecorder follow() {
    final recorder = GameStateRecorder(
      store: store,
      status: () => null,
      onStatus: (_) {},
    )..start();
    session.listenTo(
      LocalPlayerJournalEventRecordSource(
        journal,
        pollInterval: const Duration(milliseconds: 10),
        readCompanionFiles: false,
      ),
    );
    addTearDown(recorder.stop);
    return recorder;
  }

  List<int> shown() => [for (final m in session.missions) m.id];

  test('a journal which does not mention it shows what was saved', () async {
    log(10).writeAsStringSync(
      _login() +
          _missions +
          _mission(7) +
          _line('MarketSell', {'TotalSale': 90}),
    );
    follow();
    await until(() => !session.isLoading);
    expect(shown(), [7]);

    // The game was started again, up to its main menu.
    final next = log(11)..writeAsStringSync(_line('Fileheader', {'part': 1}));
    await store.close();
    follow();
    await until(() => !session.isLoading);
    expect(shown(), [7]);
    expect(session.cmdr?.name, 'Jameson');
    expect(session.cmdr?.credits, 100, reason: 'not those of the last login');
    expect(session.asOf, DateTime.utc(2026, 12, 31, 10));

    next.writeAsStringSync(_login() + _mission(8), mode: FileMode.append);
    await until(() => session.missions.length == 2);
    expect(shown(), [7, 8]);

    // Another commander has missions of their own; the first one keeps theirs.
    next.writeAsStringSync(_login('F2'), mode: FileMode.append);
    await until(() => session.missions.isEmpty);
    expect(session.cmdr?.fid, 'F2');
    expect(session.asOf, isNull);
    next.writeAsStringSync(_login(), mode: FileMode.append);
    await until(() => session.missions.isNotEmpty);
    expect(shown(), [7, 8]);
  });

  test('no journal at all shows what was saved', () async {
    final file = log(10)..writeAsStringSync(_login() + _mission(7));
    await store.importJournals(journal);
    await store.close();
    file.deleteSync();
    follow();
    await until(() => session.missions.isNotEmpty || !session.isLoading);
    expect(shown(), [7]);
    expect(session.isGameRunning, isFalse);
  });

  test('what cannot be saved is shown, and saved later', () async {
    final file = log(10)..writeAsStringSync(_login() + _mission(7));
    follow();
    await until(() => !session.isLoading);
    committed(
      (db) => db.execute(
        'CREATE TRIGGER broken BEFORE INSERT ON commander_mission '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );
    file.writeAsStringSync(_mission(8), mode: FileMode.append);
    await until(() => session.missions.length == 2);
    expect(missions(), [7]);
    committed((db) => db.execute('DROP TRIGGER broken'));
    file.writeAsStringSync(_mission(9), mode: FileMode.append);
    await until(() => session.missions.length == 3);
    expect(missions(), [7, 8, 9]);
    expect(position()!.$2, file.lengthSync());
  });

  test('without a database the session goes on', () async {
    Directory('${dir.path}/galaxy.db').createSync();
    final file = log(10)..writeAsStringSync(_login() + _mission(7));
    follow();
    await until(() => !session.isLoading);
    expect(shown(), [7]);
    file.writeAsStringSync(_mission(8), mode: FileMode.append);
    await until(() => session.missions.length == 2);
    expect(shown(), [7, 8]);
  });

  test('a broken event is left out', () async {
    final file = log(10)
      ..writeAsStringSync(
        _login() + _mission(7) + _line('MissionAccepted', {'MissionID': 'x'}),
      );
    file.writeAsStringSync(
      _line('Materials', {'Raw': 5, 'Encoded': 'x'}) + _mission(8),
      mode: FileMode.append,
    );
    await store.importJournals(journal);
    expect(missions(), [7, 8]);
    expect(position()!.$2, file.lengthSync());
  });

  test('the recorder saves a followed journal with its position', () async {
    final file = log(10)
      ..writeAsStringSync(_login() + _jump(1) + _missions + _mission(7));
    final recorder = GameStateRecorder(
      store: store,
      status: () => null,
      onStatus: (_) {},
    );
    final source = LocalPlayerJournalEventRecordSource(
      journal,
      pollInterval: const Duration(milliseconds: 10),
      readCompanionFiles: false,
    );
    addTearDown(recorder.stop);

    session.listenTo(source);
    recorder.start();
    await until(() => !session.isLoading);
    await recorder.commit();
    expect(position()!.$2, file.lengthSync());
    expect(visits(), [1]);
    expect(missions(), [7]);
    expect(session.missions.map((m) => m.id), [7]);

    // On another pilot's ship the position goes on, too. Half a line does not
    // count.
    file.writeAsStringSync(
      _mission(8) +
          _line('JoinACrew', {'Captain': 'Other', 'Telepresence': true}) +
          _jump(2),
      mode: FileMode.append,
    );
    final complete = file.lengthSync();
    file.writeAsStringSync('{"timestamp":', mode: FileMode.append);
    await until(() => session.journalState?.position?.end == complete);
    await recorder.commit();
    expect(position()!.$2, complete);
    expect(visits(), [1]);
    expect(missions(), [7, 8]);
    expect(session.missions.map((m) => m.id), [7, 8]);
  });

  test('the session lets go of what was saved before it started', () async {
    final file = log(10)..writeAsStringSync(_login() + _mission(7));
    await store.importJournals(journal);
    await store.close();
    final recorder = follow();
    await until(() => !session.isLoading);
    await recorder.commit();
    expect(position()!.$2, file.lengthSync());
    expect(session.journalState!.records, isEmpty);

    // What is not saved yet stays until it is.
    committed(
      (db) => db.execute(
        'CREATE TRIGGER broken BEFORE INSERT ON commander_mission '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );
    final saved = position();
    file.writeAsStringSync(_login() + _mission(8), mode: FileMode.append);
    await until(() => session.missions.length == 2);
    expect(session.journalState!.records, hasLength(3));
    expect(position(), saved);
    committed((db) => db.execute('DROP TRIGGER broken'));
    await recorder.commit();
    expect(missions(), [7, 8]);
    expect(session.journalState!.records, isEmpty);
  });

  test('a new career under the same Frontier ID begins with nothing', () async {
    String at(final int hour, final String lines) =>
        lines.replaceAll('T10:00:', 'T$hour:00:');
    Status status(final int hour) => Status.fromJson({
      'timestamp': '2026-12-31T$hour:30:00Z',
      'Flags': 16777216,
      'Fuel': {'FuelMain': hour},
    });
    log(10).writeAsStringSync(
      _login() +
          _jump(1) +
          _line('BuySuit', {
            'Name': 'UtilitySuit_Class1',
            'Price': 5,
            'SuitID': 42,
          }) +
          _line('CarrierStats', {
            'CarrierID': 3700,
            'Callsign': 'X7Z-B3L',
            'Name': 'OLD',
          }) +
          _line('CodexEntry', {'EntryID': 7, 'Name': 'x', 'SystemAddress': 1}) +
          _mission(7) +
          _site +
          _line('Shutdown'),
    );
    await store.importJournals(journal);
    await store.saveStatus('F1', status(10));
    final before = (await store.colonisation('F1'))!;
    expect(before.ownedSystems, {'42'});
    expect(before.depots.single.marketId, 7);
    await store.close();
    Map<String, List<Object?>> rows() => committed(
      (db) => {
        for (final (table, column) in const [
          ('commander', 'name'),
          ('commander_suit', 'suit_id'),
          ('commander_mission', 'mission_id'),
          ('commander_codex', 'entry_id'),
          ('fleet_carrier', 'callsign'),
          ('commander_status', 'fuel_main'),
          ('codex_find', 'entry_id'),
          ('visit', 'system_address'),
          ('game_session', 'credits'),
        ])
          table: [
            for (final row in db.select('SELECT $column FROM $table'))
              row[column],
          ],
      },
    );
    expect(rows(), {
      'commander': ['Jameson'],
      'commander_suit': [42],
      'commander_mission': [7],
      'commander_codex': [7],
      'fleet_carrier': ['X7Z-B3L'],
      'commander_status': [10],
      'codex_find': [7],
      'visit': [1],
      'game_session': [10],
    });

    log(11).writeAsStringSync(
      at(
        11,
        _line('NewCommander', {'FID': 'F1', 'Name': 'Fresh', 'Package': 'x'}) +
            _line('LoadGame', {
              'FID': 'F1',
              'Commander': 'Fresh',
              'Credits': 1000,
            }) +
            _mission(8),
      ),
    );
    await store.importJournals(journal);
    final after = {
      'commander': ['Fresh'],
      'commander_suit': <Object?>[],
      'commander_mission': [8],
      'commander_codex': <Object?>[],
      'fleet_carrier': [null],
      'commander_status': <Object?>[],
      'codex_find': <Object?>[],
      'visit': <Object?>[],
      'game_session': [1000],
    };
    expect(rows(), after);
    final reset = (await store.colonisation('F1'))!;
    expect(reset.ownedSystems, isEmpty);
    expect(reset.depots, isEmpty);
    expect(reset.claim, isNull);
    expect(await store.fleetCarrier('F1'), isNull);

    // The same from all journals at once; the status and a system marked by
    // hand are of the new one.
    await store.saveStatus('F1', status(11));
    await store.colonisation('F1', claim: (address: 44, claimed: true));
    await store.readJournalsAgain(journal, onBytes: (_) {});
    expect(rows(), {
      ...after,
      'commander_status': [11],
    });
    final again = (await store.colonisation('F1'))!;
    expect(again.ownedSystems, {'44'});
    expect(again.depots, isEmpty);
    expect(again.claim, isNull);
  });

  String career(int hour) => _line('NewCommander', {
    'FID': 'F1',
    'Name': 'Jameson',
    'Package': 'starter',
    'timestamp': '2026-12-31T$hour:00:00Z',
  });

  // The old importer had reached this byte offset before the player
  // planned a colony. Only a genuinely new save should destroy those edits.
  void upgrade(File file, int? offset) {
    committed((db) {
      db.execute(File('test/galaxy_map/schema_22.sql').readAsStringSync());
      db.execute("""
        DROP TABLE kept_state;
        DROP TABLE game_state;
        PRAGMA user_version=20;
        INSERT INTO commander(id,fid,name) VALUES(3,'F1','Jameson');
        INSERT INTO colony VALUES(101,3);
        INSERT INTO colony_slots VALUES(3,101,1,3,2);
        INSERT INTO planned_facility(commander_id,system_address,parent_id,name,type)
          VALUES(3,101,1,'My Plan','Outpost');
        INSERT INTO planned_demolition VALUES(3,101,9);
        INSERT INTO colony_blueprint(commander_id,system_address,name,created_at,updated_at,data)
          VALUES(3,101,'My Plan','2026-12-31T11:20:00Z','2026-12-31T11:20:00Z','{}');
      """);
      if (offset != null) {
        db.execute(
          'INSERT INTO journal_read(id,file,offset,commander_id,importer_version) VALUES(1,?,?,3,7)',
          [file.uri.pathSegments.last, offset],
        );
      }
    });
    store.importerVersion = 8;
  }

  void checkPlan({required bool kept}) => committed((db) {
    for (final table in [
      'colony',
      'colony_slots',
      'planned_facility',
      'planned_demolition',
      'colony_blueprint',
    ]) {
      expect(
        db.select("SELECT * FROM $table WHERE commander_id='F1'"),
        hasLength(kept ? 1 : 0),
        reason: table,
      );
    }
    expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    expect(
      db.select(
        "SELECT name FROM sqlite_master WHERE name='legacy_journal_cursor'",
      ),
      isEmpty,
    );
  });

  String sessionAt(int hour, int address) =>
      career(hour) +
      (_login() + _jump(address) + _mission(address)).replaceAll(
        'T10:',
        'T$hour:',
      );

  test(
    'schema 20 replay keeps plans through the exact old byte offset',
    () async {
      final file = log(10)
        ..writeAsStringSync(
          sessionAt(10, 1) +
              _line('Music', {'MusicTrack': 'Étoile ✨'}) +
              career(11),
        );
      upgrade(file, file.lengthSync());
      file.writeAsStringSync(
        (_login() + _jump(2) + _mission(2)).replaceAll('T10:', 'T11:'),
        mode: FileMode.append,
      );
      final oldFile = visitedSystemsFile;
      addTearDown(() => visitedSystemsFile = oldFile);
      visitedSystemsFile = () => File('${dir.path}/galaxy.db');
      await VisitedSystems.importAtStartup(
        journal,
        importerVersion: 8,
        onBytes: (_) {},
      );
      expect(visits(), [2]);
      expect(missions(), [2]);
      checkPlan(kept: true);
      await store.readJournalsAgain(journal, onBytes: (_) {});
      checkPlan(kept: true);
      file.writeAsStringSync(sessionAt(12, 3), mode: FileMode.append);
      await store.importJournals(journal);
      expect(visits(), [3]);
      checkPlan(kept: false);
    },
  );

  test('a later reset in the same block supersedes a historical one', () async {
    final file = log(10)
      ..writeAsStringSync(
        sessionAt(10, 1) +
            sessionAt(11, 2) +
            _line('Music', {'MusicTrack': '星' * 200}),
      );
    upgrade(file, file.lengthSync());
    file.writeAsStringSync(sessionAt(12, 3), mode: FileMode.append);
    await store.importJournals(journal);
    expect(visits(), [3]);
    checkPlan(kept: false);
  });

  test('the original migration cursor survives a stop between files', () async {
    // The old career gave up a claim. The player claimed the same system
    // manually in the new career, after the old importer handled the release.
    final first = log(10)
      ..writeAsStringSync(
        sessionAt(10, 1) +
            _line('ColonisationSystemClaimRelease', {'SystemAddress': 101}),
      );
    final next = log(11)..writeAsStringSync(sessionAt(11, 2));
    upgrade(next, next.lengthSync());
    await store.importJournals(
      journal,
      live: () => state(first, first.lengthSync()),
    );
    expect(visits(), [1]);
    expect(await store.lastFullRead(), isNull);
    await store.close();
    store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'))
      ..importerVersion = 8;
    await store.importJournals(journal);
    expect(visits(), [2]);
    expect(missions(), [2]);
    checkPlan(kept: true);
  });

  test(
    'live records respect the migration cursor even on a failed commit',
    () async {
      final file = log(10)
        ..writeAsStringSync(sessionAt(10, 1) + sessionAt(11, 2));
      upgrade(file, file.lengthSync());
      await store.openPath();
      committed(
        (db) => db.execute(
          "CREATE TRIGGER broken BEFORE INSERT ON journal_read BEGIN SELECT RAISE(ABORT, 'disk full'); END",
        ),
      );
      final recorder = follow();
      await until(() => !session.isLoading);
      expect(
        committed(
          (db) => db.select('SELECT * FROM legacy_journal_cursor').length,
        ),
        1,
      );
      committed((db) => db.execute('DROP TRIGGER broken'));
      await recorder.commit();
      expect(visits(), [2]);
      checkPlan(kept: true);
    },
  );

  test('legacy plans with no usable cursor survive the first replay', () async {
    final file = log(10)
      ..writeAsStringSync(sessionAt(10, 1) + sessionAt(11, 2));
    upgrade(file, null);
    await store.importJournals(journal);
    expect(visits(), [2]);
    checkPlan(kept: true);
  });

  test('a reset in one file drops only the old personal records', () async {
    log(10).writeAsStringSync(
      _login('F2') +
          _jump(3) +
          career(10) +
          _login() +
          _jump(1) +
          _mission(7) +
          _site +
          _line('Scan', {
            'BodyID': 3,
            'BodyName': 'System 1 3',
            'PlanetClass': 'Rocky body',
            'ScanType': 'Detailed',
            'SystemAddress': 1,
          }) +
          _line('SAAScanComplete', {
            'BodyID': 3,
            'SystemAddress': 1,
            'ProbesUsed': 3,
          }) +
          career(11) +
          (_login() + _jump(2) + _mission(8)).replaceAll('T10:', 'T11:'),
    );
    await store.importJournals(journal);
    void check() => committed((db) {
      expect(
        db
            .select(
              'SELECT commander_id, system_address FROM visit ORDER BY commander_id',
            )
            .rows,
        [
          ['F1', 2],
          ['F2', 3],
        ],
      );
      expect(db.select('SELECT * FROM commander_body'), isEmpty);
      expect(
        db.select('SELECT body_id FROM body WHERE system_address=1').rows,
        [
          [3],
        ],
      );
      expect(
        db.select('SELECT * FROM colony WHERE system_address=42'),
        isEmpty,
      );
      expect(db.select('SELECT * FROM construction_site'), isEmpty);
      expect(
        db
            .select("SELECT created_at FROM commander WHERE fid='F1'")
            .single
            .values
            .single,
        DateTime.utc(2026, 12, 31, 11).millisecondsSinceEpoch,
      );
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    });
    check();
    expect(missions(), [8]);
    await store.colonisation('F1', claim: (address: 44, claimed: true));
    await store.readJournalsAgain(journal, onBytes: (_) {});
    check();
    expect(missions(), [8]);
    expect((await store.colonisation('F1'))!.ownedSystems, {'44'});
  });

  test(
    'the live reader counts the first visit even in the same system',
    () async {
      final file = log(10)
        ..writeAsStringSync(career(10) + _login() + _jump(1) + _mission(7));
      final recorder = follow();
      await until(() => !session.isLoading && session.missions.isNotEmpty);
      expect(shown(), [7]);
      final next =
          career(11) +
          (_login() +
                  _jump(1).replaceFirst('FSDJump', 'Location') +
                  _mission(8))
              .replaceAll('T10:', 'T11:');
      file.writeAsStringSync(next, mode: FileMode.append);
      await until(
        () => session.journalState?.position?.end == file.lengthSync(),
      );
      await recorder.commit();
      expect(shown(), [8]);
      expect(visits(), [1]);
      expect(missions(), [8]);
    },
  );

  test('a failed career change rolls back the cascade and cursor', () async {
    final file = log(10)
      ..writeAsStringSync(career(10) + _login() + _jump(1) + _mission(9));
    await store.importJournals(journal);
    final oldPosition = position();
    committed(
      (db) => db.execute(
        "CREATE TRIGGER broken BEFORE INSERT ON journal_read BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );
    file.writeAsStringSync(
      career(11) + _login().replaceAll('T10:', 'T11:'),
      mode: FileMode.append,
    );
    await store.importJournals(journal);
    expect(position(), oldPosition);
    expect(visits(), [1]);
    expect(missions(), [9]);
    committed((db) => db.execute('DROP TRIGGER broken'));
    await store.importJournals(journal);
    expect(position()!.$2, file.lengthSync());
    expect(visits(), isEmpty);
    expect(missions(), isEmpty);
  });

  test(
    'a clear only deletes an identified career and leaves the cursor',
    () async {
      final file = log(10)..writeAsStringSync(career(10) + _login() + _jump(1));
      await store.importJournals(journal);
      file.writeAsStringSync(
        _line('ClearSavedGame', {'Name': 'Jameson'}),
        mode: FileMode.append,
      );
      await store.importJournals(journal);
      expect(visits(), [1]);
      file.writeAsStringSync(
        _line('ClearSavedGame', {
          'timestamp': '2026-12-31T11:00:00Z',
          'FID': 'F1',
          'Name': 'Jameson',
        }),
        mode: FileMode.append,
      );
      await store.importJournals(journal);
      expect(visits(), isEmpty);
      expect(position()!.$2, file.lengthSync());
      committed((db) {
        expect(db.select('SELECT * FROM commander'), isEmpty);
        expect(
          db
              .select('SELECT commander_id FROM journal_read')
              .single
              .values
              .single,
          isNull,
        );
        expect(db.select('SELECT address FROM system').single.values.single, 1);
      });
    },
  );

  test('the first log of a career read again keeps what is kept', () async {
    String at(final int hour, final String lines) =>
        lines.replaceAll('T10:00:', 'T$hour:00:');
    // Every complete set of journals begins like this.
    log(10).writeAsStringSync(
      _line('NewCommander', {'FID': 'F1', 'Name': 'Jameson', 'Package': 'x'}) +
          _login(),
    );
    final later = log(11)
      ..writeAsStringSync(
        at(
          11,
          _login() +
              _line('CodexEntry', {
                'EntryID': 7,
                'Name': 'x',
                'SystemAddress': 1,
              }) +
              _line('Location', {
                'StarSystem': 'Kuang',
                'SystemAddress': 42,
                'StarPos': [1, 2, 3],
                'Factions': [
                  {
                    'Name': 'Kuang Free',
                    'Influence': 0.5,
                    'FactionState': 'Boom',
                    'ActiveStates': [
                      {'State': 'Boom'},
                    ],
                  },
                ],
              }) +
              _site,
        ),
      );
    await store.importJournals(journal);
    await store.colonisation('F1', edit: (t) => t.setEnabled(7, false));
    await store.colonisation('F1', claim: (address: 43, claimed: true));
    Future<List<Object?>> kept() async {
      final state = (await store.colonisation('F1'))!;
      return [
        state.ownedSystems,
        [for (final site in state.depots) '${site.marketId} ${site.enabled}'],
        committed(
          (db) => [
            for (final table in const [
              'commander_codex',
              'commander_faction_visit',
            ])
              db.select('SELECT count(*) FROM $table').single.values.single,
          ],
        ),
      ];
    }

    final before = await kept();
    expect(before, [
      {'42', '43'},
      ['7 false'],
      [1, 1],
    ]);
    // What the journals no longer tell stays, and so does what was set by hand.
    later.deleteSync();
    await store.readJournalsAgain(journal, onBytes: (_) {});
    expect(await kept(), before);
  });

  test('lines tell where they end', () {
    final bytes = utf8.encode('{"a":"é"}\r\n\n{"b":"ü"}\n{"c":42}');
    for (final size in [1, 3, 100]) {
      final splitter = JournalLineSplitter(100);
      final lines = [
        for (var i = 0; i < bytes.length; i += size)
          for (final line in splitter.add(
            bytes.sublist(i, (i + size).clamp(0, bytes.length)),
          ))
            (line.text, line.end),
      ];
      expect(lines, [
        ('{"a":"é"}', 112),
        ('{"b":"ü"}', 124),
      ], reason: 'blocks of $size');
      // The last line is not complete.
      expect((splitter.end, splitter.position), (124, 100 + bytes.length));
    }
  });
}
