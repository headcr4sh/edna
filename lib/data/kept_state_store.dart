import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/player_state/state_table_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The `kept_state` table of `galaxy.db`, where versions 22 to 27 kept JSON
/// of the codex logs and the factions. It waits there until the journal has
/// told of the commander, see `PlayerStateStore.takeKept`; then the table
/// goes.
abstract final class KeptStateStore {
  static Future<bool> exists(final DatabaseExecutor db) =>
      StateTableStore.has(db, 'kept_state', 'json');

  /// Takes over the files in [directory] which kept this before schema 22.
  /// They are left as they are.
  static Future<void> takeFiles(
    final DatabaseExecutor db,
    final Directory directory,
  ) async {
    final entries = <(String, String, Object?)>[];
    if (await readFile(directory, 'faction_states.json')
        case final Map<Object?, Object?> factions) {
      for (final MapEntry(:key, :value) in factions.entries) {
        entries.add(('factions', '$key', value));
      }
    }
    if (await readFile(directory, 'codex_log.json') case {
      'commanders': final Map<Object?, Object?> commanders,
    }) {
      for (final MapEntry(:key, :value) in commanders.entries) {
        entries.add(('codex', 'commander:$key', value));
      }
    }
    if (entries.isEmpty) return;
    await db.execute(
      'CREATE TABLE IF NOT EXISTS kept_state (owner TEXT NOT NULL, '
      'key TEXT NOT NULL, json BLOB NOT NULL, PRIMARY KEY (owner, key)) '
      'WITHOUT ROWID',
    );
    for (final (owner, key, json) in entries) {
      await db.execute('INSERT OR REPLACE INTO kept_state VALUES (?, ?, ?)', [
        owner,
        key,
        jsonEncode(json),
      ]);
    }
  }

  /// The JSON in the file [name] of an earlier version; `null` if there is
  /// none or it is damaged.
  static Future<Object?> readFile(
    final Directory directory,
    final String name,
  ) async {
    try {
      final file = File('${directory.path}/$name');
      return await file.exists() ? jsonDecode(await file.readAsString()) : null;
    } on Object {
      return null;
    }
  }

  /// Drops the table once nothing waits in it.
  static Future<void> dropIfEmpty(final DatabaseExecutor db) async {
    if (await exists(db) &&
        (await db.rawQuery('SELECT 1 FROM kept_state LIMIT 1')).isEmpty) {
      await db.execute('DROP TABLE kept_state');
    }
  }
}
