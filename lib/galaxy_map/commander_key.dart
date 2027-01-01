import 'package:edna/galaxy_map/journal_writer.dart' show JournalWriter;
import 'package:edna/player_state/state_table_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The commanders the journals tell of, by their Frontier ID - which the
/// tables with a `commander_id` refer to.
abstract final class CommanderKey {
  static Future<void> create(
    final DatabaseExecutor db, [
    final String name = 'commander',
  ]) => db.execute(
    'CREATE TABLE $name (fid TEXT NOT NULL PRIMARY KEY, name TEXT, created_at INTEGER) '
    'WITHOUT ROWID',
  );

  /// Before schema 34 we did not know which save a plan belonged to.
  /// A reset *already imported* must rebuild history without cascading
  /// through the player's current plans. The cursor is written separately.
  static Future<void> replayReset(JournalWriter txn, String fid) async {
    final tables = await txn.query("""
      SELECT m.name FROM sqlite_master m
      JOIN pragma_foreign_key_list(m.name) fk
      WHERE m.type='table' AND fk."table"='commander' AND fk."from"='commander_id'
      AND m.name NOT IN ('journal_read', 'colony', 'colony_slots',
        'planned_facility', 'planned_demolition', 'colony_blueprint')
    """);
    for (final row in tables) {
      final name = (row['name']! as String).replaceAll('"', '""');
      txn.execute('DELETE FROM "$name" WHERE commander_id = ?', [fid]);
    }
    txn.execute(
      'UPDATE commander SET name = NULL, created_at = NULL WHERE fid = ?',
      [fid],
    );
  }

  /// Upgrade both the pre-30 numeric keys and the earlier FID tables in
  /// one rebuild. A commander owns all their rows except the shared journal
  /// cursor. Foreign keys must be off while replacing the tables.
  static Future<void> migrate(final DatabaseExecutor db) async {
    final numeric = await StateTableStore.has(db, 'commander', 'id');
    if (!numeric) {
      await StateTableStore.addColumn(db, 'commander', 'created_at INTEGER');
    }
    final tables = await db.rawQuery(
      "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
      "AND name IN (SELECT m.name FROM sqlite_master m "
      "JOIN pragma_table_info(m.name) c WHERE c.name = 'commander_id')",
    );
    for (final row in tables) {
      final table = row['name']! as String;
      final sql = row['sql']! as String;
      final action = table == 'journal_read' ? 'SET NULL' : 'CASCADE';
      final original = sql.substring(sql.indexOf('('));
      final definition = original
          .replaceFirst(
            'commander_id INTEGER PRIMARY KEY',
            'commander_id TEXT NOT NULL PRIMARY KEY',
          )
          .replaceFirst('commander_id INTEGER', 'commander_id TEXT')
          .replaceAll(
            RegExp(
              r'\bREFERENCES\s+commander\s*\((?:fid|id)\)(?!\s+ON DELETE)',
              caseSensitive: false,
            ),
            'REFERENCES commander(fid) ON DELETE $action',
          );
      if (definition == original) continue;
      final indexes = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'index' "
        'AND tbl_name = ? AND sql IS NOT NULL',
        [table],
      );
      await db.execute('CREATE TABLE ${table}__new $definition');
      final columns = [
        for (final column in await db.rawQuery(
          'SELECT name FROM pragma_table_info(?)',
          [table],
        ))
          column['name']! as String,
      ];
      // Rows of a number which stands for nobody are left out.
      await db.execute(
        'INSERT${numeric ? ' OR IGNORE' : ''} INTO ${table}__new (${columns.join(', ')}) '
        'SELECT ${[for (final c in columns) numeric && c == 'commander_id' ? '(SELECT fid FROM commander WHERE id = t.commander_id)' : 't.$c'].join(', ')} '
        'FROM $table t',
      );
      if (sql.contains('AUTOINCREMENT')) {
        // The numbers of deleted rows are not given again.
        await db.execute('DELETE FROM sqlite_sequence WHERE name = ?', [
          '${table}__new',
        ]);
        await db.execute(
          'INSERT INTO sqlite_sequence (name, seq) '
          'SELECT ?, seq FROM sqlite_sequence WHERE name = ?',
          ['${table}__new', table],
        );
      }
      await db.execute('DROP TABLE $table');
      await db.execute('ALTER TABLE ${table}__new RENAME TO $table');
      for (final index in indexes) {
        await db.execute(index['sql']! as String);
      }
    }
    if (!numeric) return;
    await create(db, 'commander__new');
    await db.execute(
      'INSERT INTO commander__new (fid, name) SELECT fid, name FROM commander',
    );
    await db.execute('DROP TABLE commander');
    await db.execute('ALTER TABLE commander__new RENAME TO commander');
  }
}
