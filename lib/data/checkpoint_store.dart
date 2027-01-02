import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;
import 'package:sqlite3/sqlite3.dart' show Database;

/// The table of `galaxy.db` which keeps the `SessionCheckpoints`: what is only
/// true for the running session of the game - an approach, a wing, the chat -
/// as the JSON of whoever needs it. What outlasts a session has tables of its
/// own. Nothing is lost with it: it can be made again from the journal.
abstract final class CheckpointStore {
  static Future<void> create(final DatabaseExecutor db) => db.execute(
    'CREATE TABLE IF NOT EXISTS session_checkpoint '
    '(name TEXT PRIMARY KEY, state TEXT NOT NULL) WITHOUT ROWID',
  );

  /// With a reader of its own: at startup nothing else has opened the
  /// database, which may still be one without this table.
  static Map<String, String> read(final Database db) {
    const table = "FROM sqlite_schema WHERE name = 'session_checkpoint'";
    return {
      if (db.select('SELECT 1 $table').isNotEmpty)
        for (final row in db.select(
          'SELECT name, state FROM session_checkpoint',
        ))
          row['name'] as String: row['state'] as String,
    };
  }

  /// Writes the [states] which changed; with [anew] in place of all others.
  static Future<void> write(
    final DatabaseExecutor db,
    final Map<String, String> states, {
    required final bool anew,
  }) async {
    final batch = db.batch();
    if (anew) batch.execute('DELETE FROM session_checkpoint');
    for (final MapEntry(:key, :value) in states.entries) {
      batch.execute(
        'INSERT OR REPLACE INTO session_checkpoint (name, state) VALUES (?, ?)',
        [key, value],
      );
    }
    await batch.commit(noResult: true);
  }
}
