import 'dart:convert' show jsonDecode;

import 'package:edna/player_state/player_state.dart';
import 'package:edna/player_state/player_states.dart';
import 'package:edna/player_state/state_table.dart';
import 'package:edna/data/kept_state_store.dart' show KeptStateStore;
import 'package:edna/player_state/state_table_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseExecutor;

/// The tables of a [PlayerState] in `galaxy.db`. They are written in the
/// transaction which moves the position in the journal.
abstract final class PlayerStateStore {
  static Future<void> create(final DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS player_state (commander_id TEXT NOT NULL '
      'PRIMARY KEY REFERENCES commander(fid) ON DELETE CASCADE, built INTEGER, '
      'first_at INTEGER, last_at INTEGER)',
    );
    for (final table in PlayerState.tables) {
      await StateTableStore.create(db, table);
    }
  }

  /// Takes over the fleets which versions before 23 saved as JSON: their
  /// journals may be gone.
  static Future<void> takeFleets(final DatabaseExecutor db) async {
    const old = 'galaxy_fleet';
    if (!await StateTableStore.has(db, old, 'snapshot')) return;
    final batch = db.batch();
    for (final row in await db.query(old)) {
      write(
        batch.execute,
        row['commander_id']! as String,
        PlayerState()
          ..takeOver(PlayerPart.fleet, jsonDecode(row['snapshot']! as String)),
      );
    }
    batch.execute('DROP TABLE $old');
    await batch.commit(noResult: true);
  }

  /// Takes over the codex logs and the visits of [FactionWatch] which versions
  /// before 28 kept as JSON. A log whose commander the journal has not told of
  /// yet waits until it does. Returns whether any was taken over.
  static Future<bool> takeKept(
    final Database db,
    final PlayerStates players,
  ) async {
    if (!await KeptStateStore.exists(db)) return false;
    final kept = await db.rawQuery(
      'SELECT owner, key, json(json) AS json FROM kept_state '
      "WHERE owner IN ('codex', 'factions')",
    );
    if (kept.isEmpty) return false;
    final commanders = await db.query('commander');
    final taken = <String, PlayerState>{};
    final done = <Map<String, Object?>>[];
    void take(final Map<String, Object?> to, final PlayerPart part, json) {
      final fid = to['fid']! as String;
      final state = taken[fid] = players.commanders[fid] ??= PlayerState();
      final start = players.createdAt[fid];
      // The legacy files are merged after the journal replay. They can still
      // contain entries from before the last reset, even under the same name.
      if (start != null && json is Map) {
        for (final key in const ['logged', 'sold', 'visits']) {
          if (json[key] case final Map<String, Object?> entries) {
            entries.removeWhere((_, entry) {
              if (entry is! Map) return true;
              final at = DateTime.tryParse('${entry['at'] ?? entry['first']}');
              return at == null || at.isBefore(start);
            });
          }
        }
      }
      state.takeOver(part, json);
    }

    final visits = <String, Object?>{};
    final current = commanders
        .where((c) => c['fid'] == players.current)
        .firstOrNull;
    for (final row in kept) {
      final key = row['key']! as String;
      if (row['owner'] == 'factions') {
        if (current == null) continue;
        final system = await db.rawQuery(
          'SELECT address FROM system WHERE name = ? LIMIT 1',
          [key],
        );
        if (system.isEmpty) continue;
        visits['${system.single['address']}'] = jsonDecode(
          row['json']! as String,
        );
      } else if (key.startsWith('commander:')) {
        final name = key.substring('commander:'.length);
        final to = commanders.where((c) => c['name'] == name).firstOrNull;
        if (to == null) continue;
        take(to, PlayerPart.codex, jsonDecode(row['json']! as String));
      }
      done.add(row);
    }
    if (visits.isNotEmpty) {
      take(current!, PlayerPart.factions, {'visits': visits});
    }
    final batch = db.batch();
    final changes = [
      for (final MapEntry(:key, :value) in taken.entries)
        ?write(batch.execute, key, value),
    ];
    for (final row in done) {
      batch.delete(
        'kept_state',
        where: 'owner = ? AND key = ?',
        whereArgs: [row['owner'], row['key']],
      );
    }
    await batch.commit(noResult: true);
    for (final change in changes) {
      change.saved();
    }
    await KeptStateStore.dropIfEmpty(db);
    return taken.isNotEmpty;
  }

  static final List<(StateTable, List<String>)> tables = [
    for (final table in PlayerState.tables) ...table.withKeys(),
  ];

  /// The states of all commanders; who played last is told by [current], or
  /// else by their last event.
  static Future<PlayerStates> load(
    final DatabaseExecutor db, {
    final String? current,
    final (String, int)? position,
  }) async {
    final rows = await StateTableStore.load(db, PlayerState.tables);
    final states = await db.rawQuery(
      'SELECT s.*, c.fid, c.name FROM player_state s '
      'JOIN commander c ON c.fid = s.commander_id ORDER BY s.last_at DESC',
    );
    return PlayerStates(
      createdAt: {
        for (final row in await db.query(
          'commander',
          columns: ['fid', 'created_at'],
          where: 'created_at IS NOT NULL',
        ))
          row['fid']! as String: _time(row['created_at'])!,
      },
      commanders: {
        for (final row in states)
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
      // The newest log names nobody while the game shows its main menu.
      current: current ?? states.firstOrNull?['fid'] as String?,
      position: position,
    );
  }

  static DateTime? _time(final Object? at) =>
      at is int ? DateTime.fromMillisecondsSinceEpoch(at, isUtc: true) : null;

  /// Writes what changed in [state], for the commander [fid].
  /// `null` if nothing did; else to be told how the transaction ended.
  static StateChanges? write(
    final void Function(String sql, List<Object?> values) execute,
    final String fid,
    final PlayerState state,
  ) {
    final changes = state.changes;
    if (changes == null) return null;
    execute(
      'INSERT OR REPLACE INTO player_state '
      '(commander_id, built, first_at, last_at) VALUES (?, ?, ?, ?)',
      [
        fid,
        state.built,
        state.first?.millisecondsSinceEpoch,
        state.last?.millisecondsSinceEpoch,
      ],
    );
    for (final (sql, values) in changes.statements) {
      execute(sql, [fid, ...values]);
    }
    return changes;
  }
}
