import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File, FileMode;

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

  /// What waits for its commander, by owner; `null` without the table.
  List<Object?>? waiting() {
    List<Object?>? keys;
    raw((db) {
      if (db.select("SELECT 1 FROM sqlite_master WHERE name = 'kept_state'")
          case final found when found.isNotEmpty) {
        keys = [
          for (final row in db.select('SELECT key FROM kept_state')) row['key'],
        ];
      }
    });
    return keys;
  }

  test('the files of version 21 are taken over, and left alone', () async {
    await store.openPath();
    await store.close();
    raw(
      (db) => db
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
    expect(waiting(), ['commander:Later']);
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
    expect(waiting(), isNull);
    raw((db) {
      expect(db.select('SELECT name FROM commander_codex').rows, [
        ['Fumarole'],
        ['Geyser'],
      ]);
      expect(db.select('SELECT * FROM commander_faction_visit'), hasLength(1));
    });
  });

  test('a normal start takes them over, too, without showPlayer', () async {
    final journals = Directory('${dir.path}/journals')..createSync();
    final log = File('${journals.path}/Journal.2026-03-01T100000.01.log')
      ..writeAsStringSync(
        '${jsonEncode({'timestamp': '2026-03-01T10:00:00Z', 'event': 'Commander', 'FID': 'F1', 'Name': 'Jameson'})}\n'
        '${jsonEncode({
          'timestamp': '2026-03-01T10:00:01Z',
          'event': 'Location',
          'StarSystem': 'Ross 23',
          'SystemAddress': 5,
          'StarPos': [1, 2, 3],
        })}\n',
      );
    await store.importJournals(journals);
    await store.close();
    Map<String, Object?> codex(final String name) => {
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
    };
    raw((db) {
      db.execute(
        'CREATE TABLE kept_state (owner TEXT NOT NULL, key TEXT NOT NULL, '
        'json BLOB NOT NULL, PRIMARY KEY (owner, key)) WITHOUT ROWID',
      );
      for (final (owner, key, json) in [
        ('codex', 'commander:Jameson', codex('Fumarole')),
        ('codex', 'commander:Later', codex('Geyser')),
        (
          'factions',
          'Ross 23',
          {
            'at': '2026-02-01T10:00:00.000Z',
            'states': {
              'Ross 23 Free': ['Boom'],
            },
          },
        ),
      ]) {
        db.execute('INSERT INTO kept_state VALUES (?, ?, jsonb(?))', [
          owner,
          key,
          jsonEncode(json),
        ]);
      }
    });
    PlayerState? shown;
    store = VisitedSystems(file: db)..onPlayer = (state, _) => shown = state;
    // Nothing new in the journal.
    await store.importJournals(journals);
    expect(shown!.codex.log.finds[7]!.name, 'Fumarole');
    expect((shown!.factions.toJson() as Map)['visits'], hasLength(1));
    expect(waiting(), ['commander:Later']);

    // Until they are in the game.
    log.writeAsStringSync(
      '${jsonEncode({'timestamp': '2026-03-01T11:00:00Z', 'event': 'Commander', 'FID': 'F2', 'Name': 'Later'})}\n',
      mode: FileMode.append,
    );
    await store.importJournals(journals);
    expect(shown!.codex.log.finds[7]!.name, 'Geyser');
    expect(waiting(), isNull);
  });

  test('legacy data belongs to the current career only', () async {
    final journals = Directory('${dir.path}/journals')..createSync();
    File('${journals.path}/Journal.2026-03-01T100000.01.log').writeAsStringSync(
      '${jsonEncode({'timestamp': '2026-03-01T10:00:00Z', 'event': 'NewCommander', 'FID': 'F1', 'Name': 'Jameson'})}\n'
      '${jsonEncode({
        'timestamp': '2026-03-01T10:01:00Z',
        'event': 'Location',
        'StarSystem': 'Sol',
        'SystemAddress': 5,
        'StarPos': [0, 0, 0],
      })}\n',
    );
    await store.importJournals(journals);
    await store.close();
    raw((db) {
      db.execute(
        'CREATE TABLE kept_state (owner TEXT, key TEXT, json BLOB, PRIMARY KEY (owner, key)) WITHOUT ROWID',
      );
      const old = '2026-01-01T11:00:00Z';
      const fresh = '2026-03-01T11:00:00Z';
      for (final (owner, key, json) in [
        (
          'codex',
          'commander:Jameson',
          {
            'logged': {
              for (final (id, at) in [('7', old), ('8', fresh)])
                id: {
                  'name': 'Fumarole',
                  'symbol': 's',
                  'system': 'Sol',
                  'first': at,
                  'last': at,
                  'regions': ['Inner Orion Spur'],
                },
            },
          },
        ),
        for (final system in ['Sol', 'Ross 23'])
          (
            'factions',
            system,
            {
              'at': old,
              'states': {
                'Free': ['Boom'],
              },
            },
          ),
      ]) {
        db.execute('INSERT INTO kept_state VALUES (?, ?, jsonb(?))', [
          owner,
          key,
          jsonEncode(json),
        ]);
      }
    });
    PlayerState? shown;
    store = VisitedSystems(file: db)..onPlayer = (state, _) => shown = state;
    await store.importJournals(journals);
    expect(shown!.codex.log.finds.keys, [8]);
    expect((shown!.factions.toJson() as Map)['visits'], isEmpty);
    expect(waiting(), ['Ross 23']);
  });

  test('a damaged file is no reason to fail', () async {
    File('${dir.path}/faction_states.json').writeAsStringSync('{nope');
    expect(await store.openPath(), isNotNull);
    await store.close();
    expect(waiting(), isNull);
  });
}
