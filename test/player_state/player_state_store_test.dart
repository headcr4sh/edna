import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File, FileMode;

import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

import 'player_journal_lines.dart';

/// The state of the commanders as the importer keeps it.
void main() {
  late Directory dir;
  late Directory journal;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_player_state');
    journal = Directory('${dir.path}/journal')..createSync();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File log(final int hour) =>
      File('${journal.path}/Journal.2026-12-31T${hour}0000.01.log');
  String text(final Iterable<Map<String, dynamic>> events) =>
      [for (final e in events) '${jsonEncode(e)}\n'].join();

  T read<T>(final String name, final T Function(Database db) query) {
    final db = sqlite3.open('${dir.path}/$name.db');
    try {
      return query(db);
    } finally {
      db.close();
    }
  }

  /// All rows of the tables of the state, by table.
  Map<String, List<List<Object?>>> rows(final String name) => read(
    name,
    (db) => {
      for (final table in db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND (name LIKE 'commander\\_%' ESCAPE '\\' OR name IN ('player_state', "
        "'game_session', 'credit_transaction', 'credit_transaction_item', "
        "'codex_find')) "
        "AND name NOT IN ('commander_system', 'commander_body', "
        "'commander_organism')",
      ))
        table['name'] as String: db
            .select('SELECT * FROM ${table['name']} ORDER BY 1, 2')
            .rows
            .map((r) => table['name'] == 'player_state' ? r.sublist(2) : r)
            .toList(),
    },
  );

  VisitedSystems open(final String name) =>
      VisitedSystems(file: () => File('${dir.path}/$name.db'));

  test('read bit by bit after restarts, the tables say the same', () async {
    final events = playerJournal();
    final file = log(10)..writeAsStringSync(text(events));
    final whole = open('whole');
    await whole.importJournals(journal);
    await whole.close();
    expect(rows('whole')['commander_mission'], hasLength(1));
    expect(rows('whole')['commander_locker'], hasLength(2));

    file.writeAsStringSync('');
    for (final event in events) {
      file.writeAsStringSync(text([event]), mode: FileMode.append);
      final store = open('bits');
      await store.importJournals(journal);
      await store.close();
    }
    expect(rows('bits'), rows('whole'));
  });

  test('reading all journals again makes the states anew', () async {
    log(10).writeAsStringSync(text(playerJournal()));
    log(11).writeAsStringSync(text(playerJournal('F2')));
    final store = open('again');
    await store.importJournals(journal);
    final before = rows('again');
    // Somebody whose journals are gone.
    read('again', (db) {
      db
        ..execute("INSERT INTO commander (fid, name) VALUES ('F9', 'Gone')")
        ..execute("INSERT INTO player_state (commander_id) VALUES ('F9')")
        ..execute(
          'INSERT INTO commander_material (commander_id, position, category, '
          "name, count) VALUES ('F9', 0, 0, 'iron', 7)",
        );
    });
    await store.close();
    final next = open('again');
    await next.readJournalsAgain(journal, onBytes: (_) {});
    await next.close();
    final after = rows('again');
    expect(after['commander_material']!.last, contains(7));
    after['commander_material']!.removeLast();
    after['player_state']!.removeLast();
    expect(after, before);
  });
}
