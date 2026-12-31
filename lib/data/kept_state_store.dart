import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/data/kept_state.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/status/game_state_store.dart' show GameStateStore;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseExecutor;

/// The `kept_state` table of `galaxy.db`: the entries of each [owner]. Got
/// from `VisitedSystems.kept`.
final class KeptStateStore implements KeptState {
  KeptStateStore(this._open, this.owner);

  final Future<Database?> Function() _open;
  final String owner;

  /// What is to be written, by key; `null` for what is to be forgotten.
  final Map<String, String?> _pending = {};
  Future<void>? _writing;

  /// Whether the last [read] failed: whoever asked knows less than is kept,
  /// and must not replace it.
  bool _unread = false;

  static Future<void> create(final DatabaseExecutor db) => db.execute(
    'CREATE TABLE IF NOT EXISTS kept_state (owner TEXT NOT NULL, '
    'key TEXT NOT NULL, json BLOB NOT NULL, PRIMARY KEY (owner, key)) '
    'WITHOUT ROWID',
  );

  /// Takes over the files in [directory] which kept this before schema 22.
  /// They are left as they are.
  static Future<void> takeFiles(
    final DatabaseExecutor db,
    final Directory directory,
  ) async {
    final factions = await readFile(directory, 'faction_states.json');
    if (factions is Map) {
      for (final MapEntry(:key, :value) in factions.entries) {
        await _put(db, 'factions', '$key', jsonEncode(value));
      }
    }
    final codex = await readFile(directory, 'codex_log.json');
    if (codex is Map) {
      await _put(
        db,
        'codex',
        'read',
        jsonEncode({'version': codex['version'], 'file': codex['read']}),
      );
      if (codex['commanders'] case final Map<Object?, Object?> commanders) {
        for (final MapEntry(:key, :value) in commanders.entries) {
          await _put(db, 'codex', 'commander:$key', jsonEncode(value));
        }
      }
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

  static Future<void> _put(
    final DatabaseExecutor db,
    final String owner,
    final String key,
    final String? text,
  ) => text == null
      ? db.execute('DELETE FROM kept_state WHERE owner = ? AND key = ?', [
          owner,
          key,
        ])
      : db.execute(
          'INSERT INTO kept_state (owner, key, json) '
          'VALUES (?, ?, ${GameStateStore.encode}(?)) '
          'ON CONFLICT (owner, key) DO UPDATE SET json = excluded.json',
          [owner, key, text],
        );

  @override
  Future<Map<String, Object?>> read() async {
    await written;
    _unread = true;
    try {
      final db = await _open();
      final entries = {
        for (final row
            in await db?.rawQuery(
                  'SELECT key, json(json) AS json FROM kept_state '
                  'WHERE owner = ?',
                  [owner],
                ) ??
                const <Map<String, Object?>>[])
          row['key']! as String: jsonDecode(row['json']! as String),
      };
      _unread = db == null;
      return entries;
    } on Object catch (error, stack) {
      _failed('read', error, stack);
      return const {};
    }
  }

  @override
  void write(final String key, final Object? json) {
    if (_unread) return;
    _pending[key] = json == null ? null : jsonEncode(json);
    _writing ??= _flush().whenComplete(() => _writing = null);
  }

  /// Writes what is pending. What cannot be written stays so, and goes with
  /// the next change.
  Future<void> _flush() async {
    try {
      while (_pending.isNotEmpty) {
        final db = await _open();
        if (db == null) return;
        final entries = Map.of(_pending);
        await db.transaction((txn) async {
          for (final MapEntry(:key, :value) in entries.entries) {
            await _put(txn, owner, key, value);
          }
        });
        // Not what changed again meanwhile.
        _pending.removeWhere(
          (key, value) => entries.containsKey(key) && entries[key] == value,
        );
      }
    } on Object catch (error, stack) {
      _failed('written', error, stack);
    }
  }

  void _failed(final String what, final Object error, final StackTrace stack) =>
      app.log(
        'The kept state of $owner cannot be $what',
        name: 'KeptState',
        level: 900,
        error: error,
        stackTrace: stack,
      );

  @override
  Future<void> get written => _writing ?? Future.value();
}
