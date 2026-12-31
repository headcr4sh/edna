import 'dart:convert' show jsonDecode;

import 'package:edna/player_state/player_state.dart';
import 'package:edna/player_state/player_states.dart';
import 'package:edna/player_state/state_table.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The tables of a [PlayerState] in `galaxy.db`. They are written in the
/// transaction which moves the position in the journal.
abstract final class PlayerStateStore {
  static Future<void> create(final DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS player_state (commander_id INTEGER '
      'PRIMARY KEY REFERENCES commander(id), built INTEGER, '
      'first_at INTEGER, last_at INTEGER)',
    );
    for (final (table, keys) in tables) {
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${table.name} ('
        'commander_id INTEGER NOT NULL REFERENCES commander(id), '
        '${[for (final key in keys) '$key INTEGER NOT NULL, '].join()}'
        '${[for (final column in table.columns.values) '$column, '].join()}'
        'PRIMARY KEY (${['commander_id', ...keys].join(', ')})) WITHOUT ROWID',
      );
    }
  }

  /// Takes over the fleets which versions before 23 saved as JSON: their
  /// journals may be gone.
  static Future<void> takeFleets(final DatabaseExecutor db) async {
    const old = 'galaxy_fleet';
    if ((await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = '$old'",
    )).isEmpty) {
      return;
    }
    final batch = db.batch();
    for (final row in await db.query(old)) {
      write(
        batch.execute,
        row['commander_id']! as int,
        PlayerState()
          ..takeOver(PlayerPart.fleet, jsonDecode(row['snapshot']! as String)),
      );
    }
    batch.execute('DROP TABLE $old');
    await batch.commit(noResult: true);
  }

  static final List<(StateTable, List<String>)> tables = [
    for (final table in PlayerState.tables) ...table.withKeys(),
  ];

  /// The states of all commanders; who played last is told by [current].
  static Future<PlayerStates> load(
    final DatabaseExecutor db, {
    final String? current,
    final (String, int)? position,
  }) async {
    final rows = <int, StateRows>{};
    for (final (table, keys) in tables) {
      final names = table.names(keys);
      for (final row in await db.query(table.name)) {
        final own = rows
            .putIfAbsent(row['commander_id']! as int, () => {})
            .putIfAbsent(table.name, () => {});
        own[[for (final key in keys) row[key]].join(',')] = [
          for (final name in names) row[name],
        ];
      }
    }
    return PlayerStates(
      commanders: {
        for (final row in await db.rawQuery(
          'SELECT s.*, c.fid, c.name FROM player_state s '
          'JOIN commander c ON c.id = s.commander_id',
        ))
          row['fid']! as String: PlayerState()
            ..restore(
              rows[row['commander_id']] ?? const {},
              name: row['name'] as String?,
              fid: row['fid']! as String,
            )
            ..built = row['built'] as int?
            ..first = _time(row['first_at'])
            ..last = _time(row['last_at']),
      },
      current: current,
      position: position,
    );
  }

  static DateTime? _time(final Object? at) =>
      at is int ? DateTime.fromMillisecondsSinceEpoch(at, isUtc: true) : null;

  /// Writes what changed in [state], for the commander with the row [id].
  /// `null` if nothing did; else to be told how the transaction ended.
  static StateChanges? write(
    final void Function(String sql, List<Object?> values) execute,
    final int id,
    final PlayerState state,
  ) {
    final changes = state.changes;
    if (changes == null) return null;
    execute(
      'INSERT OR REPLACE INTO player_state '
      '(commander_id, built, first_at, last_at) VALUES (?, ?, ?, ?)',
      [
        id,
        state.built,
        state.first?.millisecondsSinceEpoch,
        state.last?.millisecondsSinceEpoch,
      ],
    );
    for (final (sql, values) in changes.statements) {
      execute(sql, [id, ...values]);
    }
    return changes;
  }
}
