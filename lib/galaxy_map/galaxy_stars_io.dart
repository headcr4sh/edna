import 'dart:isolate' show Isolate;

import 'package:edna/data/edna_database_native.dart' show EdnaDatabaseNative;
import 'package:edna/exploration/survey_tracker.dart' show SurveyTracker;
import 'package:edna/galaxy_map/catalogue_search.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart' show searchGalaxyCells;
import 'package:edna/galaxy_map/landmarks.dart' show loadLandmarks;
import 'package:edna/galaxy_map/procedural_names.dart' show systemName;
import 'package:edna/galaxy_map/system_address.dart' show systemAddressJson;
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;
import 'package:edna/mining/res_sightings.dart' show ResSighting;
import 'package:edna/network/protocol.dart' show Protocol;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/system_map/system_body.dart' show SystemScanContents;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:sqlite3/sqlite3.dart' show Database;

Future<List<int>>? _landmarks;

/// The Resource Extraction Sites the journal import kept, see
/// `VisitedSystems.resSightings`.
Future<List<ResSighting>> readResSightings() =>
    VisitedSystems.instance.resSightings();

/// Told whenever the journal import kept more of them.
Listenable get resSightingChanges => VisitedSystems.instance.resChanges;

/// Always use the server's active commander. No profile can be requested by
/// the client. The survey is independent of the current system's live state.
Future<Object?> readSystemScans(String name, int address) async {
  final session = SessionStorage();
  final fid = session.cmdr?.fid;
  final rows = await VisitedSystems.instance.scans(address, fid);
  if (session.cmdr?.fid != fid || rows.isEmpty) {
    return null;
  }
  final tracker = SurveyTracker(predictSpecies: false);
  final map = tracker.restore(name, address, rows);
  return {'map': map.toJson(), 'survey': tracker.survey.toJson()};
}

/// The sessions of the server's active commander.
Future<Object?> readSessionHistory(Map<String, Object?> params) async {
  final session = SessionStorage();
  final fid = session.cmdr?.fid;
  if (fid == null) return null;
  final answer = await VisitedSystems.instance.sessionHistory(fid, params);
  return session.cmdr?.fid == fid ? answer : null;
}

// Only the app's local bundle can supply systems. A client cannot send
// coordinates. Existing addresses (even partial rows) and visits stay intact.
Future<List<int>> _prepareLandmarks() async {
  try {
    final references = {
      for (final entry in await loadLandmarks())
        entry.reference.address!: entry.reference,
    };
    await VisitedSystems.instance.insertExternalSystems(references.values);
    return references.keys.toList();
  } catch (_) {
    _landmarks = null;
    rethrow;
  }
}

/// Read committed batches even before the first full dump has finished.
Future<Object?> readGalaxyStars(final Map<String, Object?> params) async {
  final landmarks = params['landmarks'] == true
      ? await (_landmarks ??= _prepareLandmarks())
      : null;
  final file = VisitedSystems.instance.databaseFile;
  final cells = landmarks == null && params.containsKey('cells');
  if (!await file.exists()) {
    return cells ? const {'rows': []} : const [];
  }
  final path = await VisitedSystems.instance.openPath();
  final rows = await Isolate.run(
    () => EdnaDatabaseNative.read(
      path,
      busyTimeout: const Duration(seconds: 3),
      (db) => [
        for (final row in _systems(db, params, landmarks))
          if (row.first case final int address)
            [
              systemAddressJson(address),
              systemName(address, row[1] as String?),
              ...row.skip(2),
            ]
          else
            row,
      ],
    ),
  );
  return cells ? {'rows': rows} : rows;
}

List<List<Object?>> _systems(
  final Database db,
  final Map<String, Object?> query,
  final List<int>? landmarks,
) {
  const fields = positionedSystems;
  if (landmarks != null) {
    // Only integer IDs from the local bundle, read in one indexed statement.
    return db.select('${fields}address IN (${landmarks.join(',')})').rows;
  }
  if (query['name'] case final String name) {
    return namedSystems(db, name, unique: query['unique'] == true);
  }
  if (query['addresses'] case final List<Object?> addresses) {
    _validateReferences(addresses, maxLength: 19);
    final ids = <int>[];
    for (final address in addresses.cast<String>()) {
      final id = int.tryParse(address);
      if (id == null || id < 0 || id.toString() != address) {
        throw const FormatException('Invalid galaxy system address');
      }
      ids.add(id);
    }
    final placeholders = List.filled(ids.length, '?').join(',');
    return db.select('${fields}address IN ($placeholders)', ids).rows;
  }
  if (query.containsKey('history')) {
    if ((query['history'], query['commander']) case (
      [final int from, final int to],
      final String fid,
    ) when from <= to && fid.isNotEmpty) {
      return db.select(
        'SELECT s.address, s.name, s.x, s.y, s.z, s.star_class, v.at '
        'FROM visit v LEFT JOIN system s ON s.address = v.system_address '
        'AND s.cell IS NOT NULL '
        'WHERE v.commander_id = (SELECT id FROM commander WHERE fid = ?) '
        'AND v.at BETWEEN ? AND ? ORDER BY v.at, v.system_address',
        [fid, from, to],
      ).rows;
    }
    throw const FormatException('Invalid galaxy history query');
  }
  if (query['prefix'] case final String text) {
    return completeSystems(db, text, includeAliases: query['aliases'] == true);
  }
  if (query['nearest'] case [
    final num x,
    final num y,
    final num z,
  ] when x.isFinite && y.isFinite && z.isFinite) {
    return _nearest(db, x.toDouble(), y.toDouble(), z.toDouble());
  }
  final cells = query['cells'];
  if (cells is! List<Object?> ||
      cells.isEmpty ||
      cells.length > Protocol.galaxyCellBatchSize ||
      cells.any((id) => id is! int || id < 0 || id > 0xffffffff)) {
    throw const FormatException('Invalid galaxy cells');
  }
  return db.select('${fields}cell IN (${cells.join(',')})').rows;
}

void _validateReferences(
  final List<Object?> values, {
  required final int maxLength,
}) {
  if (values.isEmpty ||
      values.length > Protocol.galaxyCellBatchSize ||
      values.any((v) => v is! String || v.isEmpty || v.length > maxLength)) {
    throw const FormatException('Invalid galaxy system references');
  }
}

List<List<Object?>> _nearest(
  final Database db,
  final double x,
  final double y,
  final double z,
) {
  db.execute('BEGIN');
  final occupied = db.prepare(
    'SELECT 1 FROM system WHERE cell BETWEEN ? AND ? LIMIT 1',
  );
  final nearest = db.prepare(
    'SELECT address, name, x, y, z, star_class, '
    '(x - ?1) * (x - ?1) + (y - ?2) * (y - ?2) + (z - ?3) * (z - ?3) AS d '
    'FROM system WHERE cell = ?4 ORDER BY d, address LIMIT 1',
  );
  try {
    List<Object?>? result;
    var best = double.infinity;
    searchGalaxyCells(
      x,
      y,
      z,
      occupied: (first, last) => occupied.select([first, last]).isNotEmpty,
      nearestSquared: (cell) {
        final row = nearest.select([x, y, z, cell]).rows.single;
        final distance = row.last as double;
        if (result == null ||
            distance < best ||
            (distance == best && (row.first as int) < (result!.first as int))) {
          result = row.sublist(0, 6);
          best = distance;
        }
        return best;
      },
    );
    return [?result];
  } finally {
    nearest.close();
    occupied.close();
    db.execute('COMMIT');
  }
}

Future<void> detachStations(int address, int bodyId) =>
    VisitedSystems.instance.detachStations(address, bodyId);

Future<bool> editStation(int market, String? name) =>
    VisitedSystems.instance.editStation(market, name);

Future<bool> editSystemReserves(int address, String? level) =>
    VisitedSystems.instance.editSystemReserves(address, level);

Future<Object?> colonyPlan(int address, Map<String, Object?> params) async {
  final session = SessionStorage();
  final fid = session.cmdr?.fid;
  if (fid == null) throw StateError('No active commander');
  final db = VisitedSystems.instance;
  final result = await db.colonyPlan(fid, address, params);
  if (params.containsKey('facility') ||
      params.containsKey('pause') ||
      params.containsKey('delete') ||
      params.containsKey('demolition') ||
      params['blueprint'] == 'load' ||
      params['blueprint'] == 'reset') {
    final state = await db.colonisation(fid);
    if (state != null && session.cmdr?.fid == fid) {
      session.publishColonisation(state);
    }
  }
  if (session.cmdr?.fid != fid) throw StateError('Active commander changed');
  return result.toJson();
}

Future<bool> editFacility(int market, Map<String, Object?> fields) async {
  final session = SessionStorage();
  final fid = session.cmdr?.fid;
  final db = VisitedSystems.instance;
  final changed = await db.editFacility(fid, market, fields);
  if (changed && fid != null && fields['primary'] == true) {
    final state = await db.colonisation(fid);
    if (state != null && session.cmdr?.fid == fid) {
      session.publishColonisation(state);
    }
  }
  return changed;
}
