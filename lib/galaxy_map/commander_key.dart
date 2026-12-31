import 'package:edna/player_state/state_table_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The commanders the journals tell of, by their Frontier ID - which the
/// tables with a `commander_id` refer to.
abstract final class CommanderKey {
  static Future<void> create(
    final DatabaseExecutor db, [
    final String name = 'commander',
  ]) => db.execute(
    'CREATE TABLE $name (fid TEXT NOT NULL PRIMARY KEY, name TEXT) '
    'WITHOUT ROWID',
  );

  /// Puts the Frontier ID in place of the number versions before 30 gave each
  /// commander, in every table there is. Foreign keys have to be off.
  static Future<void> migrate(final DatabaseExecutor db) async {
    if (!await StateTableStore.has(db, 'commander', 'id')) return;
    final tables = await db.rawQuery(
      "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
      "AND name IN (SELECT m.name FROM sqlite_master m "
      "JOIN pragma_table_info(m.name) c WHERE c.name = 'commander_id')",
    );
    for (final row in tables) {
      final table = row['name']! as String;
      final indexes = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'index' "
        'AND tbl_name = ? AND sql IS NOT NULL',
        [table],
      );
      final sql = row['sql']! as String;
      await db.execute(
        'CREATE TABLE ${table}__new ${sql.substring(sql.indexOf('('))}'
            .replaceFirst(
              'commander_id INTEGER PRIMARY KEY',
              'commander_id TEXT NOT NULL PRIMARY KEY',
            )
            .replaceFirst('commander_id INTEGER', 'commander_id TEXT')
            .replaceAll(RegExp(r'\bcommander\s*\(id\)'), 'commander(fid)'),
      );
      final columns = [
        for (final column in await db.rawQuery(
          'SELECT name FROM pragma_table_info(?)',
          [table],
        ))
          column['name']! as String,
      ];
      // Rows of a number which stands for nobody are left out.
      await db.execute(
        'INSERT OR IGNORE INTO ${table}__new (${columns.join(', ')}) '
        'SELECT ${[for (final c in columns) c == 'commander_id' ? '(SELECT fid FROM commander WHERE id = t.commander_id)' : 't.$c'].join(', ')} '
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
    await create(db, 'commander__new');
    await db.execute(
      'INSERT INTO commander__new (fid, name) SELECT fid, name FROM commander',
    );
    await db.execute('DROP TABLE commander');
    await db.execute('ALTER TABLE commander__new RENAME TO commander');
  }
}
