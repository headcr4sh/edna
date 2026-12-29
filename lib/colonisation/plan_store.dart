import 'dart:convert' show jsonEncode;

import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/galaxy_map/journal_writer.dart';
import 'package:edna/system_map/body_store.dart';
import 'package:edna/system_map/station_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// Private plans survive journal replays and temporary loss of a claim. Bodies
/// known only to EDSM have no body row, but still have a system and body ID.
abstract final class PlanStore {
  static Future<void> create(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS colony_slots(
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
      orbit INTEGER NOT NULL, surface INTEGER NOT NULL,
      PRIMARY KEY(commander_id, system_address, body_id)) WITHOUT ROWID''');
    await db.execute('''CREATE TABLE IF NOT EXISTS planned_facility(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, parent_id INTEGER NOT NULL,
      name TEXT COLLATE NOCASE NOT NULL, type TEXT NOT NULL, subtype TEXT, layout TEXT,
      UNIQUE(system_address, commander_id, name))''');
  }

  static const _scope = 'commander_id=? AND system_address=?';
  static const _columns =
      'id, parent_id AS parentId, name, type, subtype, layout';
  static const _insert =
      'INSERT INTO colony_slots(commander_id,system_address,body_id,orbit,surface) '
      'VALUES (?,?,?,?,?) ON CONFLICT DO ';
  static const _seed = '${_insert}NOTHING';
  static const _correct =
      '${_insert}UPDATE SET orbit=excluded.orbit,surface=excluded.surface';

  static Future<List<Map<String, Object?>>> inSystems(
    JournalWriter txn,
    Set<int> addresses,
  ) => txn.query(
    'SELECT $_columns, system_address, '
    '(SELECT fid FROM commander WHERE id=p.commander_id) AS fid '
    'FROM planned_facility p WHERE system_address IN (SELECT value FROM json_each(?))',
    [jsonEncode(addresses.toList())],
  );

  /// The system may have been scanned before the claim was made. Later
  /// discoveries and EDSM-only bodies are added on opening the colony map.
  static Future<void> seedClaim(
    JournalWriter txn,
    int commander,
    int address,
  ) async {
    final rows = await txn.query('SELECT * FROM body WHERE system_address=?', [
      address,
    ]);
    for (final body in BodyStore.fromRows(rows)) {
      if (!body.countsForDiscovery || body.id == null) continue;
      final slots = predictBuildSlots(body);
      txn.execute(_seed, [
        commander,
        address,
        body.id,
        slots.orbit,
        slots.surface,
      ]);
    }
  }

  /// Runs in a transaction. The caller supplies the session FID, never a
  /// commander ID from the wire. An earlier client request can race a claim.
  static Future<ColonyPlan> request(
    DatabaseExecutor db,
    String fid,
    int address,
    Map<String, Object?> params,
  ) async {
    final owner = await db.rawQuery(
      'SELECT c.id FROM commander c JOIN colony s ON s.commander_id=c.id '
      'WHERE c.fid=? AND s.system_address=?',
      [fid, address],
    );
    if (owner.isEmpty) {
      throw StateError('Colony is not claimed by this commander');
    }
    final scope = [owner.single['id'] as int, address];
    final predictions = params['predictions'] as List<Object?>?;
    final edit = params['slots'] as Map<Object?, Object?>?;
    if (edit != null || predictions != null) {
      final batch = db.batch();
      for (final item in edit == null ? predictions! : [edit]) {
        final row = item as Map<Object?, Object?>;
        final id = row['bodyId'] as int;
        final orbit = row['orbit'] as int;
        final surface = row['surface'] as int;
        if (id < 0 ||
            orbit < 0 ||
            surface < 0 ||
            orbit > ColonyPlan.maxSlots ||
            surface > ColonyPlan.maxSlots) {
          throw ArgumentError('Invalid building slots');
        }
        batch.execute(edit == null ? _seed : _correct, [
          ...scope,
          id,
          orbit,
          surface,
        ]);
      }
      await batch.apply(noResult: true);
    }

    if (params['facility'] case final Map<Object?, Object?> row) {
      final facility = PlannedFacility.fromJson(row);
      final name = facility.name.trim();
      if (name.isEmpty ||
          name.contains(RegExp(r'[\x00-\x1f]')) ||
          !facilityLayouts.containsKey(facility.type) ||
          !facility.plan.valid) {
        throw ArgumentError('Invalid planned facility');
      }
      // Another client may have observed the real facility during editing.
      final stations = await db.rawQuery(StationStore.catalogue, [address]);
      final depots = await db.rawQuery(
        'SELECT name FROM construction_site WHERE $_scope AND name IS NOT NULL',
        scope,
      );
      final key = name.toLowerCase();
      if (stations.any((row) => stationName(row) == key) ||
          depots.any(
            (row) =>
                ConstructionDepot.stripSitePrefix(
                  row['name'] as String,
                ).toLowerCase() ==
                key,
          )) {
        throw StateError('A facility with this name already exists');
      }
      final data = {
        'parent_id': facility.parentId,
        'name': name,
        'type': facility.type,
        'subtype': facility.subtype,
        'layout': facility.layout,
      };
      if (facility.id == 0) {
        await db.insert('planned_facility', {
          ...data,
          'commander_id': scope.first,
          'system_address': address,
        });
      } else if (await db.update(
            'planned_facility',
            data,
            where: '$_scope AND id=?',
            whereArgs: [...scope, facility.id],
          ) ==
          0) {
        throw StateError('Planned facility no longer exists');
      }
    } else if (params['delete'] case final int id) {
      await db.delete(
        'planned_facility',
        where: '$_scope AND id=?',
        whereArgs: [...scope, id],
      );
    }

    return ColonyPlan.fromJson({
      'slots': await db.rawQuery(
        'SELECT body_id AS bodyId, orbit, surface FROM colony_slots WHERE $_scope',
        scope,
      ),
      'facilities': await db.rawQuery(
        'SELECT $_columns FROM planned_facility WHERE $_scope ORDER BY id',
        scope,
      ),
    });
  }

  static String stationName(Map<String, Object?> row) =>
      ((row['edited_name'] ?? row['name']) as String).trim().toLowerCase();
}
