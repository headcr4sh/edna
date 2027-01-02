import 'dart:convert';

import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/galaxy_map/journal_writer.dart';
import 'package:edna/galaxy_map/system_address.dart';
import 'package:edna/player_state/state_table_store.dart' show StateTableStore;
import 'package:edna/system_map/system_station.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseExecutor;

/// A drop doesn't carry a system or a body. The next exit can supply both,
/// even when a live import committed its cursor between the two events.
final class StationObservations {
  StationObservations(String? pending, this._types) {
    if (pending != null) {
      final drop = jsonDecode(pending) as Map<String, dynamic>;
      if (drop['market'] case final int id when id > 0) _drop = drop;
    }
  }

  Map<String, Object?>? _drop;
  String? get pending => _drop == null ? null : jsonEncode(_drop);
  void clearDrop() => _drop = null;

  // A depot is never a permanent station. Carry the body of its approach
  // through to Docked only for the same market in the same system.
  int? siteParent;
  static bool _construction(Object? value) =>
      value is String &&
      (_site.hasMatch(value) ||
          value.startsWith(r'$EXT_PANEL_ColonisationShip;') ||
          value == 'System Colonisation Ship');
  final _byMarket = <int, List<Map<String, Object?>>>{};
  final _carrierNames = <String, ({String name, int at})>{};
  final encounters =
      <
        ({
          String fid,
          int address,
          int market,
          String name,
          DateTime at,
          bool docked,
        })
      >[];
  final _confirmed = <(int, int)>{};

  // FSS supplies the shape on arrival, often minutes before a drop supplies
  // the market ID. Only use names within the same visit, never as identity.
  static const signalTypes = {
    'StationDodec': 'Dodec',
    'StationCoriolis': 'Coriolis',
    'StationONeilOrbis': 'Orbis',
    'StationONeilCylinder': 'Orbis',
    'StationBernalSphere': 'StationBernalSphere',
    'StationAsteroid': 'AsteroidBase',
    'Outpost': 'Outpost',
    'Installation': 'Installation',
  };
  final Map<(int, String), String?> _types;

  static final _carrier = RegExp(
    r'(?:^|\s)[A-Z0-9]{3}-[A-Z0-9]{3}$|\|\s*[A-Z0-9]{4}$',
  );
  static const _mobile = {
    'FleetCarrier',
    'SquadronCarrier',
    'MegaShip',
    'Megaship',
    'SpaceConstructionDepot',
    'PlanetaryConstructionDepot',
  };
  static final _site = RegExp(r'^(?:Orbital|Planetary) Construction Site: +');

  static String? _name(Object? raw) {
    if (raw is! String) return null;
    final name = raw.trim();
    if (name.isEmpty ||
        name.startsWith(r'$') ||
        _carrier.hasMatch(name) ||
        _construction(name) ||
        name.startsWith('Rescue Ship - ') ||
        name == 'Stronghold Carrier') {
      return null;
    }
    return name;
  }

  void apply(Map<String, dynamic> event, int? current, [String? fid]) {
    siteParent = null;
    final kind = event['event'];
    final at = event['timestamp'] is String
        ? event['timestamp'] as String
        : null;
    final address = event['SystemAddress'] == null
        ? current
        : parseSystemAddress(event['SystemAddress']);
    if (kind == 'Commander' ||
        kind == 'StartJump' && event['JumpType'] == 'Hyperspace') {
      _types.clear();
    } else if (kind == 'FSDJump' ||
        kind == 'CarrierJump' ||
        kind == 'Location') {
      // The game can emit the destination signals before the arrival.
      _types.removeWhere((key, _) => key.$1 != address);
    }
    if (kind == 'FSSSignalDiscovered') {
      if (SurveySystemSignal.fleetCallsign(event) case final callsign?) {
        final name = SurveySystemSignal.displayName(event);
        if (name == null || name == callsign || at == null) return;
        final time = DateTime.tryParse(at)?.millisecondsSinceEpoch;
        if (time != null && time >= (_carrierNames[callsign]?.at ?? 0)) {
          _carrierNames[callsign] = (name: name, at: time);
        }
        return;
      }
      final name = _name(event['SignalName']);
      final type = signalTypes[event['SignalType']];
      if (address != null &&
          event['SystemAddress'] != null &&
          name != null &&
          type != null) {
        _types.update(
          (address, name),
          (old) => old == type ? type : null,
          ifAbsent: () => type,
        );
      }
      return;
    }
    final market = event['MarketID'];
    int? marketId = market is int && market > 0 ? market : null;
    final type = event['StationType'];
    String? name;
    String? source;
    int? ownBody;
    switch (kind) {
      case 'SupercruiseDestinationDrop':
        final target = _name(event['Type']);
        _drop =
            marketId != null && (target != null || _construction(event['Type']))
            ? {'name': target, 'market': marketId, 'system': current, 'at': at}
            : null;
        return;
      case 'SupercruiseExit':
        final drop = _drop;
        _drop = null;
        if (drop == null ||
            drop['siteParent'] != null ||
            (drop['system'] != null && drop['system'] != address)) {
          return;
        }
        final from = DateTime.tryParse('${drop['at']}');
        final to = DateTime.tryParse('$at');
        if (from != null &&
            to != null &&
            (to.isBefore(from) || to.difference(from).inSeconds > 30)) {
          return;
        }
        name = drop['name'] as String?;
        marketId = drop['market'] as int;
        if (event['BodyType'] == 'Station') {
          if (name == null) return;
          if (event['Body'] != name) return;
          if (event['BodyID'] case final int body) ownBody = body;
        } else if (event['BodyType'] == 'Planet' ||
            event['BodyType'] == 'Star') {
          source = 'SupercruiseExit';
        } else {
          return;
        }
      case 'Location':
        clearDrop();
        if (event['Docked'] != true) return;
        name = _name(event['StationName']);
        if (event['BodyType'] == 'Station') {
          if (event['BodyID'] case final int body) ownBody = body;
        } else if (event['BodyType'] == 'Planet' ||
            event['BodyType'] == 'Star') {
          source = 'Location';
        }
      case 'ApproachSettlement':
        name = _name(event['Name']);
        if (name == null && !_construction(event['Name'])) return;
        source = 'ApproachSettlement';
      case 'DockingRequested' || 'DockingGranted' || 'Docked':
        name = _name(event['StationName']);
        if (kind == 'Docked' && _drop?['siteParent'] != null) {
          if (_drop?['market'] == marketId && _drop?['system'] == address) {
            siteParent = _drop?['siteParent'] as int;
          }
          clearDrop();
        }
      case 'SupercruiseEntry' ||
          'StartJump' ||
          'FSDJump' ||
          'CarrierJump' ||
          'Commander' ||
          'LoadGame':
        clearDrop();
        return;
      default:
        return;
    }
    if (address == null || address < 0 || marketId == null) return;
    final body = event['BodyID'];
    final parent = source != null && body is int && body >= 0 ? body : null;
    if (name == null) {
      if (parent != null &&
          (kind == 'SupercruiseExit' || kind == 'ApproachSettlement')) {
        _drop = {'market': marketId, 'system': address, 'siteParent': parent};
      }
      return;
    }
    if (_mobile.contains(type)) return;
    // A Station exit can also be a mobile megaship. It can supply a
    // station body ID, but needs an independent observation of this market.
    if (kind != 'SupercruiseExit' || source != null) {
      _confirmed.add((address, marketId));
    }
    if (fid != null && at != null) {
      final time = DateTime.tryParse(at);
      if (time != null) {
        encounters.add((
          fid: fid,
          address: address,
          market: marketId,
          name: name,
          at: time,
          docked: kind == 'Docked' || kind == 'Location',
        ));
      }
    }
    final pads = event['LandingPads'];
    (_byMarket[marketId] ??= []).add({
      'system_address': address,
      'name': name,
      'market_id': marketId,
      if (kind == 'ApproachSettlement') 'surface': 1,
      'station_type':
          (type == null || type == 'SurfaceStation') &&
              kind != 'ApproachSettlement' &&
              event['Latitude'] == null
          ? _types[(address, name)] ?? type
          : type,
      'station_body_id': ownBody,
      'parent_body_id': parent,
      if (parent != null) ...{
        'parent_name': event['BodyName'] ?? event['Body'],
        'parent_source': source,
      },
      'latitude': event['Latitude'],
      'longitude': event['Longitude'],
      'distance_ls': event['DistFromStarLS'],
      'economy': event['StationEconomy'],
      'economy_label': event['StationEconomy_Localised'],
      if (pads is Map) ...{
        'pads_small': pads['Small'],
        'pads_medium': pads['Medium'],
        'pads_large': pads['Large'],
      },
      for (final (key, field) in const [
        ('StationServices', 'services'),
        ('StationEconomies', 'economies'),
      ])
        if (event[key] case final List<dynamic> items when items.isNotEmpty)
          field: items,
      'first_seen': at,
      'last_seen': at,
    });
  }
}

/// Names can change and even swap. Only a market identifies a facility.
abstract final class StationStore {
  static const _fields = {
    'system_address': 'INTEGER NOT NULL',
    'name': 'TEXT NOT NULL COLLATE NOCASE',
    'surface': 'INTEGER',
    'market_id': 'INTEGER NOT NULL',
    'station_type': 'TEXT',
    'station_body_id': 'INTEGER',
    'parent_body_id': 'INTEGER',
    'parent_name': 'TEXT',
    'parent_source': 'TEXT',
    'latitude': 'REAL',
    'longitude': 'REAL',
    'distance_ls': 'REAL',
    'economy': 'TEXT',
    'economy_label': 'TEXT',
    'pads_small': 'INTEGER',
    'pads_medium': 'INTEGER',
    'pads_large': 'INTEGER',
    'first_seen': 'TEXT',
    'last_seen': 'TEXT',
  };

  static Future<void> create(Database db) async {
    await db.execute(
      'CREATE TABLE station ('
      '${_fields.entries.map((e) => '${e.key} ${e.value}').join(', ')}, '
      "CHECK(typeof(market_id)='integer' AND market_id>0), "
      'PRIMARY KEY(market_id)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE INDEX station_name ON station(system_address, name)',
    );
    await _createLists(db);
  }

  static Future<void> _createLists(DatabaseExecutor db) async {
    for (final (table, columns) in const [
      (
        'station_economy',
        'name TEXT NOT NULL, label TEXT, proportion REAL NOT NULL',
      ),
      ('station_service', 'name TEXT NOT NULL'),
    ]) {
      await db.execute(
        'CREATE TABLE IF NOT EXISTS $table (market_id INTEGER NOT NULL '
        'REFERENCES station(market_id) ON DELETE CASCADE, '
        'position INTEGER NOT NULL, $columns, '
        'PRIMARY KEY(market_id, position)) WITHOUT ROWID',
      );
    }
  }

  /// Takes over what versions before 33 kept as JSON in the row of the station.
  static Future<void> takeJson(DatabaseExecutor db) async {
    if (!await StateTableStore.has(db, 'station', 'services')) return;
    await _createLists(db);
    await db.execute(
      'INSERT INTO station_economy '
      "SELECT s.market_id, j.key, json_extract(j.value, '\$.Name'), "
      "json_extract(j.value, '\$.Name_Localised'), "
      "json_extract(j.value, '\$.Proportion') "
      'FROM station s, json_each(s.economies) j '
      "WHERE s.economies IS NOT NULL AND json_extract(j.value, '\$.Name') "
      "IS NOT NULL AND json_extract(j.value, '\$.Proportion') IS NOT NULL",
    );
    await db.execute(
      'INSERT INTO station_service SELECT s.market_id, j.key, j.value '
      "FROM station s, json_each(s.services) j WHERE j.type = 'text'",
    );
    await db.execute('ALTER TABLE station DROP COLUMN economies');
    await db.execute('ALTER TABLE station DROP COLUMN services');
  }

  // One bound argument even for a large system. The child tables use
  // (market_id, position) as their primary key, in journal order.
  static const _markets = 'market_id IN (SELECT value FROM json_each(?))';

  static Future<Map<int, Map<String, List<Object?>>>> _lists(
    Future<List<Map<String, Object?>>> Function(String sql, List<Object?> args)
    query,
    Iterable<int> markets,
  ) async {
    if (markets.isEmpty) return const {};
    final args = [jsonEncode(markets.toList())];
    final result = <int, Map<String, List<Object?>>>{};
    for (final (table, field) in const [
      ('station_economy', 'economies'),
      ('station_service', 'services'),
    ]) {
      final rows = await query(
        'SELECT * FROM $table WHERE $_markets ORDER BY market_id, position',
        args,
      );
      for (final row in rows) {
        final station = result[row['market_id']! as int] ??= {};
        (station[field] ??= []).add(
          field == 'services'
              ? row['name']
              : {
                  'Name': row['name'],
                  'Name_Localised': ?row['label'],
                  'Proportion': row['proportion'],
                },
        );
      }
    }
    return result;
  }

  static void _writeLists(JournalWriter txn, Map<String, Object?> row) {
    final market = row['market_id'];
    for (final (field, insert, values) in [
      (
        'economies',
        'station_economy VALUES (?, ?, ?, ?, ?)',
        (Object? e) => switch (e) {
          {'Name': final String name, 'Proportion': final num share} => [
            name,
            (e as Map)['Name_Localised'] as String?,
            share,
          ],
          _ => null,
        },
      ),
      (
        'services',
        'station_service VALUES (?, ?, ?)',
        (Object? s) => s is String ? [s] : null,
      ),
    ]) {
      final items = row[field];
      if (items is! List) continue;
      txn.execute('DELETE FROM ${insert.split(' ').first} WHERE market_id=?', [
        market,
      ]);
      for (final (i, item) in items.indexed) {
        if (values(item) case final cells?) {
          txn.execute('INSERT INTO $insert', [market, i, ...cells]);
        }
      }
    }
  }

  // Keep local corrections across journal replay. A NULL name hides the
  // market until the next, strictly newer, confirmed observation.
  static Future<void> createEdits(Database db) => db.execute(
    'CREATE TABLE IF NOT EXISTS station_edit ('
    'market_id INTEGER PRIMARY KEY, edited_at INTEGER NOT NULL, name TEXT)',
  );

  // Keep the last complete label, never a carrier's location or presence.
  /// The type of station the signals of this visit told, for the position of
  /// `journal_read`; `NULL` if two of the same name differ.
  static Future<void> createHints(final DatabaseExecutor db) => db.execute(
    'CREATE TABLE IF NOT EXISTS station_hint ('
    'system_address INTEGER NOT NULL, name TEXT NOT NULL, type TEXT, '
    'PRIMARY KEY (system_address, name)) WITHOUT ROWID',
  );

  static Future<Map<(int, String), String?>> readHints(
    final DatabaseExecutor db,
  ) async => {
    for (final row in await db.query('station_hint'))
      (row['system_address']! as int, row['name']! as String):
          row['type'] as String?,
  };

  static void writeHints(
    final void Function(String sql, List<Object?> arguments) execute,
    final Map<(int, String), String?> hints,
  ) {
    execute('DELETE FROM station_hint', []);
    for (final MapEntry(key: (address, name), :value) in hints.entries) {
      execute(
        'INSERT INTO station_hint (system_address, name, type) '
        'VALUES (?, ?, ?)',
        [address, name, value],
      );
    }
  }

  static Future<void> createCarrierNames(Database db) => db.execute(
    'CREATE TABLE IF NOT EXISTS carrier_name ('
    'callsign TEXT PRIMARY KEY, name TEXT NOT NULL, observed_at INTEGER NOT NULL) WITHOUT ROWID',
  );

  static Future<int> detach(Database db, int address, int bodyId) =>
      db.transaction((txn) async {
        const matching = 'system_address=? AND parent_body_id=?';
        final args = [address, bodyId];
        await txn.execute(
          'UPDATE station_details SET link_receiver=0 WHERE market_id IN '
          '(SELECT market_id FROM station WHERE $matching) AND link_receiver=1',
          args,
        );
        return txn.rawUpdate(
          'UPDATE station SET parent_body_id=NULL, parent_name=NULL, '
          'parent_source=NULL WHERE $matching',
          args,
        );
      });

  static Future<int?> edit(
    Database db,
    int market,
    String? name,
  ) => db.transaction((txn) async {
    final rows = await txn.rawQuery(
      'SELECT system_address FROM station WHERE market_id=?',
      [market],
    );
    if (rows.isEmpty) return null;
    if (name == null) {
      await txn.execute(_clearReceiver, [market]);
      await txn.execute(_clearDemolition, [market]);
    }
    await txn.execute(
      'INSERT OR REPLACE INTO station_edit (market_id, edited_at, name) '
      'SELECT market_id, MAX(unixepoch(), COALESCE(unixepoch(last_seen), 0)), ? '
      'FROM station WHERE market_id=?',
      [name, market],
    );
    return rows.single['system_address'] as int;
  });

  // One read per distinct market in a file. Fold observations in journal
  // order before writing, also when the live writer batches its statements.
  static Future<void> write(
    JournalWriter txn,
    StationObservations observations,
    Set<int> changed,
  ) async {
    for (final entry in observations._carrierNames.entries) {
      txn.execute(
        'INSERT INTO carrier_name (callsign, name, observed_at) VALUES (?, ?, ?) '
        'ON CONFLICT(callsign) DO UPDATE SET name=excluded.name, observed_at=excluded.observed_at '
        'WHERE excluded.observed_at >= carrier_name.observed_at',
        [entry.key, entry.value.name, entry.value.at],
      );
    }
    if (observations._byMarket.isEmpty) return;
    final existing = {
      for (final row in await txn.query(
        'SELECT * FROM station WHERE $_markets',
        [jsonEncode(observations._byMarket.keys.toList())],
      ))
        row['market_id']! as int: row,
    };
    final lists = await _lists(txn.query, existing.keys);
    for (final entry in observations._byMarket.entries) {
      final market = entry.key;
      final row = <String, Object?>{...?existing[market], ...?lists[market]};
      final previous = row['system_address'] as int?;
      var dirty = false;
      for (final incoming in entry.value) {
        final address = incoming['system_address'] as int;
        if (row['system_address'] != address) {
          if (!observations._confirmed.contains((address, market))) continue;
          if (row.isNotEmpty) {
            // A market can relocate. Never take a body or coordinates
            // from the previous system or move it back during replay.
            if (!_atLeastAsRecent(incoming, row)) continue;
            row.clear();
          }
        }
        _merge(row, incoming);
        dirty = true;
      }
      if (!dirty) continue;
      final current = row['system_address'] as int;
      if (previous != null && previous != current) {
        // Discard data specific to the former system.
        txn.execute(_clearDemolition, [market]);
        txn.execute('DELETE FROM station_details WHERE market_id=?', [market]);
        txn.execute('DELETE FROM station WHERE market_id=?', [market]);
        changed.add(previous);
      } else if (existing[market] case final old?) {
        final type = row['station_type'] as String?;
        if (old['station_type'] != type &&
            facilityLayouts.containsKey(facilityType(type)) &&
            !canBePrimary(type)) {
          txn.execute(
            'UPDATE station_details SET primary_port=0 WHERE market_id=? AND primary_port=1',
            [market],
          );
        }
        if (old['parent_body_id'] != row['parent_body_id']) {
          txn.execute(_clearReceiver, [market]);
        } else if (old['station_type'] != row['station_type']) {
          // A generic station report may be followed by confirmation of
          // the planned type. Keep a choice made for that same type.
          txn.execute('$_clearReceiver AND planned_type IS NOT ?', [
            market,
            row['station_type'],
          ]);
        }
      }
      changed.add(current);
      txn.execute(_upsert, [for (final key in _fields.keys) row[key]]);
      _writeLists(txn, row);
    }
  }

  static const _clearReceiver =
      'UPDATE station_details SET link_receiver=0 WHERE market_id=? AND link_receiver=1';

  static const _clearDemolition =
      'DELETE FROM planned_demolition WHERE market_id=?';

  static final _upsert =
      '''
    INSERT INTO station (${_fields.keys.join(',')})
    VALUES (${List.filled(_fields.length, '?').join(',')})
    ON CONFLICT(market_id) DO UPDATE SET
    ${_fields.keys.where((k) => k != 'market_id').map((key) => '$key=excluded.$key').join(',')}
  ''';

  static bool _atLeastAsRecent(
    Map<String, Object?> incoming,
    Map<String, Object?> row,
  ) =>
      (incoming['last_seen'] as String? ?? '').compareTo(
        row['last_seen'] as String? ?? '',
      ) >=
      0;

  // A direct surface fix outranks a nearby body at an exit.
  static int _rank(Object? source) => switch (source) {
    'ApproachSettlement' => 2,
    'Location' || 'SupercruiseExit' => 1,
    _ => 0,
  };

  static void _merge(
    Map<String, Object?> target,
    Map<String, Object?> incoming,
  ) {
    final newer = _atLeastAsRecent(incoming, target);
    final rank =
        _rank(incoming['parent_source']) - _rank(target['parent_source']);
    for (final MapEntry(:key, :value) in incoming.entries) {
      // Malformed optional journal fields must not prevent a whole file
      // (and its cursor) from being committed or replace usable data.
      if (value == null) continue;
      if (switch (_fields[key]) {
        'INTEGER' || 'INTEGER NOT NULL' => value is! int,
        'REAL' => value is! num || !value.isFinite,
        // The economies and services.
        null => value is! List,
        _ => value is! String || value.trim().isEmpty,
      }) {
        continue;
      }
      if (key == 'station_type' &&
          target[key] != null &&
          (value == 'SurfaceStation' || target[key] == 'SurfaceStation')) {
        // A generic observation neither replaces nor blocks a specific type.
        if (value != 'SurfaceStation') target[key] = value;
      } else if (key == 'first_seen') {
        if (target[key] == null ||
            (value as String).compareTo(target[key] as String) < 0) {
          target[key] = value;
        }
      } else if (key.startsWith('parent_')) {
        if (rank > 0 || rank == 0 && newer) target[key] = value;
      } else if (newer || target[key] == null) {
        target[key] = value;
      }
    }
  }

  static const _stations = '''
    FROM station s
    LEFT JOIN station_details d ON d.market_id=s.market_id AND d.system_address=s.system_address
    LEFT JOIN station_edit e ON e.market_id=s.market_id
      AND e.edited_at >= COALESCE(unixepoch(s.last_seen), 0)
    WHERE (e.market_id IS NULL OR e.name IS NOT NULL)
  ''';

  static const catalogue =
      '''
    SELECT s.*, e.name AS edited_name, d.planned_type, d.subtype, d.layout, d.primary_port, d.link_receiver
    $_stations AND s.system_address=?
  ''';

  /// Resolve a docking grant without loading the entire system.
  static Future<String?> typeByMarket(DatabaseExecutor db, int market) async {
    final rows = await db.rawQuery(
      'SELECT s.market_id, s.name, s.station_type, d.planned_type '
      '$_stations AND s.market_id=?',
      [market],
    );
    return rows.isEmpty
        ? null
        : SystemStation.fromJson(rows.single).resolvedType;
  }

  static Future<List<SystemStation>> read(
    DatabaseExecutor db,
    int address,
  ) async {
    final rows = await db.rawQuery(
      '${catalogue}ORDER BY COALESCE(e.name,s.name) COLLATE NOCASE,s.market_id',
      [address],
    );
    final lists = await _lists(
      db.rawQuery,
      rows.map((row) => row['market_id']! as int),
    );
    return [
      for (final row in rows)
        SystemStation.fromJson({
          for (final entry in row.entries)
            if (entry.value != null &&
                entry.key != 'system_address' &&
                entry.key != 'edited_name')
              entry.key: switch (entry.key) {
                'name' => row['edited_name'] ?? entry.value,
                _ => entry.value,
              },
          ...?lists[row['market_id']],
        }),
    ];
  }
}
