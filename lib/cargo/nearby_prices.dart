import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/protocol.dart' show DataKind;

/// A station which buys or sells a commodity, as Spansh knows it.
class NearbyMarket {
  const NearbyMarket({
    required this.station,
    required this.system,
    required this.price,
    required this.distanceLy,
    this.demand,
    this.supply,
    this.arrivalLs,
    this.largePad,
    this.updated,
  });

  final String station;
  final String system;

  /// What the station pays for a ton or, when buying, asks for it.
  final int price;
  final double distanceLy;
  final int? demand;

  /// Tons in stock.
  final int? supply;
  final double? arrivalLs;
  final bool? largePad;

  /// When the market was last seen, by someone uploading to EDDN.
  final DateTime? updated;
}

/// Where around [reference] a [commodity] sells best or, when [buying], the
/// nearest stations which have at least [minSupply] tons of it, for a ship
/// which needs a landing pad of [pad] (1 small, 2 medium, 3 large). From
/// Spansh (`DataKind.spanshStations` with a market filter). Fleet carriers
/// are left out: their markets are set by players and change by the hour.
class NearbyQuery {
  const NearbyQuery(
    this.commodity,
    this.reference, {
    this.size = 20,
    this.buying = false,
    this.minSupply = 1,
    this.pad,
  });

  /// The English name of the commodity, as Spansh knows it, e.g. "Gold".
  final String commodity;
  final String reference;
  final int size;
  final bool buying;
  final int minSupply;
  final int? pad;

  Map<String, Object?> toRequest() => {
    'filters': {
      'market': [
        {
          'name': commodity,
          if (buying)
            'supply': {
              'value': [minSupply, 999999999],
              'comparison': '<=>',
            }
          else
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
      if ((pad ?? 0) >= 3)
        'has_large_pad': {'value': true}
      else if (pad == 2)
        'medium_pads': {
          'value': [1, 999],
          'comparison': '<=>',
        },
    },
    'sort': [
      if (buying)
        {
          'distance': {'direction': 'asc'},
        }
      else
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

  /// The stations of [data], an answer of Spansh: the best prices first or,
  /// when [buying], the nearest.
  List<NearbyMarket> parse(final Object? data, {final int limit = 5}) {
    final results = data is Map ? data['results'] : null;
    final list = <NearbyMarket>[];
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
        final price = entry?[buying ? 'buy_price' : 'sell_price'];
        if (price is! num || (buying && price <= 0)) continue;
        list.add(
          NearbyMarket(
            station: r['name'] as String,
            system: r['system_name'] as String,
            price: price.toInt(),
            distanceLy: (r['distance'] as num?)?.toDouble() ?? 0,
            demand: (entry!['demand'] as num?)?.toInt(),
            supply: (entry['supply'] as num?)?.toInt(),
            arrivalLs: (r['distance_to_arrival'] as num?)?.toDouble(),
            largePad: r['has_large_pad'] is bool
                ? r['has_large_pad'] as bool
                : null,
            updated: DateTime.tryParse('${r['market_updated_at']}'),
          ),
        );
      }
    }
    list.sort(
      buying
          ? (a, b) => a.distanceLy.compareTo(b.distanceLy)
          : (a, b) => b.price.compareTo(a.price),
    );
    return list.take(limit).toList();
  }

  /// Asks Spansh, through [data] (the server's cache for clients).
  Future<List<NearbyMarket>> fetch([final RemoteData? data]) async => parse(
    await (data ?? RemoteData.instance).get(
      DataKind.spanshStations,
      toRequest(),
    ),
  );
}
