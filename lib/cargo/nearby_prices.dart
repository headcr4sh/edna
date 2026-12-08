import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/protocol.dart' show DataKind;

/// A station which buys a commodity.
class NearbySell {
  const NearbySell({
    required this.station,
    required this.system,
    required this.price,
    required this.distanceLy,
    this.demand,
    this.arrivalLs,
    this.updated,
  });

  final String station;
  final String system;
  final int price;
  final double distanceLy;
  final int? demand;
  final double? arrivalLs;
  final DateTime? updated;
}

/// Where around [reference] a [commodity] sells best, from Spansh
/// (`DataKind.spanshStations` with a market filter). Fleet carriers are
/// left out: their prices are set by players and rarely worth the trip.
class NearbyQuery {
  const NearbyQuery(this.commodity, this.reference, {this.size = 20});

  /// The name of the commodity as Spansh knows it, e.g. "Gold".
  final String commodity;
  final String reference;
  final int size;

  Map<String, Object?> toRequest() => {
    'filters': {
      'market': [
        {
          'name': commodity,
          'demand': {
            'value': [50, 9999999],
            'comparison': '<=>',
          },
        },
      ],
      'distance_to_arrival': {
        'value': [0, 10000],
        'comparison': '<=>',
      },
    },
    'sort': [
      {
        'market_sell_price': [
          {'name': commodity, 'direction': 'desc'},
        ],
      },
    ],
    'size': size,
    'page': 0,
    'reference_system': reference,
  };

  /// The best prices of [data], an answer of Spansh, highest first.
  List<NearbySell> parse(final Object? data, {final int limit = 5}) {
    final results = data is Map ? data['results'] : null;
    final list = <NearbySell>[];
    if (results is List) {
      for (final r in results) {
        if (r is! Map ||
            r['name'] is! String ||
            r['system_name'] is! String ||
            r['market'] is! List) {
          continue;
        }
        if ('${r['type']}'.contains('Carrier')) continue;
        final entry = (r['market'] as List)
            .whereType<Map<dynamic, dynamic>>()
            .where(
              (m) =>
                  '${m['commodity']}'.toLowerCase() == commodity.toLowerCase(),
            )
            .firstOrNull;
        if (entry == null || entry['sell_price'] is! num) continue;
        list.add(
          NearbySell(
            station: r['name'] as String,
            system: r['system_name'] as String,
            price: (entry['sell_price'] as num).toInt(),
            distanceLy: (r['distance'] as num?)?.toDouble() ?? 0,
            demand: (entry['demand'] as num?)?.toInt(),
            arrivalLs: (r['distance_to_arrival'] as num?)?.toDouble(),
            updated: DateTime.tryParse('${r['market_updated_at']}'),
          ),
        );
      }
    }
    list.sort((a, b) => b.price.compareTo(a.price));
    return list.take(limit).toList();
  }

  /// Asks Spansh, through [data] (the server's cache for clients).
  Future<List<NearbySell>> fetch([final RemoteData? data]) async => parse(
    await (data ?? RemoteData.instance).get(
      DataKind.spanshStations,
      toRequest(),
    ),
  );
}
