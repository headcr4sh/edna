import 'package:edna/codex/codex_find_store.dart';
import 'package:edna/earnings/session_history_store.dart';
import 'package:edna/player_state/player_state.dart';
import 'package:edna/player_state/state_table.dart';
import 'package:flutter_test/flutter_test.dart';

import 'player_journal_lines.dart';

/// The JSON of every part, and the rows it is saved as.
Map<PlayerPart, Object?> _all(final PlayerState state) => {
  for (final MapEntry(:key, :value) in state.parts.entries) key: value.toJson(),
};

/// A database: the rows the statements of [state] leave.
void _save(final PlayerState state, final StateRows rows) {
  final changes = state.changes;
  if (changes == null) return;
  for (final (sql, values) in changes.statements) {
    final table = RegExp(
      r'(?:INTO|FROM|UPDATE) (\w+)',
    ).firstMatch(sql)!.group(1)!;
    // Only added to, see `SessionLog` and `CodexTracker.takeFinds`.
    if ({...SessionHistoryStore.tables, CodexFindStore.table}.contains(table)) {
      continue;
    }
    final keys = [
      for (final top in PlayerState.tables)
        for (final (t, keys) in top.withKeys())
          if (t.name == table) keys.length,
    ].single;
    final key = values.take(keys).join(',');
    if (sql.startsWith('DELETE')) {
      expect(rows[table]!.remove(key), isNotNull);
    } else {
      rows.putIfAbsent(table, () => {})[key] = values;
    }
  }
  changes.saved();
}

void main() {
  final journal = playerJournal();

  test('stopped anywhere, the state goes on as if it had not', () {
    final straight = PlayerState();
    for (final event in journal) {
      straight.apply(event);
    }
    for (var stop = 0; stop <= journal.length; stop++) {
      final rows = <String, Map<String, List<Object?>>>{};
      final before = PlayerState();
      for (final event in journal.take(stop)) {
        before.apply(event);
        // What is saved bit by bit is the same as all at once.
        _save(before, rows);
      }
      final after = PlayerState()
        ..restore(
          rows,
          name: before.commander.commander?.name,
          fid: before.commander.commander?.fid,
        );
      expect(_all(after), _all(before), reason: 'restored after $stop');
      expect(after.changes, isNull);
      for (final event in journal.skip(stop)) {
        after.apply(event);
      }
      expect(_all(after), _all(straight), reason: 'stopped after $stop');
    }
  });

  test('every part has something to keep in this journal', () {
    final state = PlayerState();
    final told = <PlayerPart>{};
    for (final event in journal) {
      told.addAll(state.apply(event));
    }
    expect(told, PlayerPart.values.toSet());
  });

  test('only the rows which changed are written, and again if they failed', () {
    final state = PlayerState();
    for (final event in journal.take(3)) {
      state.apply(event);
    }
    state.changes!.saved();
    expect(state.changes, isNull);
    state.apply(journal.firstWhere((e) => e['event'] == 'MaterialCollected'));
    final first = state.changes!;
    expect(first.statements, hasLength(1));
    first.failed();
    expect('${state.changes!.statements}', '${first.statements}');
  });

  test('tables nest, and tell lists, maps and flags', () {
    const table = StateTable(
      'fleet',
      {'name': 'name TEXT', 'home.system': 'system TEXT', 'hot': 'hot BOOLEAN'},
      index: 'ship',
      children: [
        StateTable('module', {'': 'item TEXT'}, at: 'modules', index: 'slot'),
        StateTable(
          'price',
          {'#': 'station TEXT', '': 'price INTEGER'},
          at: 'prices',
          index: 'position',
        ),
      ],
    );
    final json = [
      {
        'name': 'A',
        'home': {'system': 'Sol'},
        'hot': false,
        'modules': ['fsd', 'thrusters'],
        'prices': {'Galileo': 5},
      },
      {'name': 'B', 'modules': <Object?>[], 'prices': <String, Object?>{}},
    ];
    final StateRows rows = {};
    table.encode(json, rows);
    expect(rows['fleet']!.values, [
      [0, 'A', 'Sol', 0],
      [1, 'B', null, null],
    ]);
    expect(table.withKeys().map((t) => t.$2), [
      ['ship'],
      ['ship', 'slot'],
      ['ship', 'position'],
    ]);
    expect(table.decode(rows), json);
  });
}
