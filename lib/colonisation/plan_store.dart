import 'dart:convert' show jsonEncode, utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_blueprint.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/construction_store.dart';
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
      paused INTEGER NOT NULL DEFAULT 0, primary_port INTEGER NOT NULL DEFAULT 0,
      UNIQUE(system_address, commander_id, name))''');
    final columns = await db.rawQuery('PRAGMA table_info(planned_facility)');
    for (final column in ['paused', 'primary_port']) {
      if (!columns.any((row) => row['name'] == column)) {
        await db.execute(
          'ALTER TABLE planned_facility ADD COLUMN $column INTEGER NOT NULL DEFAULT 0',
        );
      }
    }
    await db.execute('''CREATE TABLE IF NOT EXISTS planned_demolition(
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, market_id INTEGER NOT NULL,
      PRIMARY KEY(commander_id, system_address, market_id)) WITHOUT ROWID''');
    await db.execute('''CREATE TABLE IF NOT EXISTS colony_blueprint(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, name TEXT NOT NULL COLLATE NOCASE,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
      data TEXT NOT NULL, baseline TEXT,
      UNIQUE(commander_id, system_address, name))''');
    await db.execute(
      '''CREATE UNIQUE INDEX IF NOT EXISTS active_blueprint
      ON colony_blueprint(commander_id,system_address) WHERE baseline IS NOT NULL''',
    );
  }

  static const _scope = 'commander_id=? AND system_address=?';
  static const _columns =
      'id, parent_id AS parentId, name, type, subtype, layout, paused, primary_port';
  static const _insert =
      'INSERT INTO colony_slots(commander_id,system_address,body_id,orbit,surface) '
      'VALUES (?,?,?,?,?) ON CONFLICT DO ';
  static const _seed = '${_insert}NOTHING';
  static const _correct =
      '${_insert}UPDATE SET orbit=excluded.orbit,surface=excluded.surface';

  static Future<Map<String, List<PlannedFacility>>> shoppingPlans(
    DatabaseExecutor db,
    String fid,
  ) async {
    final rows = await db.rawQuery(
      'SELECT $_columns, system_address FROM planned_facility '
      'JOIN colony USING (commander_id, system_address) '
      'WHERE commander_id=(SELECT id FROM commander WHERE fid=?) ORDER BY id',
      [fid],
    );
    final result = <String, List<PlannedFacility>>{};
    for (final row in rows) {
      (result[row['system_address'].toString()] ??= []).add(
        PlannedFacility.fromJson(row),
      );
    }
    return result;
  }

  static Future<List<Map<String, Object?>>> inSystems(
    JournalWriter txn,
    Set<int> addresses,
  ) => txn.query(
    'SELECT $_columns, system_address, '
    '(SELECT fid FROM commander WHERE id=p.commander_id) AS fid '
    'FROM planned_facility p WHERE system_address IN (SELECT value FROM json_each(?)) '
    'AND NOT EXISTS (SELECT 1 FROM colony c WHERE c.system_address=p.system_address '
    'AND c.commander_id<>p.commander_id)',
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
    if (params.containsKey('blueprint')) {
      return _blueprint(db, scope, params);
    }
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
          (facility.primary && !canBePrimary(facility.type)) ||
          !facility.plan.valid) {
        throw ArgumentError('Invalid planned facility');
      }
      // Another client may have observed the real facility during editing.
      final stations = await db.rawQuery(StationStore.catalogue, [address]);
      if (facility.primary &&
          (stations.any((s) => s['primary_port'] == 1) ||
              (await db.rawQuery(
                'SELECT 1 FROM planned_facility WHERE $_scope AND primary_port=1 AND id<>? '
                'UNION ALL SELECT 1 FROM construction_site WHERE $_scope AND primary_ship=1 LIMIT 1',
                [...scope, facility.id, ...scope],
              )).isNotEmpty)) {
        throw StateError('Primary port already exists');
      }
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
      final data = _fields(facility);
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
    } else if (params['pause'] case final int id) {
      if (await db.update(
            'planned_facility',
            {'paused': (params['paused'] as bool) ? 1 : 0},
            where: '$_scope AND id=?',
            whereArgs: [...scope, id],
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
    } else if (params['demolition'] case final int market) {
      if (params['planned'] as bool) {
        // The station may have disappeared or become primary since the
        // client opened its context menu.
        final target = await db.rawQuery(
          'SELECT 1 FROM (${StationStore.catalogue}) WHERE market_id=? '
          'AND COALESCE(primary_port,0)=0 '
          'UNION ALL SELECT 1 FROM construction_site WHERE $_scope AND market_id=? '
          "AND primary_ship=0 AND completed=0 AND NOT COALESCE(json_extract(depot,'\$.failed'),0) LIMIT 1",
          [address, market, ...scope, market],
        );
        if (target.isEmpty) throw StateError('Facility cannot be demolished');
        await db.execute(
          'INSERT OR IGNORE INTO planned_demolition(commander_id,system_address,market_id) VALUES (?,?,?)',
          [...scope, market],
        );
      } else {
        await db.delete(
          'planned_demolition',
          where: '$_scope AND market_id=?',
          whereArgs: [...scope, market],
        );
      }
    }

    return _read(db, scope);
  }

  static Map<String, Object?> _fields(
    PlannedFacility facility, {
    bool sparse = false,
  }) => {
    'parent_id': facility.parentId,
    'name': facility.name.trim(),
    'type': facility.type,
    'subtype': facility.subtype,
    'layout': facility.layout,
    if (!sparse || facility.paused) 'paused': facility.paused ? 1 : 0,
    if (!sparse || facility.primary) 'primary_port': facility.primary ? 1 : 0,
  };

  static String _digest(Object data) =>
      sha256.convert(utf8.encode(jsonEncode(data))).toString();

  // Only proposals and demolition marks can be lost when replacing a plan.
  // Ignore generated row IDs so undoing an edit restores the clean state.
  static String _baseline(ColonyPlan work) => _digest([
    // Omit defaults so an unchanged plan saved before these flags stays clean.
    [for (final f in work.facilities) _fields(f, sparse: true)],
    work.demolitions.toList()..sort(),
  ]);

  static Future<ColonyPlan> _read(DatabaseExecutor db, List<int> scope) async {
    final saved = await db.rawQuery(
      'SELECT id, name, updated_at AS updated, baseline FROM colony_blueprint '
      'WHERE $_scope ORDER BY updated_at DESC, id DESC',
      scope,
    );
    final active = saved.where((p) => p['baseline'] != null).firstOrNull;
    final rows = {
      'slots': await db.rawQuery(
        'SELECT body_id AS bodyId, orbit, surface FROM colony_slots WHERE $_scope ORDER BY body_id',
        scope,
      ),
      'facilities': await db.rawQuery(
        'SELECT $_columns FROM planned_facility WHERE $_scope ORDER BY id',
        scope,
      ),
      'demolitions': [
        for (final row in await db.rawQuery(
          'SELECT market_id FROM planned_demolition WHERE $_scope ORDER BY market_id',
          scope,
        ))
          row['market_id'],
      ],
    };
    final work = ColonyPlan.fromJson(rows);
    return ColonyPlan(
      facilities: work.facilities,
      slots: work.slots,
      demolitions: work.demolitions,
      activeId: active?['id'] as int?,
      savedPlans: saved.map(SavedPlan.fromJson).toList(),
      dirty: active == null
          ? work.facilities.isNotEmpty || work.demolitions.isNotEmpty
          : active['baseline'] != _baseline(work),
      revision: _digest([scope, rows, saved]),
    );
  }

  static Future<ColonyPlan> _blueprint(
    DatabaseExecutor db,
    List<int> scope,
    Map<String, Object?> params,
  ) async {
    final work = await _read(db, scope);
    if (params['revision'] != work.revision) {
      throw StateError('The colony plan has changed');
    }
    final op = params['blueprint'];
    final id = params['id'] as int?;
    if (id != null && !work.savedPlans.any((p) => p.id == id) ||
        id == null && op != 'save' && op != 'reset') {
      throw StateError('Unknown colony plan');
    }
    final name = (params['name'] as String?)?.trim();
    if (op == 'rename' || (op == 'save' && id == null)) {
      if (name == null ||
          name.isEmpty ||
          work.savedPlans.any(
            (p) => p.id != id && p.name.toLowerCase() == name.toLowerCase(),
          )) {
        throw ArgumentError('Invalid or duplicate colony plan name');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    const where = '$_scope AND id=?';
    final args = [...scope, id];
    Future<void> deactivate() async {
      await db.execute(
        'UPDATE colony_blueprint SET baseline=NULL WHERE $_scope AND baseline IS NOT NULL',
        scope,
      );
    }

    Future<List<BlueprintFacility>> inventory() async {
      final stations = await StationStore.read(db, scope.last);
      final sites = await db.rawQuery(
        'SELECT * FROM construction_site WHERE $_scope ORDER BY priority',
        scope,
      );
      return ColonyBlueprint.inventory(stations, [
        for (final row in sites)
          ?ConstructionDepot.tryFromJson(ConstructionStore.depotData(row)),
      ]);
    }

    switch (op) {
      case 'delete':
        await db.delete('colony_blueprint', where: where, whereArgs: args);
      case 'rename':
        await db.update(
          'colony_blueprint',
          {'name': name, 'updated_at': now},
          where: where,
          whereArgs: args,
        );
      case 'reset':
        await _replace(db, scope, const [], const {});
        await deactivate();
      case 'save':
        final data = {
          'updated_at': now,
          'data': ColonyBlueprint.save(await inventory(), work),
          'baseline': _baseline(work),
        };
        if (id == null) {
          await deactivate();
          await db.insert('colony_blueprint', {
            ...data,
            'commander_id': scope.first,
            'system_address': scope.last,
            'name': name,
            'created_at': now,
          });
        } else {
          if (id != work.activeId) throw StateError('Inactive colony plan');
          await db.update(
            'colony_blueprint',
            data,
            where: where,
            whereArgs: args,
          );
        }
      case 'preview':
      case 'load':
        final saved = await db.rawQuery(
          'SELECT data FROM colony_blueprint WHERE $where',
          args,
        );
        final data = saved.single['data'] as String;
        final real = await inventory();
        // Neither another client's edits nor journal arrivals may invalidate
        // the summary the commander confirmed while the dialog was open.
        final token = _digest([work.revision, id, data, real]);
        final result = PlanReconciliation(
          ColonyBlueprint.read(data),
          real,
          work.slots,
        );
        if (op == 'preview') {
          return ColonyPlan.fromJson({
            ...work.toJson(),
            'preview': result.preview(token).toJson(),
          });
        }
        if (params['token'] != token) {
          throw StateError('The colony has changed');
        }
        await _replace(db, scope, result.builds, result.demolitions);
        await deactivate();
        final baseline = _baseline(
          ColonyPlan(
            facilities: result.builds,
            demolitions: result.demolitions,
          ),
        );
        await db.update(
          'colony_blueprint',
          {'baseline': baseline},
          where: where,
          whereArgs: args,
        );
      default:
        throw ArgumentError('Unknown colony plan operation');
    }
    return _read(db, scope);
  }

  static Future<void> _replace(
    DatabaseExecutor db,
    List<int> scope,
    List<PlannedFacility> builds,
    Set<int> demolitions,
  ) async {
    final batch = db.batch();
    batch.delete('planned_facility', where: _scope, whereArgs: scope);
    batch.delete('planned_demolition', where: _scope, whereArgs: scope);
    final owner = {'commander_id': scope.first, 'system_address': scope.last};
    for (final build in builds) {
      batch.insert('planned_facility', {...owner, ..._fields(build)});
    }
    for (final market in demolitions) {
      batch.insert('planned_demolition', {...owner, 'market_id': market});
    }
    await batch.apply(noResult: true);
  }

  static String stationName(Map<String, Object?> row) =>
      ((row['edited_name'] ?? row['name']) as String).trim().toLowerCase();
}
