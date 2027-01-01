import 'package:edna/player_state/state_table.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The rows of a [StateTable], and those below it, in `galaxy.db`: each
/// belongs to a commander.
abstract final class StateTableStore {
  static Future<void> create(
    final DatabaseExecutor db,
    final StateTable table,
  ) async {
    for (final (t, keys) in table.withKeys()) {
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${t.name} ('
        'commander_id TEXT NOT NULL REFERENCES commander(fid) ON DELETE CASCADE, '
        '${[for (final key in keys) '$key INTEGER NOT NULL, '].join()}'
        '${[for (final column in t.columns.values) '$column, '].join()}'
        'PRIMARY KEY (${['commander_id', ...keys].join(', ')})) WITHOUT ROWID',
      );
    }
  }

  /// The rows of each commander, or only of [commander].
  static Future<Map<String, StateRows>> load(
    final DatabaseExecutor db,
    final Iterable<StateTable> tables, {
    final String? commander,
  }) async {
    final rows = <String, StateRows>{};
    for (final table in tables) {
      for (final (t, keys) in table.withKeys()) {
        final names = t.names(keys);
        for (final row in await db.query(
          t.name,
          where: commander == null ? null : 'commander_id = ?',
          whereArgs: commander == null ? null : [commander],
        )) {
          final own = rows
              .putIfAbsent(row['commander_id']! as String, () => {})
              .putIfAbsent(t.name, () => {});
          own[[for (final key in keys) row[key]].join(',')] = [
            for (final name in names) row[name],
          ];
        }
      }
    }
    return rows;
  }

  /// Puts what [json] says in place of the rows of [commander].
  static void write(
    final void Function(String sql, List<Object?> values) execute,
    final String commander,
    final StateTable table,
    final Object? json,
  ) {
    delete(execute, table, commander);
    final StateRows rows = {};
    table.encode(json, rows);
    for (final (t, keys) in table.withKeys()) {
      final names = t.names(keys);
      final insert =
          'INSERT INTO ${t.name} (commander_id, ${names.join(', ')}) '
          'VALUES (?${', ?' * names.length})';
      for (final row in rows[t.name]?.values ?? const <List<Object?>>[]) {
        execute(insert, [commander, ...row]);
      }
    }
  }

  /// Deletes the rows of [commander], or of all.
  static void delete(
    final void Function(String sql, List<Object?> values) execute,
    final StateTable table, [
    final String? commander,
  ]) {
    for (final (t, _) in table.withKeys()) {
      execute(
        'DELETE FROM ${t.name}'
        '${commander == null ? '' : ' WHERE commander_id = ?'}',
        [?commander],
      );
    }
  }

  /// Adds the column [definition] to a [table] of an older version.
  static Future<void> addColumn(
    final DatabaseExecutor db,
    final String table,
    final String definition,
  ) async {
    if (await has(db, table, definition.split(' ').first)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $definition');
  }

  /// Whether [table] of an older version is there, with its [column].
  static Future<bool> has(
    final DatabaseExecutor db,
    final String table,
    final String column,
  ) async => (await db.rawQuery(
    'SELECT 1 FROM pragma_table_info(?) WHERE name = ?',
    [table, column],
  )).isNotEmpty;
}
