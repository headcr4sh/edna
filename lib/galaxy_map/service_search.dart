import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/network/protocol.dart' show DataKind;

/// What the player looks for around them.
enum ServiceKind {
  /// The nearest station of any kind.
  nearest,

  /// Record Cleaner (`UnderworldContact`): pays off fines and bounties. Since
  /// game 4.5 it replaces the Interstellar Factors Contact, and only some
  /// criminal systems have one.
  recordCleaner,
  materialTraderRaw,
  materialTraderManufactured,
  materialTraderEncoded,
  technologyBrokerHuman,
  technologyBrokerGuardian,

  /// A station with a large landing pad.
  largePad,

  /// A system with a main star the ship can scoop fuel from.
  scoopable,

  /// A system colonised by players (Spansh's `is_colonised`), not one that
  /// was populated before the colonisation of the game began.
  colony;

  /// Whether the answer lists systems, not stations.
  bool get isSystem => this == scoopable || this == colony;
}

/// The spectral classes one can scoop fuel from, as Spansh names the stars:
/// K, G, B, F, O, A and M.
const List<String> scoopableStars = [
  'K (Yellow-Orange) Star',
  'G (White-Yellow) Star',
  'B (Blue-White) Star',
  'F (White) Star',
  'O (Blue-White) Star',
  'A (Blue-White) Star',
  'M (Red dwarf) Star',
];

/// Stations further than this from their star are too far for EDDI too.
const int maxArrivalLs = 10000;

/// One answer: a station in a system, or - for [ServiceKind.isSystem] - a
/// system with its star.
class ServiceResult {
  const ServiceResult({
    required this.name,
    required this.system,
    required this.distanceLy,
    this.arrivalLs,
    this.largePad,
    this.planetary,
    this.stationType,
    this.star,
    this.location,
    this.population,
    this.faction,
  });

  /// The station, or the system for [ServiceKind.isSystem].
  final String name;
  final String system;
  final double distanceLy;
  final double? arrivalLs;
  final bool? largePad;
  final bool? planetary;
  final String? stationType;

  /// The main star, for systems.
  final String? star;

  /// Where the system is, for systems Spansh gave a position.
  final GalaxySystem? location;

  /// The people living in the system, and its controlling faction, for
  /// systems.
  final int? population;
  final String? faction;
}

/// A question to Spansh, see `DataKind.spanshStations` and `spanshSystems`.
class ServiceQuery {
  const ServiceQuery(this.kind, this.reference, {this.size = 15});

  final ServiceKind kind;

  /// The system to measure from.
  final String reference;
  final int size;

  DataKind get dataKind =>
      kind.isSystem ? DataKind.spanshSystems : DataKind.spanshStations;

  /// The request object of the Spansh search.
  Map<String, Object?> toRequest() {
    final filters = <String, Object?>{};
    if (kind == ServiceKind.colony) {
      filters['is_colonised'] = {'value': true};
    } else if (kind.isSystem) {
      filters['bodies'] = [
        {
          'type': {
            'value': ['Star'],
          },
          'subtype': {'value': scoopableStars},
          'is_main_star': {'value': true},
        },
      ];
    } else {
      filters['distance_to_arrival'] = {
        'value': [0, maxArrivalLs],
        'comparison': '<=>',
      };
      switch (kind) {
        case ServiceKind.recordCleaner:
          filters['services'] = [
            {'name': 'UnderworldContact'},
          ];
        case ServiceKind.materialTraderRaw:
          filters['material_trader'] = {
            'value': ['Raw'],
          };
        case ServiceKind.materialTraderManufactured:
          filters['material_trader'] = {
            'value': ['Manufactured'],
          };
        case ServiceKind.materialTraderEncoded:
          filters['material_trader'] = {
            'value': ['Encoded'],
          };
        case ServiceKind.technologyBrokerHuman:
          filters['technology_broker'] = {
            'value': ['Human'],
          };
        case ServiceKind.technologyBrokerGuardian:
          filters['technology_broker'] = {
            'value': ['Guardian'],
          };
        case ServiceKind.largePad:
          filters['has_large_pad'] = {'value': true};
        case ServiceKind.nearest || ServiceKind.scoopable || ServiceKind.colony:
          break;
      }
    }
    return {
      'filters': filters,
      'sort': [
        {
          'distance': {'direction': 'asc'},
        },
      ],
      'size': size,
      'page': 0,
      'reference_system': reference,
    };
  }

  /// The results of [data], an answer of Spansh, the nearest first. Entries
  /// which are not understood are left out.
  List<ServiceResult> parse(final Object? data) {
    final results = data is Map ? data['results'] : null;
    final list = <ServiceResult>[];
    if (results is List) {
      for (final r in results) {
        if (r is! Map || r['distance'] is! num) continue;
        if (kind.isSystem) {
          if (r['name'] is! String) continue;
          final bodies = r['bodies'];
          final main = bodies is List
              ? bodies
                    .whereType<Map<dynamic, dynamic>>()
                    .where((b) => b['is_main_star'] == true)
                    .firstOrNull
              : null;
          final name = r['name'] as String;
          final id64 = r['id64'];
          final (x, y, z) = (r['x'], r['y'], r['z']);
          list.add(
            ServiceResult(
              name: name,
              system: name,
              distanceLy: (r['distance'] as num).toDouble(),
              star: main?['subtype'] is String
                  ? main!['subtype'] as String
                  : null,
              location: id64 is num && x is num && y is num && z is num
                  ? GalaxySystem(
                      name: name,
                      x: x.toDouble(),
                      y: y.toDouble(),
                      z: z.toDouble(),
                      address: id64.toInt(),
                      addressKey: '${id64.toInt()}',
                    )
                  : null,
              population: r['population'] is num
                  ? (r['population'] as num).toInt()
                  : null,
              faction: r['controlling_minor_faction'] is String
                  ? r['controlling_minor_faction'] as String
                  : null,
            ),
          );
        } else {
          if (r['name'] is! String || r['system_name'] is! String) continue;
          list.add(
            ServiceResult(
              name: r['name'] as String,
              system: r['system_name'] as String,
              distanceLy: (r['distance'] as num).toDouble(),
              arrivalLs: r['distance_to_arrival'] is num
                  ? (r['distance_to_arrival'] as num).toDouble()
                  : null,
              largePad: r['has_large_pad'] is bool
                  ? r['has_large_pad'] as bool
                  : null,
              planetary: r['is_planetary'] is bool
                  ? r['is_planetary'] as bool
                  : null,
              stationType: r['type'] is String ? r['type'] as String : null,
            ),
          );
        }
      }
    }
    return list..sort((a, b) {
      final d = a.distanceLy.compareTo(b.distanceLy);
      return d != 0
          ? d
          : (a.arrivalLs ?? double.infinity).compareTo(
              b.arrivalLs ?? double.infinity,
            );
    });
  }
}

/// Asks Spansh, through the server on clients, see [RemoteData].
class ServiceSearch {
  ServiceSearch({final RemoteData? data}) : _data = data ?? RemoteData.instance;

  final RemoteData _data;

  Future<List<ServiceResult>> find(final ServiceQuery query) async =>
      query.parse(await _data.get(query.dataKind, query.toRequest()));
}
