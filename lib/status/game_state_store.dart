import 'dart:convert' show jsonDecode;

import 'package:edna/data/reported_blocks.dart' show BlockChange;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show DatabaseExecutor, Transaction;
import 'package:sqlite3/sqlite3.dart' show sqlite3;

/// A block as it was saved: its JSON, when the game reported it, and how
/// often it changed.
typedef SavedBlock = ({Object? json, DateTime at, int revision});

/// What the game reported until [at].
typedef GameStateChanges = ({DateTime at, List<BlockChange> blocks});

/// The state of the game in `galaxy.db` as it was last known, a row for each
/// commander and block (`ship`, `cargo`, `status`), see `GameStateRecorder`.
abstract final class GameStateStore {
  /// SQLite has a binary form of JSON since 3.45. Older ones keep it as text.
  static final String _encode = sqlite3.version.versionNumber >= 3045000
      ? 'jsonb'
      : 'json';

  static Future<void> create(final DatabaseExecutor db) => db.execute(
    'CREATE TABLE IF NOT EXISTS game_state ('
    'commander_id INTEGER NOT NULL REFERENCES commander(id), '
    'block TEXT NOT NULL, json BLOB NOT NULL, at INTEGER NOT NULL, '
    'revision INTEGER NOT NULL DEFAULT 1, PRIMARY KEY (commander_id, block))',
  );

  /// Saves [changes]. Blocks which say what is saved already are left alone.
  /// Returns how many were written.
  static Future<int> write(
    final Transaction txn,
    final int commander,
    final List<GameStateChanges> changes,
  ) async {
    var written = 0;
    for (final (:at, :blocks) in changes) {
      for (final change in blocks) {
        written += await txn.rawUpdate(
          'INSERT INTO game_state (commander_id, block, json, at) '
          'VALUES (?, ?, $_encode(?), ?) '
          'ON CONFLICT (commander_id, block) DO UPDATE SET '
          'json = excluded.json, at = excluded.at, revision = revision + 1 '
          'WHERE json <> excluded.json',
          [commander, change.name, change.text, at.millisecondsSinceEpoch],
        );
      }
    }
    return written;
  }

  /// The blocks saved for the commander [fid], by name.
  static Future<Map<String, SavedBlock>> read(
    final DatabaseExecutor db,
    final String fid,
  ) async => {
    for (final row in await db.rawQuery(
      'SELECT block, json(json) AS json, at, revision FROM game_state '
      'WHERE commander_id = (SELECT id FROM commander WHERE fid = ?)',
      [fid],
    ))
      row['block']! as String: (
        json: jsonDecode(row['json']! as String),
        at: DateTime.fromMillisecondsSinceEpoch(row['at']! as int, isUtc: true),
        revision: row['revision']! as int,
      ),
  };
}
