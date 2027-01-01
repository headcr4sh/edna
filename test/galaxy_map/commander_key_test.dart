import 'dart:io' show Directory, File;

import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('edna_commander_key'));
  tearDown(() => dir.deleteSync(recursive: true));

  File file(final String name) => File('${dir.path}/$name.db');

  Future<Database> upgraded(final String name) async {
    final store = VisitedSystems(file: () => file(name));
    await store.openPath();
    await store.close();
    final db = sqlite3.open(file(name).path);
    addTearDown(db.close);
    return db;
  }

  /// Every table with its columns, foreign keys and indexes.
  Map<String, Object?> schema(final Database db) => {
    for (final table in db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    ))
      table['name'] as String: [
        {
          for (final c in db.select('SELECT * FROM pragma_table_info(?)', [
            table['name'],
          ]))
            c['name']: [c['type'], c['notnull'], c['dflt_value'], c['pk']],
        },
        {
          for (final k in db.select(
            'SELECT * FROM pragma_foreign_key_list(?)',
            [table['name']],
          ))
            '${k['from']} > ${k['table']}.${k['to']} ${k['on_delete']}',
        },
        {
          for (final i in db.select('SELECT * FROM pragma_index_list(?)', [
            table['name'],
          ]))
            [
              i['origin'] == 'c' ? i['name'] : i['origin'],
              i['unique'],
              i['partial'],
              for (final c in db.select('SELECT * FROM pragma_index_info(?)', [
                i['name'],
              ]))
                c['name'],
            ].join(' '),
        },
      ],
  };

  test('every personal table cascades except the shared cursor', () async {
    final db = await upgraded('actions');
    final refs = db.select('''
      SELECT m.name AS name, f.on_delete AS action FROM sqlite_master m
      JOIN pragma_foreign_key_list(m.name) f
      WHERE m.type='table' AND f."table"='commander'
    ''');
    expect(refs, isNotEmpty);
    for (final ref in refs) {
      expect(
        ref['action'],
        ref['name'] == 'journal_read' ? 'SET NULL' : 'CASCADE',
        reason: ref['name'] as String,
      );
    }
    expect(
      db.select('''
      SELECT m.name FROM sqlite_master m JOIN pragma_table_info(m.name) c
      WHERE m.type='table' AND c.name='commander_id'
      AND NOT EXISTS (SELECT 1 FROM pragma_foreign_key_list(m.name) WHERE "table"='commander')
    '''),
      isEmpty,
    );
  });

  test('schema 33 keeps the cursor when deleting one commander', () async {
    final old = await upgraded('existing');
    old.execute('''
      PRAGMA foreign_keys = OFF;
      ALTER TABLE commander DROP COLUMN created_at;
      DROP TABLE journal_read;
      CREATE TABLE journal_read (id INTEGER PRIMARY KEY, file TEXT NOT NULL,
        offset INTEGER NOT NULL, commander_id TEXT REFERENCES commander(fid),
        importer_version INTEGER NOT NULL);
      DROP TABLE colony;
      CREATE TABLE colony(system_address INTEGER PRIMARY KEY,
        commander_id TEXT NOT NULL REFERENCES commander(fid), claimed_at INTEGER);
      INSERT INTO commander VALUES ('F1','One'),('F2','Two');
      INSERT INTO journal_read VALUES(1,'previous',94,'F1',8);
      INSERT INTO colony VALUES(1,'F1',1),(2,'F2',2);
      PRAGMA user_version=33;
    ''');
    final db = await upgraded('existing');
    db.execute("PRAGMA foreign_keys=ON; DELETE FROM commander WHERE fid='F1'");
    expect(
      db.select('SELECT file,offset,commander_id FROM journal_read').rows,
      [
        ['previous', 94, null],
      ],
    );
    expect(db.select('SELECT * FROM colony').rows, [
      [2, 'F2'],
    ]);
    expect(db.select('PRAGMA foreign_key_check'), isEmpty);
  });

  test('version 22 gets the Frontier ID as the key of commanders', () async {
    final old = sqlite3.open(file('old').path)
      ..execute(File('test/galaxy_map/schema_22.sql').readAsStringSync())
      ..execute('''
        INSERT INTO commander VALUES (3, 'F30', 'Jameson'), (7, 'F70', NULL);
        INSERT INTO system (address, name) VALUES (10, 'Lave');
        INSERT INTO visit VALUES (3, 10, 1), (7, 10, 2), (3, 10, 3);
        INSERT INTO body (system_address, body_id, kind, updated_at, rings,
            materials, composition, atmosphere_composition)
          VALUES (10, 1, 0, 1,
            '{"A Ring":{"Name":"A Ring","RingClass":"Icy","InnerRad":5}}',
            '{"iron":{"Name":"iron","Percent":20.5}}', '{"Ice":0.2,"Rock":0.8}',
            '{"Argon":{"Name":"Argon","Percent":99}}');
        INSERT INTO station (market_id, system_address, name, economies, services)
          VALUES (128, 10, 'Port',
            '[{"Name":"\$economy_Refinery;","Proportion":0.9},{"Name":"x"}]',
            '["dock","refuel"]');
        INSERT INTO commander_system (commander_id, system_address, body_count)
          VALUES (3, 10, 5), (7, 10, 6);
        INSERT INTO commander_body (commander_id, system_address, body_id)
          VALUES (7, 10, 1);
        INSERT INTO frontier_visit VALUES (7, 10);
        INSERT INTO fleet_carrier_order VALUES (4, 3, 42, 1, '{}'), (5, 3, 42, 1,
          '{"board":"commodity","kind":"setOrder","symbol":"gold","orders":[{"symbol":"gold","buy":true,"quantity":7,"price":9}]}');
        INSERT INTO fleet_carrier_observation VALUES (42, 1, 'bartender',
          '{"board":"bartender","kind":"snapshot","orders":[{"symbol":"a","quantity":1,"name":"A"}]}');
        INSERT INTO colony VALUES (10, 7);
        INSERT INTO planned_facility
          (id, commander_id, system_address, parent_id, name, type)
          VALUES (8, 7, 10, 1, 'Port', 'x'), (9, 7, 10, 1, 'Gone', 'x');
        DELETE FROM planned_facility WHERE id = 9;
        -- Of nobody: nothing in the way of the upgrade.
        INSERT INTO colony_slots VALUES (99, 10, 1, 1, 1);
        INSERT INTO game_state VALUES
          (3, 'status', '{"Flags":8,"Pips":[4,4,4]}', 1767175200000, 2),
          (3, 'mining', '{}', 1767175200000, 1);
        INSERT INTO kept_state VALUES ('frontier', 'visitedStars',
          '{"requestedAt":"2026-12-21T12:00:00.000","checkedAt":null}');
        PRAGMA user_version = 22;
      ''');
    old.close();
    final db = await upgraded('old');
    List<Object?> rows(final String sql) => db.select(sql).rows;

    expect(rows('SELECT * FROM commander ORDER BY fid'), [
      ['F30', 'Jameson', null],
      ['F70', null, null],
    ]);
    expect(rows('SELECT commander_id, at FROM visit ORDER BY at'), [
      ['F30', 1],
      ['F70', 2],
      ['F30', 3],
    ]);
    expect(
      rows('SELECT commander_id, body_count FROM commander_system ORDER BY 1'),
      [
        ['F30', 5],
        ['F70', 6],
      ],
    );
    for (final table in ['commander_body', 'frontier_visit', 'colony']) {
      expect(rows('SELECT commander_id FROM $table'), [
        ['F70'],
      ], reason: table);
    }
    expect(rows('SELECT id, commander_id FROM planned_facility'), [
      [8, 'F70'],
    ]);
    expect(
      rows("SELECT seq FROM sqlite_sequence WHERE name = 'planned_facility'"),
      [
        [9],
      ],
    );
    expect(rows('SELECT * FROM colony_slots'), isEmpty);
    // What was JSON in a cell.
    expect(rows('SELECT ice, rock, metal FROM body'), [
      [0.2, 0.8, null],
    ]);
    expect(rows('SELECT * FROM body_ring'), [
      [10, 1, 'A Ring', 'Icy', null, 5, null],
    ]);
    expect(rows('SELECT * FROM body_material'), [
      [10, 1, 'iron', 20.5],
    ]);
    expect(rows('SELECT * FROM body_gas'), [
      [10, 1, 'Argon', 99],
    ]);
    expect(rows('SELECT * FROM station_economy'), [
      [128, 0, r'$economy_Refinery;', null, 0.9],
    ]);
    expect(rows('SELECT * FROM station_service'), [
      [128, 0, 'dock'],
      [128, 1, 'refuel'],
    ]);
    expect(rows('SELECT * FROM fleet_carrier_order'), [
      [5, 'F30', 42, 1, 'commodity', 'setOrder', 'gold'],
    ]);
    expect(rows('SELECT * FROM fleet_carrier_order_item'), [
      [5, 0, 'gold', 1, 7, 9, null],
    ]);
    expect(rows('SELECT * FROM fleet_carrier_observation_item'), [
      [42, 1, 'bartender', 0, 'a', 0, 1, null, 'A'],
    ]);
    expect(
      rows(
        'SELECT commander_id, at, flags, pips_weapons FROM commander_status',
      ),
      [
        ['F30', '2025-12-31T10:00:00.000Z', 8, 4],
      ],
    );
    expect(rows('SELECT * FROM frontier_visit_request'), [
      [1, DateTime(2026, 12, 21, 12).millisecondsSinceEpoch, null],
    ]);
    expect(rows('PRAGMA foreign_key_check'), isEmpty);
    // Still says that the catalogue came from EDSM.
    // The marker exists only until the first full replay. This fixture has
    // plans but no cursor, so its marker contains no position.
    expect(rows('SELECT * FROM legacy_journal_cursor'), isEmpty);
    final now = schema(db)
      ..remove('edsm_catalogue')
      ..remove('legacy_journal_cursor');
    final fresh = schema(await upgraded('new'));
    expect(now.keys.toList(), fresh.keys.toList());
    for (final table in fresh.keys) {
      expect(now[table], fresh[table], reason: table);
    }
    db.execute("PRAGMA foreign_keys=ON; DELETE FROM commander WHERE fid='F30'");
    expect(rows('SELECT * FROM fleet_carrier_order_item'), isEmpty);
    expect(rows('SELECT commander_id FROM planned_facility'), [
      ['F70'],
    ]);
    db.execute("DELETE FROM commander WHERE fid='F70'");
    expect(rows('SELECT * FROM planned_facility'), isEmpty);
    expect(rows('SELECT * FROM body'), hasLength(1));
    expect(rows('PRAGMA foreign_key_check'), isEmpty);
  });
}
