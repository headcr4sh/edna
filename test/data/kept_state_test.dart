import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/codex/codex_log.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/powerplay/faction_watch.dart';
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
        ..execute('PRAGMA user_version = 21'),
    );
    final factions = File('${dir.path}/faction_states.json')
      ..writeAsStringSync(
        jsonEncode({
          "Ross 23's Rest": {
            'at': '2026-02-01T10:00:00.000Z',
            'states': {
              'Ross 23 Free': ['Boom'],
            },
          },
        }),
      );
    File('${dir.path}/codex_log.json').writeAsStringSync(
      jsonEncode({
        'version': 2,
        'read': 'Journal.2026-01-01T100000.01.log',
        'commanders': {
          'Jameson': {
            'logged': {
              '7': {
                'symbol': 's',
                'name': 'Fumarole',
                'system': 'Sol',
                'first': '2026-01-01T11:00:00.000Z',
                'last': '2026-01-01T11:00:00.000Z',
                'regions': ['Inner Orion Spur'],
              },
            },
            'sold': <String, Object?>{},
          },
        },
      }),
    );
    store = VisitedSystems(file: db);

    final watch = FactionWatch(kept: store.kept('factions'));
    await watch.load();
    final changes = watch.apply({
      'timestamp': '2026-02-05T10:00:00Z',
      'event': 'FSDJump',
      'StarSystem': "Ross 23's Rest",
      'SystemAddress': 5,
      'Population': 1000,
      'Factions': [
        {'Name': 'Ross 23 Free', 'FactionState': 'War', 'Influence': 0.5},
      ],
    });
    expect(changes.single.started, ['War']);
    expect(changes.single.ended, ['Boom']);

    final codex = CodexTracker(kept: store.kept('codex'));
    await codex.load();
    codex.apply({'event': 'Commander', 'Name': 'Jameson'});
    expect(codex.log.finds.keys, [7]);
    // The journals read before are not read again.
    final journals = Directory('${dir.path}/journals')..createSync();
    for (final day in ['01', '02']) {
      File(
        '${journals.path}/Journal.2026-01-${day}T100000.01.log',
      ).writeAsStringSync('');
    }
    expect(await store.kept('codex').read(), contains('commander:Jameson'));
    expect((await store.kept('codex').read())['read'], {
      'version': 2,
      'file': 'Journal.2026-01-01T100000.01.log',
    });
    expect(await codex.readJournals(journals), isFalse);
    expect(factions.existsSync(), isTrue);
    expect(watch.kept, isNotNull);
    await watch.kept!.written;
  });

  test('a damaged file is no reason to fail', () async {
    File('${dir.path}/faction_states.json').writeAsStringSync('{nope');
    expect(await store.kept('factions').read(), isEmpty);
    await store.openPath();
  });
}
