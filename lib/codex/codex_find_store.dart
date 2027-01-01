import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// Every place a commander logged a codex entry at, in `galaxy.db`: once for
/// each body. Written with the state of the commander, see
/// `CodexTracker.takeFinds`; `commander_codex` has only the first of them.
abstract final class CodexFindStore {
  static const table = 'codex_find';

  static Future<void> create(final DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS $table ('
      'commander_id TEXT NOT NULL REFERENCES commander(fid) ON DELETE CASCADE, '
      'entry_id INTEGER NOT NULL, system_address INTEGER NOT NULL, '
      'body_id INTEGER, first_at INTEGER NOT NULL, last_at INTEGER NOT NULL, '
      'region TEXT, latitude REAL, longitude REAL, '
      'is_new INTEGER NOT NULL, voucher INTEGER)',
    );
    // Not every entry is on a body.
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS codex_find_place ON $table '
      '(commander_id, entry_id, system_address, ifnull(body_id, -1))',
    );
  }
}
