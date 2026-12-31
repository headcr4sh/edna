import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/player_state/player_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

void main() {
  late Directory dir;
  late VisitedSystems store;
  File db() => File('${dir.path}/galaxy.db');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_kept_state');
    store = VisitedSystems(file: db);
  });
  tearDown(() async {
    await store.close();
    dir.deleteSync(recursive: true);
  });

  void raw(final void Function(Database db) run) {
    final connection = sqlite3.open(db().path);
    try {
      run(connection);
    } finally {
      connection.close();
    }
  }

  test('each owner keeps its own entries, and can forget them', () async {
    final a = store.kept('a')
      ..write('x', {'n': 1})
      ..write('y', [1, 2])
      ..write('x', {'n': 2});
    final b = store.kept('b')..write('x', 'other');
    await a.written;
    await b.written;
    a.write('y', null);
    expect(await a.read(), {
      'x': {'n': 2},
    });
    expect(await store.kept('b').read(), {'x': 'other'});
  });

  test('what cannot be written goes with the next change', () async {
    final kept = store.kept('a')..write('x', 1);
    await kept.written;
    raw(
      (db) => db.execute(
        'CREATE TRIGGER broken BEFORE INSERT ON kept_state '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );
    kept.write('y', 2);
    await kept.written;
    expect(await kept.read(), {'x': 1});
    raw((db) => db.execute('DROP TRIGGER broken'));
    kept.write('z', 3);
    expect(await kept.read(), {'x': 1, 'y': 2, 'z': 3});
  });

  test('what could not be read is not replaced', () async {
    final kept = store.kept('a')..write('x', 'all');
    await kept.written;
    raw((db) => db.execute('ALTER TABLE kept_state RENAME TO away'));
    expect(await kept.read(), isEmpty);
    raw((db) => db.execute('ALTER TABLE away RENAME TO kept_state'));
    kept.write('x', 'less');
    await kept.written;
    expect(await kept.read(), {'x': 'all'});
    kept.write('x', 'more');
    expect(await kept.read(), {'x': 'more'});
  });

  test('the files of version 21 are taken over, and left alone', () async {
    await store.openPath();
    await store.close();
    raw(
      (db) => db
        ..execute('DROP TABLE kept_state')
        ..execute("INSERT INTO system (address, name) VALUES (5, 'Ross 23')")
        ..execute("INSERT INTO commander (fid, name) VALUES ('F1', 'Jameson')")
        ..execute(
          'INSERT INTO journal_read (id, file, offset, commander_id) '
          "VALUES (1, 'Journal.2026-01-01T100000.01.log', 0, 'F1')",
        )
        ..execute('PRAGMA user_version = 21'),
    );
    final factions = File('${dir.path}/faction_states.json')
      ..writeAsStringSync(
        jsonEncode({
          'Ross 23': {
            'at': '2026-02-01T10:00:00.000Z',
            'states': {
              'Ross 23 Free': ['Boom'],
            },
          },
        }),
      );
    Map<String, Object?> log(final String name) => {
      'logged': {
        '7': {
          'symbol': 's',
          'name': name,
          'system': 'Sol',
          'first': '2026-01-01T11:00:00.000Z',
          'last': '2026-01-01T11:00:00.000Z',
          'regions': ['Inner Orion Spur'],
        },
      },
      'sold': <String, Object?>{},
    };
    File('${dir.path}/codex_log.json').writeAsStringSync(
      jsonEncode({
        'version': 2,
        'read': 'Journal.2026-01-01T100000.01.log',
        'commanders': {'Jameson': log('Fumarole'), 'Later': log('Geyser')},
      }),
    );
    PlayerState? shown;
    VisitedSystems open() => VisitedSystems(file: db)
      ..onPlayer = (state, _) {
        shown = state;
      };
    store = open();
    await store.showPlayer();
    expect(shown!.codex.log.finds[7]!.name, 'Fumarole');
    expect(shown!.factions.toJson(), {
      'visits': {
        '5': {
          'at': '2026-02-01T10:00:00.000Z',
          'states': {
            'Ross 23 Free': ['Boom'],
          },
        },
      },
    });
    // A commander nobody knows yet: their log waits.
    expect(await store.kept('codex').read(), contains('commander:Later'));
    expect(await store.kept('factions').read(), isEmpty);
    expect(factions.existsSync(), isTrue);

    // All journals read again: what is gone from them stays.
    await store.close();
    final journals = Directory('${dir.path}/journals')..createSync();
    File('${journals.path}/Journal.2026-03-01T100000.01.log').writeAsStringSync(
      '${jsonEncode({'timestamp': '2026-03-01T10:00:00Z', 'event': 'Commander', 'FID': 'F1', 'Name': 'Jameson'})}\n'
      '${jsonEncode({'timestamp': '2026-03-01T10:00:01Z', 'event': 'Commander', 'FID': 'F2', 'Name': 'Later'})}\n',
    );
    store = open()..importerVersion = 9;
    await store.importJournals(journals);
    await store.close();
    store = open();
    await store.showPlayer();
    expect(shown!.codex.log.finds[7]!.name, 'Geyser');
    expect(await store.kept('codex').read(), isEmpty);
    raw((db) {
      expect(db.select('SELECT name FROM commander_codex').rows, [
        ['Fumarole'],
        ['Geyser'],
      ]);
      expect(db.select('SELECT * FROM commander_faction_visit'), hasLength(1));
    });
  });

  test('a damaged file is no reason to fail', () async {
    File('${dir.path}/faction_states.json').writeAsStringSync('{nope');
    expect(await store.kept('factions').read(), isEmpty);
    await store.openPath();
  });
}
