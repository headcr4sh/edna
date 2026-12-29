import 'dart:convert';

import 'package:edna/system_map/scan_rows.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseExecutor;

/// Shared measurements from the local journals. The composite key also
/// identifies the subject of a commander's scan, even before a Scan arrives.
final class BodyStore {
  BodyStore(ScanWrite write)
    : _measurements = ScanRows(write, _insert, _upsert),
      _reserves = ScanRows(write, _reserveInsert, _reserveUpdate),
      _parents = ScanRows(write, _insertParent, _infer);

  final ScanRows _measurements;
  final ScanRows _reserves;
  final ScanRows _parents;
  final _inferred = <(int, int)>{};

  void flush() {
    _measurements.flush();
    _reserves.flush();
    _parents.flush();
    _inferred.clear();
  }

  // Keep the journal units on disk. SystemBody.fromScan does all conversions
  // for both live and stored observations.
  static const _text = {
    'StarType': 'star_type',
    'Luminosity': 'luminosity',
    'PlanetClass': 'planet_class',
    'TerraformState': 'terraform_state',
    'Atmosphere': 'atmosphere',
    'AtmosphereType': 'atmosphere_type',
    'Volcanism': 'volcanism',
    'ReserveLevel': 'reserve_level',
  };
  static const _numbers = {
    'DistanceFromArrivalLS': 'distance_ls',
    'Radius': 'radius',
    'SurfaceTemperature': 'surface_temperature',
    'RotationPeriod': 'rotation_period',
    'AxialTilt': 'axial_tilt',
    'SemiMajorAxis': 'semi_major_axis',
    'Eccentricity': 'eccentricity',
    'OrbitalInclination': 'orbital_inclination',
    'Periapsis': 'periapsis',
    'OrbitalPeriod': 'orbital_period',
    'AscendingNode': 'ascending_node',
    'StellarMass': 'stellar_mass',
    'AbsoluteMagnitude': 'absolute_magnitude',
    'MassEM': 'mass_em',
    'SurfaceGravity': 'surface_gravity',
    'SurfacePressure': 'surface_pressure',
  };
  static const _integers = {'Subclass': 'subclass', 'Age_MY': 'age_my'};
  static const _direct = {..._text, ..._numbers, ..._integers};
  static const _flags = {'TidalLock': 'tidal_lock', 'Landable': 'landable'};
  static const _groups = {
    'Rings': 'rings',
    'Materials': 'materials',
    'Composition': 'composition',
    'AtmosphereComposition': 'atmosphere_composition',
  };

  // Standalone scans can identify a system by address before its name is
  // known. Their measurements do not depend on a matching galaxy map row.
  static Future<void> create(Database db) async {
    await db.execute('''
    CREATE TABLE body (
      system_address INTEGER NOT NULL,
      body_id INTEGER NOT NULL, kind INTEGER NOT NULL, name TEXT,
      parent_id INTEGER, parent_kind INTEGER, last_scan_type TEXT,
      ${_numbers.values.join(' REAL, ')} REAL,
      ${[..._integers.values, ..._flags.values].join(' INTEGER, ')} INTEGER,
      ${[..._text.values, ..._groups.values].join(' TEXT, ')} TEXT,
      mean_anomaly REAL, anomaly_epoch INTEGER, updated_at INTEGER NOT NULL,
      PRIMARY KEY (system_address, body_id)
    ) WITHOUT ROWID
  ''');
    await db.execute(_createDetails);
  }

  // Only scanned or edited systems need this data. Do not widen the entire
  // Spansh catalogue or create positionless catalogue entries for scans.
  static const _createDetails = '''
    CREATE TABLE IF NOT EXISTS system_details (
      system_address INTEGER PRIMARY KEY, reserve_level TEXT NOT NULL
    )
  ''';
  static const _reserveInsert =
      'INSERT INTO system_details (system_address, reserve_level)';
  static const _reserveUpdate =
      'ON CONFLICT(system_address) DO UPDATE SET reserve_level=excluded.reserve_level '
      'WHERE reserve_level != excluded.reserve_level';

  /// Keep consistent reserves even for scans no longer in the journals.
  static Future<void> migrateSystemDetails(DatabaseExecutor db) async {
    await db.execute(_createDetails);
    await db.execute('''
        INSERT OR IGNORE INTO system_details (system_address, reserve_level)
        SELECT system_address, MIN(level) FROM (
          SELECT system_address, replace(reserve_level, 'Resources', '') AS level
          FROM body WHERE reserve_level IS NOT NULL
        ) WHERE level IN (${List.filled(resourceReserveLevels.length, '?').join(',')})
        GROUP BY system_address HAVING MIN(level) = MAX(level)
      ''', resourceReserveLevels);
  }

  static Future<String?> systemReserves(
    DatabaseExecutor db,
    int address,
  ) async {
    final rows = await db.rawQuery(
      'SELECT reserve_level FROM system_details WHERE system_address=?',
      [address],
    );
    return rows.firstOrNull?['reserve_level'] as String?;
  }

  static Future<void> editSystemReserves(
    DatabaseExecutor db,
    int address,
    String? level,
  ) async {
    if (level == null) {
      await db.execute('DELETE FROM system_details WHERE system_address=?', [
        address,
      ]);
    } else {
      await db.execute('$_reserveInsert VALUES (?, ?) $_reserveUpdate', [
        address,
        level,
      ]);
    }
  }

  static final _fields = [
    'name',
    'parent_id',
    'parent_kind',
    'last_scan_type',
    ..._direct.values,
    ..._flags.values,
  ];

  // One batched statement. A new measurement without a time cannot replace
  // a dated mean anomaly and leave the old epoch attached to the new value.
  static final _insert =
      '''
    INSERT INTO body (system_address, body_id, kind, updated_at,
      mean_anomaly, anomaly_epoch, ${_fields.join(', ')}, ${_groups.values.join(', ')})
  ''';
  static final _upsert =
      '''
    ON CONFLICT(system_address, body_id) DO UPDATE SET
      kind = coalesce(nullif(excluded.kind, 0), body.kind),
      updated_at = max(body.updated_at, excluded.updated_at),
      mean_anomaly = CASE WHEN excluded.anomaly_epoch IS NULL AND body.anomaly_epoch IS NOT NULL
                          THEN body.mean_anomaly ELSE coalesce(excluded.mean_anomaly, body.mean_anomaly) END,
      anomaly_epoch = coalesce(excluded.anomaly_epoch, body.anomaly_epoch),
      ${_fields.map((c) => '$c = coalesce(excluded.$c, body.$c)').join(', ')},
      ${_groups.values.map((c) => '$c = CASE WHEN excluded.$c IS NULL THEN body.$c '
          'WHEN body.$c IS NULL THEN excluded.$c ELSE json_patch(body.$c, excluded.$c) END').join(', ')}
  ''';

  // The tail of Parents is often our only source for the orbit of a
  // barycentre. A scan of the parent itself takes precedence over inference.
  static const _insertParent = '''
    INSERT INTO body (system_address, body_id, kind, updated_at, parent_id, parent_kind)
  ''';
  static const _infer = '''
    ON CONFLICT(system_address, body_id) DO UPDATE SET
      kind = coalesce(nullif(body.kind, 0), excluded.kind),
      parent_id = coalesce(body.parent_id, excluded.parent_id),
      parent_kind = coalesce(body.parent_kind, excluded.parent_kind)
    WHERE body.kind = 0 OR (body.parent_id IS NULL AND excluded.parent_id IS NOT NULL)
  ''';

  /// Adds observations to the same batch as the journal cursor and progress.
  bool add(int address, Map<String, dynamic> event) {
    final id = switch (event['event']) {
      'ScanOrganic' => event['Body'],
      'Scan' ||
      'ScanBaryCentre' ||
      'FSSBodySignals' ||
      'SAASignalsFound' ||
      'SAAScanComplete' ||
      'CodexEntry' => event['BodyID'],
      _ => null,
    };
    if (id is! int || id < 0) return false;
    if (resourceReserveLevel(event['ReserveLevel']) case final level?) {
      _reserves.add([address, level]);
    }
    // A parent inferred earlier in the batch must be inserted before a
    // direct observation of that body, including its initial timestamp.
    if (_inferred.contains((address, id))) flush();
    final name = _name(event['BodyName']);
    final kind = switch (event['event']) {
      'ScanBaryCentre' => _Kind.barycentre,
      _ when ringOwnerName(name) != null => _Kind.ring,
      _ when isBeltCluster(name) => _Kind.beltCluster,
      _ when _name(event['StarType']) != null => _Kind.star,
      _ when _name(event['PlanetClass']) != null => _Kind.planet,
      _ => _Kind.unknown,
    };
    final time = event['timestamp'];
    final utc = time is String ? DateTime.tryParse(time) : null;
    final at = utc != null && utc.isUtc
        ? utc.millisecondsSinceEpoch ~/ 1000
        : null;
    final anomaly = _number(event['MeanAnomaly']);
    final parents = BodyParent.listFrom(event['Parents']);
    final first = parents.firstOrNull;
    _measurements.add([
      address,
      id,
      kind.index,
      at ?? 0,
      anomaly,
      anomaly == null ? null : at,
      name,
      first?.id,
      first == null ? null : _parentKind(first).index,
      // ScanOrganic also has ScanType, but describes the sampling stage.
      event['event'] == 'Scan' ? _name(event['ScanType']) : null,
      for (final k in _text.keys) event[k] is String ? event[k] : null,
      for (final k in _numbers.keys) _number(event[k]),
      for (final k in _integers.keys) event[k] is int ? event[k] : null,
      for (final k in _flags.keys)
        event[k] is bool ? (event[k] == true ? 1 : 0) : null,
      for (final k in _groups.keys) _components(k, event[k]),
    ]);
    for (final (i, body) in parents.indexed) {
      final parent = parents.elementAtOrNull(i + 1);
      _inferred.add((address, body.id));
      _parents.add([
        address,
        body.id,
        _parentKind(body).index,
        at ?? 0,
        parent?.id,
        parent == null ? null : _parentKind(parent).index,
      ]);
    }
    return true;
  }

  /// Returns measured stars and planets, with their barycentres. Commander
  /// flags are applied by the caller when a particular commander is selected.
  static Future<List<SystemBody>> read(DatabaseExecutor db, int address) async {
    final rows = await db.query(
      'body',
      where: 'system_address = ?',
      whereArgs: [address],
    );
    return fromRows(rows);
  }

  static List<SystemBody> fromRows(List<Map<String, Object?>> rows) {
    final links = <int, BodyParent>{};
    final rings = <String, Set<String>>{};
    for (final row in rows) {
      if (row['parent_id'] case final int parent) {
        final kind = _Kind.values[row['parent_kind'] as int];
        links[row['body_id'] as int] = BodyParent(kind.type, parent);
      }
      if (row['name'] case final String name) {
        final owner = ringOwnerName(name);
        if (owner != null) (rings[owner] ??= {}).add(name);
      }
    }
    final result = <SystemBody>[];
    final belts = BeltScans();
    for (final row in rows) {
      if (row['kind'] == _Kind.beltCluster.index) {
        final ring = links[row['body_id']];
        if (ring != null && ring.type == 'Ring') {
          belts.observe(
            links[ring.id],
            row['body_id'] as int,
            row['name'] as String?,
            row['distance_ls'],
          );
        }
        continue;
      }
      final barycentre = row['kind'] == _Kind.barycentre.index;
      if (!barycentre &&
          row['star_type'] == null &&
          row['planet_class'] == null) {
        continue;
      }
      final id = row['body_id'] as int;
      final parents = <Map<String, Object?>>[];
      final seen = {(_Kind.values[row['kind'] as int].type, id)};
      for (
        var p = links[id];
        p != null && seen.add((p.type, p.id));
        p = links[p.id]
      ) {
        parents.add(p.toJson());
      }
      final scan = <String, dynamic>{
        'event': barycentre ? 'ScanBaryCentre' : 'Scan',
        'BodyID': id,
        'BodyName': row['name'],
        'Parents': parents,
        'MeanAnomaly': row['mean_anomaly'],
        if (row['anomaly_epoch'] case final int epoch)
          'timestamp': DateTime.fromMillisecondsSinceEpoch(
            epoch * 1000,
            isUtc: true,
          ).toIso8601String(),
        for (final field in _direct.entries) field.key: row[field.value],
        for (final field in _flags.entries)
          if (row[field.value] case final int value) field.key: value == 1,
      };
      for (final field in _groups.entries) {
        final encoded = row[field.value] as String?;
        final values = encoded == null
            ? <String, dynamic>{}
            : jsonDecode(encoded) as Map<String, dynamic>;
        if (field.key == 'Rings') {
          for (final name in rings[row['name']] ?? const <String>{}) {
            values[name] ??= {'Name': name};
          }
        }
        if (values.isNotEmpty) {
          scan[field.key] = field.key == 'Composition'
              ? values
              : values.values.toList();
        }
      }
      final body = SystemBody.fromScan(scan, scannedByPlayer: false);
      if (body != null && (barycentre || body.countsForDiscovery)) {
        result.add(body);
      }
    }
    return result.map(belts.attach).toList();
  }
}

// Persisted by index. Null is the journal's term for a barycentre.
enum _Kind {
  unknown('Unknown'),
  star('Star'),
  planet('Planet'),
  barycentre('Null'),
  ring('Ring'),
  beltCluster('BeltCluster');

  const _Kind(this.type);
  final String type;
}

_Kind _parentKind(BodyParent parent) => switch (parent.kind) {
  BodyKind.star => _Kind.star,
  BodyKind.planet => _Kind.planet,
  BodyKind.barycentre => _Kind.barycentre,
  null => parent.type == 'Ring' ? _Kind.ring : _Kind.unknown,
};

num? _number(Object? v) => v is num && v.isFinite ? v : null;
String? _name(Object? v) => v is String && v.isNotEmpty ? v : null;

// Key lists by component so json_patch can preserve earlier elements and
// measurements on partial scans. A ring's mapped flag is commander-specific.
String? _components(String key, Object? raw) {
  if (raw == null) return null;
  final values = <String, Object>{};
  if (raw is List) {
    for (final item in raw.whereType<Map<String, dynamic>>()) {
      if (_name(item['Name']) case final name?) {
        values[name] = {
          for (final field in item.entries)
            if (field.key != 'WasMapped' &&
                (field.value is String || _number(field.value) != null))
              field.key: field.value,
        };
      }
    }
  } else if (raw is Map<String, dynamic>) {
    // Solid composition and the legacy Materials dictionary.
    for (final field in raw.entries) {
      if (_number(field.value) case final n?) {
        values[field.key] = key == 'Materials'
            ? {'Name': field.key, 'Percent': n}
            : n;
      }
    }
  }
  return values.isEmpty ? null : jsonEncode(values);
}
