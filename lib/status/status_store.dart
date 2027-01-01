import 'dart:convert' show jsonDecode;

import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/player_state/state_table.dart';
import 'package:edna/player_state/state_table_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// The latest `Status.json` of each commander in `galaxy.db`, see
/// `GameStateRecorder`.
abstract final class StatusStore {
  static const table = StateTable('commander_status', {
    'timestamp': 'at TEXT NOT NULL',
    'Flags': 'flags INTEGER NOT NULL',
    'Flags2': 'flags2 INTEGER NOT NULL',
    'GuiFocus': 'gui_focus INTEGER NOT NULL',
    'Pips.0': 'pips_system INTEGER',
    'Pips.1': 'pips_engines INTEGER',
    'Pips.2': 'pips_weapons INTEGER',
    'FireGroup': 'fire_group INTEGER',
    'Fuel.FuelMain': 'fuel_main REAL',
    'Fuel.FuelReservoir': 'fuel_reservoir REAL',
    'Cargo': 'cargo REAL',
    'LegalState': 'legal_state TEXT',
    'Balance': 'balance INTEGER',
    'Destination.System': 'destination_system INTEGER',
    'Destination.Body': 'destination_body INTEGER',
    'Destination.Name': 'destination_name TEXT',
    'Latitude': 'latitude REAL',
    'Longitude': 'longitude REAL',
    'Altitude': 'altitude REAL',
    'Heading': 'heading REAL',
    'BodyName': 'body_name TEXT',
    'PlanetRadius': 'planet_radius REAL',
    'Oxygen': 'oxygen REAL',
    'Health': 'health REAL',
    'Temperature': 'temperature REAL',
    'SelectedWeapon': 'selected_weapon TEXT',
    'Gravity': 'gravity REAL',
  });

  static void write(
    final void Function(String sql, List<Object?> values) execute,
    final String fid,
    final Status status,
  ) => StateTableStore.write(execute, fid, table, {
    ...status.toJson(),
    'timestamp': status.timestamp.toUtc().toIso8601String(),
    'Pips': switch (status.extra['Pips']) {
      final List<Object?> pips => {
        for (final (i, value) in pips.indexed) '$i': value,
      },
      _ => null,
    },
  });

  /// Forgets a status from before the commander [fid] began anew at [career].
  static void startOver(
    final void Function(String sql, List<Object?> values) execute,
    final String fid,
    final DateTime career,
  ) => execute('DELETE FROM ${table.name} WHERE commander_id = ? AND at < ?', [
    fid,
    career.toUtc().toIso8601String(),
  ]);

  static Future<Status?> read(
    final DatabaseExecutor db,
    final String fid,
  ) async {
    final rows = await StateTableStore.load(db, [table], commander: fid);
    final json = table.decode(rows[fid] ?? const {});
    if (json is! Map<String, Object?>) return null;
    return Status.fromJson({
      ...json,
      if (json['Pips'] case final Map<String, Object?> pips)
        'Pips': [...pips.values],
    });
  }

  /// Takes the status from the `game_state` table of versions 21 to 30, whose
  /// other blocks the journal tells as well.
  static Future<void> takeGameState(final DatabaseExecutor db) async {
    if (!await StateTableStore.has(db, 'game_state', 'json')) return;
    for (final row in await db.rawQuery(
      'SELECT commander_id, json(json) AS json, at FROM game_state '
      "WHERE block = 'status'",
    )) {
      final json = jsonDecode(row['json']! as String);
      if (json is! Map<String, dynamic>) continue;
      final statements = <(String, List<Object?>)>[];
      final at = DateTime.fromMillisecondsSinceEpoch(row['at']! as int);
      write(
        (sql, values) => statements.add((sql, values)),
        row['commander_id']! as String,
        Status.fromJson({...json, 'timestamp': at.toUtc().toIso8601String()}),
      );
      for (final (sql, values) in statements) {
        await db.execute(sql, values);
      }
    }
    await db.execute('DROP TABLE game_state');
  }
}
