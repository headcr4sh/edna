import 'dart:convert';

import 'package:edna/galaxy_map/journal_writer.dart';
import 'package:edna/galaxy_map/system_address.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseExecutor;

/// A drop doesn't carry a system or a body. The next exit can supply both,
/// even when a live import committed its cursor between the two events.
final class StationObservations {
  StationObservations(String? pending) {
    if (pending != null) _drop = jsonDecode(pending) as Map<String, dynamic>;
  }

  Map<String, Object?>? _drop;
  String? get pending => _drop == null ? null : jsonEncode(_drop);
  void clearDrop() => _drop = null;
  final rows = <int, List<Map<String, Object?>>>{};

  static final _carrier = RegExp(
    r'(?:^|\s)[A-Z0-9]{3}-[A-Z0-9]{3}$|\|\s*[A-Z0-9]{4}$',
  );
  static const _mobile = {
    'FleetCarrier',
    'SquadronCarrier',
    'MegaShip',
    'SpaceConstructionDepot',
    'PlanetaryConstructionDepot',
  };
  static final _site = RegExp(r'^(?:Orbital|Planetary) Construction Site: +');
  static bool _permanentSignal(Object? type) =>
      type == 'Outpost' ||
      type == 'Installation' ||
      type is String && type.startsWith('Station') && type != 'StationMegaShip';

  static String? _name(Object? raw) {
    if (raw is! String) return null;
    final name = raw.trim();
    if (name.isEmpty ||
        name.startsWith(r'$') ||
        _carrier.hasMatch(name) ||
        name.startsWith('Rescue Ship - ') ||
        name == 'System Colonisation Ship' ||
        name == 'Stronghold Carrier') {
      return null;
    }
    return name;
  }

  void apply(Map<String, dynamic> event, int? current) {
    final kind = event['event'];
    if (kind == 'FSSSignalDiscovered') {
      final value = event['SignalType'];
      if (event['TimeRemaining'] != null ||
          event['USSType'] != null ||
          (value == null
              ? event['IsStation'] != true
              : !_permanentSignal(value))) {
        return;
      }
    }
    final at = event['timestamp'] is String
        ? event['timestamp'] as String
        : null;
    final address = event['SystemAddress'] == null
        ? current
        : parseSystemAddress(event['SystemAddress']);
    final market = event['MarketID'];
    final marketId = market is int && market > 0 ? market : null;
    final type = event['StationType'];
    String? name;
    String? signal;
    String? source;
    int? ownBody;
    int? id = marketId;
    switch (kind) {
      case 'SupercruiseDestinationDrop':
        final target = _name(event['Type']);
        _drop = target == null
            ? null
            : {'name': target, 'market': marketId, 'system': current, 'at': at};
        return;
      case 'SupercruiseExit':
        final drop = _drop;
        _drop = null;
        if (drop == null ||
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
        name = drop['name'] as String;
        id = drop['market'] as int?;
        if (event['BodyType'] == 'Station') {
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
        source = 'ApproachSettlement';
      case 'DockingRequested' || 'DockingGranted' || 'Docked':
        name = _name(event['StationName']);
      case 'FSSSignalDiscovered':
        signal = event['SignalType'] as String?;
        name = _name(event['SignalName']);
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
    if (address == null ||
        address < 0 ||
        name == null ||
        _mobile.contains(type)) {
      return;
    }
    // Keep a building site's placement as a hint only. The completed
    // facility needs its own observation and may have a different market.
    final site = _site.hasMatch(name);
    if (site) {
      if (source == null) return;
      name = name.replaceFirst(_site, '');
      id = null;
      source = 'ConstructionSite';
    }
    final pads = event['LandingPads'];
    final body = event['BodyID'];
    final parent = source != null && body is int && body >= 0 ? body : null;
    (rows[address] ??= []).add({
      'system_address': address, 'name': name, 'market_id': id,
      // A drop can also be a mobile megaship. Don't publish the location
      // until a station signal, docking or settlement event identifies it.
      if (!site && kind != 'SupercruiseExit') 'identified': 1,
      if (kind == 'ApproachSettlement') 'surface': 1,
      'signal_type': signal, 'station_type': type, 'station_body_id': ownBody,
      'parent_body_id': parent,
      if (parent != null) ...{
        'parent_name': event['BodyName'] ?? event['Body'],
        'parent_source': source,
      },
      'latitude': event['Latitude'], 'longitude': event['Longitude'],
      'distance_ls': event['DistFromStarLS'],
      if (!site) ...{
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
            field: jsonEncode(items),
      },
      'first_seen': at, 'last_seen': at,
    });
  }
}

/// One local identity across the initial FSS signal, the first known
/// MarketID and later visits. A market is not required for installations.
abstract final class StationStore {
  static const _fields = {
    'system_address': 'INTEGER NOT NULL',
    'name': 'TEXT NOT NULL COLLATE NOCASE',
    'identified': 'INTEGER',
    'surface': 'INTEGER',
    'market_id': 'INTEGER',
    'signal_type': 'TEXT',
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
    'economies': 'TEXT',
    'services': 'TEXT',
    'pads_small': 'INTEGER',
    'pads_medium': 'INTEGER',
    'pads_large': 'INTEGER',
    'first_seen': 'TEXT',
    'last_seen': 'TEXT',
  };

  static Future<void> create(Database db) async {
    await db.execute(
      'CREATE TABLE station (id INTEGER PRIMARY KEY, '
      '${_fields.entries.map((e) => '${e.key} ${e.value}').join(', ')}, '
      'UNIQUE(system_address, market_id))',
    );
    await db.execute(
      'CREATE INDEX station_name ON station(system_address, name)',
    );
  }

  // Primary identity is the market within its system. FSS usually arrives
  // first, without a market. Only use its name when it is unambiguous.
  // Read once per system/file so the live batch and startup writer both see
  // earlier observations in the same file, including newly renamed ports.
  static Future<void> write(
    JournalWriter txn,
    StationObservations observations,
    Set<int> changed,
  ) async {
    for (final entry in observations.rows.entries) {
      final address = entry.key;
      final rows = [
        for (final row in await txn.query(
          'SELECT * FROM station WHERE system_address=?',
          [address],
        ))
          Map<String, Object?>.of(row),
      ];
      final dirty = <Map<String, Object?>>{};
      for (final incoming in entry.value) {
        final market = incoming['market_id'];
        final name = (incoming['name']! as String).toLowerCase();
        final sameName = rows
            .where((r) => (r['name']! as String).toLowerCase() == name)
            .toList();
        if (market == null && sameName.length > 1) continue;
        // A named drop without a market can be anything from a beacon
        // to debris. It can only locate an already identified facility.
        if (market == null &&
            sameName.isEmpty &&
            incoming['identified'] == null &&
            incoming['parent_source'] != 'ConstructionSite') {
          continue;
        }
        final known = market == null
            ? null
            : rows.where((r) => r['market_id'] == market).firstOrNull;
        final candidate =
            sameName.length == 1 &&
                (market == null || sameName.single['market_id'] == null)
            ? sameName.single
            : null;
        final target = known ?? candidate ?? <String, Object?>{};
        if (known == null && candidate == null) rows.add(target);
        // FSS may report the new name before the first docking reveals
        // the unchanged market. Keep the existing identity and its facts.
        if (known != null && candidate != null) {
          _merge(known, candidate);
          rows.remove(candidate);
          dirty.remove(candidate);
          if (candidate['id'] case final int id) {
            txn.execute('DELETE FROM station WHERE id=?', [id]);
          }
        }
        _merge(target, incoming);
        dirty.add(target);
      }
      if (dirty.isNotEmpty) changed.add(address);
      for (final row in dirty) {
        txn.execute(_upsert, [
          row['id'],
          for (final key in _fields.keys) row[key],
        ]);
      }
    }
  }

  static final _upsert =
      '''
    INSERT INTO station (id, ${_fields.keys.join(',')})
    VALUES (?,${List.filled(_fields.length, '?').join(',')})
    ON CONFLICT(id) DO UPDATE SET
    ${_fields.keys.map((key) => '$key=excluded.$key').join(',')}
  ''';

  // Timestamps are ISO-8601 UTC from the journal. A direct surface fix
  // outranks a nearby body at an exit, which outranks a former building site.
  static int _rank(Object? source) => switch (source) {
    'ApproachSettlement' => 3,
    'Location' || 'SupercruiseExit' => 2,
    'ConstructionSite' => 1,
    _ => 0,
  };

  static void _merge(
    Map<String, Object?> target,
    Map<String, Object?> incoming,
  ) {
    final newer =
        (incoming['last_seen'] as String? ?? '').compareTo(
          target['last_seen'] as String? ?? '',
        ) >=
        0;
    final rank =
        _rank(incoming['parent_source']) - _rank(target['parent_source']);
    for (final MapEntry(:key, :value) in incoming.entries) {
      // Malformed optional journal fields must not prevent a whole file
      // (and its cursor) from being committed or replace usable data.
      if (value == null || key == 'id') continue;
      if (switch (_fields[key]) {
        'INTEGER' || 'INTEGER NOT NULL' => value is! int,
        'REAL' => value is! num || !value.isFinite,
        _ => value is! String || value.trim().isEmpty,
      }) {
        continue;
      }
      if (key == 'first_seen') {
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

  static Future<List<SystemStation>> read(
    DatabaseExecutor db,
    int address,
  ) async {
    final rows = await db.rawQuery(
      'SELECT * FROM station WHERE system_address=? AND identified=1 ORDER BY name,id',
      [address],
    );
    return [
      for (final row in rows)
        SystemStation.fromJson({
          for (final entry in row.entries)
            if (entry.value != null && entry.key != 'system_address')
              entry.key: entry.key == 'services' || entry.key == 'economies'
                  ? jsonDecode(entry.value as String)
                  : entry.value,
        }),
    ];
  }
}
