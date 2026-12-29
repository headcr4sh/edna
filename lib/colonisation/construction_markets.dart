import 'package:edna/colonisation/construction_prices.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'dart:convert';
import 'dart:math' show min;

import 'package:flutter/foundation.dart' show compute;

import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/data/remote_data.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/network/protocol.dart' show DataKind;

/// Keep all offers, so changing a shopping list can reuse the same cached
/// markets. Discard demand, equipment, ships and other station details.
List<Object> decodeConstructionMarkets(String body) {
  final response = jsonDecode(body);
  if (response is! Map || response['results'] is! List) {
    throw const FormatException('Missing Spansh station results');
  }
  return compactMarkets(response['results'] as List);
}

List<Object> compactMarkets(List<dynamic> results) {
  final stations = <Object>[];
  for (final r in results.whereType<Map<dynamic, dynamic>>()) {
    if ('${r['type']}'.contains('Carrier') || r['market'] is! List) continue;
    final offers = <String, List<int>>{};
    for (final item
        in (r['market'] as List).whereType<Map<dynamic, dynamic>>()) {
      if (item case {
        'commodity': String name,
        'supply': num stock,
        'buy_price': num price,
      } when stock > 0 && price > 0) {
        offers[name.toLowerCase()] = [price.toInt(), stock.toInt()];
      }
    }
    stations.add({
      for (final key in [
        'market_id',
        'is_planetary',
        'body_name',
        'system_x',
        'system_y',
        'system_z',
        'large_pads',
        'medium_pads',
        'small_pads',
        'name',
        'system_name',
        'distance',
        'distance_to_arrival',
        'market_updated_at',
      ])
        key: r[key],
      'offers': offers,
    });
  }
  return stations;
}

typedef SupplyOffer = ({String symbol, String name, int price, int stock});
typedef SupplyMarket = ({
  int? marketId,
  String station,
  String? surfaceBody,
  String system,
  double distance,
  double? arrival,
  DateTime? updated,
  List<SupplyOffer> offers,
  Map<String, int> buy,
});
typedef MarketSearchResult = ({
  List<SupplyMarket> stations,
  Map<String, int> shortfall,
  int stops,
  bool failed,
});

/// Keep the original stops and rows. Only the quantities assigned to those
/// rows can change until the pilot runs another search.
MarketSearchResult refreshMarkets(
  MarketSearchResult plan,
  Map<String, ({String name, int quantity})> needs,
  Map<int, StationServices> visits,
) {
  final stations = <SupplyMarket>[];
  for (final station in plan.stations) {
    final visit = visits[station.marketId];
    final fresh =
        visit != null &&
        visit.marketUpdated != null &&
        !(station.updated?.isAfter(visit.marketUpdated!) ?? false);
    final items = {
      if (fresh)
        for (final item in visit.market) item.symbol: item,
    };
    stations.add((
      marketId: station.marketId,
      station: fresh ? visit.station ?? station.station : station.station,
      system: station.system,
      surfaceBody: station.surfaceBody,
      distance: station.distance,
      arrival: station.arrival,
      updated: fresh ? visit.marketUpdated : station.updated,
      offers: fresh
          ? [
              for (final offer in station.offers)
                (
                  symbol: offer.symbol,
                  name: offer.name,
                  price: items[offer.symbol]?.buyPrice ?? 0,
                  stock: items[offer.symbol]?.stock ?? 0,
                ),
            ]
          : station.offers,
      buy: {for (final key in station.buy.keys) key: 0},
    ));
  }
  final left = {for (final e in needs.entries) e.key: e.value.quantity};
  // Respect the planned split first, then use any spare stock at those stops.
  for (final spare in [false, true]) {
    for (var i = 0; i < plan.stops; i++) {
      final station = stations[i];
      for (final offer in station.offers) {
        final key = offer.symbol;
        final assigned = station.buy[key];
        if (assigned == null || offer.price <= 0) continue;
        final limit = spare
            ? offer.stock
            : min(offer.stock, plan.stations[i].buy[key]!);
        final take = min(left[key] ?? 0, limit - assigned);
        station.buy[key] = assigned + take;
        left[key] = (left[key] ?? 0) - take;
      }
    }
  }
  return (
    stations: stations,
    stops: plan.stops,
    failed: plan.failed,
    shortfall: {
      for (final e in left.entries)
        if (e.value > 0) needs[e.key]!.name: e.value,
    },
  );
}

const _carrierRangeLy = 500.0;

/// Prefer a single carrier jump from the reference system. Within each
/// range, exhaust orbital suppliers before considering surface markets.
Future<MarketSearchResult> findConstructionMarkets({
  required String system,
  required int? pad,
  required Map<String, ({String name, int quantity})> needs,
  required bool Function() cancelled,
  RemoteData? data,
}) async {
  final wanted = {
    for (final entry in needs.entries)
      entry.key: commodityNameOf(entry.key) ?? entry.value.name,
  };

  final remaining = {for (final e in needs.entries) e.key: e.value.quantity};

  var failed = false;
  final source = data ?? RemoteData.instance;
  final cached = <Object, Map<dynamic, dynamic>>{};
  GalaxySystem? origin;
  if (data == null || source.cache != null) {
    try {
      final rows = await source.get(DataKind.spanshMarkets, {
        'cacheOnly': true,
      });
      if (rows is List) {
        for (final row in rows.whereType<Map<dynamic, dynamic>>()) {
          cached[row['market_id'] as Object] = row;
        }
      }
      if (cached.isNotEmpty) {
        origin = await GalaxyStars(data: source).byName(system);
      }
    } on Exception {
      // The live search can proceed even without the local catalogue.
    } on StateError {
      // The server may have disconnected.
    }
  }
  final pools = <_Pool>[];
  final distant = <List<SupplyMarket>>[];
  final distantIds = <Object>{};

  void accountFor(SupplyMarket station) {
    for (final offer in station.offers) {
      final left = (remaining[offer.symbol] ?? 0) - offer.stock;
      if (left > 0) {
        remaining[offer.symbol] = left;
      } else {
        remaining.remove(offer.symbol);
      }
    }
  }

  // Reserve only still-unfilled quantities for each successive pool. Keep
  // the complete offers for the All results tab.
  void allocate(List<SupplyMarket> stations, Map<String, int> demand) {
    if (stations.isEmpty) return;
    pools.add((
      stations: stations,
      demand: {
        for (final e in demand.entries)
          if (e.value > (remaining[e.key] ?? 0))
            e.key: e.value - (remaining[e.key] ?? 0),
      },
    ));
  }

  for (final surface in [false, true]) {
    if (remaining.isEmpty || failed && cached.isEmpty || cancelled()) break;
    final demand = {...remaining};
    final markets = <Object, SupplyMarket>{};
    final attempted = <String>{};
    String? target = surface ? remaining.keys.first : null;
    var page = 0;
    var useCache = cached.isNotEmpty;
    while (remaining.isNotEmpty && !cancelled()) {
      if (!useCache && target != null) attempted.add(target);
      final params = {
        'reference_system': system,
        'size': 100,
        'page': page,
        'sort': [
          {
            'distance': {'direction': 'asc'},
          },
        ],
        'filters': {
          'services': [
            {'name': 'Market'},
          ],
          'type': {
            'value': surface
                ? ['Planetary Port', 'Planetary Outpost', 'Settlement']
                : [
                    'Coriolis Starport',
                    'Orbis Starport',
                    'Ocellus Starport',
                    'Asteroid base',
                    'Outpost',
                    'Mega ship',
                  ],
          },
          'distance_to_arrival': {
            'value': [0, 10000],
            'comparison': '<=>',
          },
          if (pad == 3)
            'has_large_pad': {'value': true}
          else if (pad == 2)
            'medium_pads': {
              'value': [1, 999],
              'comparison': '<=>',
            },
          if (target != null)
            'market': [
              {
                'name': wanted[target],
                if (constructionPrices[target] case final mean?)
                  'buy_price': {
                    'value': [1, mean],
                    'comparison': '<=>',
                  },
                'supply': {
                  'value': [1, 999999999],
                  'comparison': '<=>',
                },
              },
            ],
        },
      };
      List<dynamic> response = const [];
      if (!useCache && !failed) {
        try {
          final answer = await source.get(DataKind.spanshMarkets, params);
          if (answer is List) {
            response = answer;
          } else {
            failed = true;
          }
        } on Exception {
          failed = true;
        } on StateError {
          failed = true;
        }
      }
      final previousCount = markets.length;
      final rows = useCache
          ? cached.values
          : response.whereType<Map<dynamic, dynamic>>();
      for (final raw in rows) {
        final recent = cached[raw['market_id']];
        final at = DateTime.tryParse('${raw['market_updated_at']}');
        final r =
            recent != null &&
                (at == null ||
                    !at.isAfter(
                      DateTime.parse(recent['market_updated_at'] as String),
                    ))
            ? {...raw, ...recent}
            : raw;
        double? distance;
        if (useCache) {
          if (r['is_planetary'] != surface ||
              (r['distance_to_arrival'] as num? ?? 0) > 10000) {
            continue;
          }
          final size = (r['large_pads'] as num? ?? 0) > 0
              ? 3
              : (r['medium_pads'] as num? ?? 0) > 0
              ? 2
              : (r['small_pads'] as num? ?? 0) > 0
              ? 1
              : 0;
          if (size < (pad ?? 0)) continue;
          if (r['system_name'] == system) {
            distance = 0;
          } else if (r case {
            'system_x': num x,
            'system_y': num y,
            'system_z': num z,
          } when origin != null) {
            distance = origin.distanceTo(
              GalaxySystem(
                name: '',
                x: x.toDouble(),
                y: y.toDouble(),
                z: z.toDouble(),
              ),
            );
          }
        } else {
          distance = (raw['distance'] as num?)?.toDouble();
        }

        if (r['name'] is! String ||
            r['system_name'] is! String ||
            distance == null ||
            r['offers'] is! Map) {
          continue;
        }
        final id = (r['market_id'] as Object?) ?? (r['system_name'], r['name']);
        final offers = <SupplyOffer>[];
        for (final e in wanted.entries) {
          if (!demand.containsKey(e.key)) continue;
          if (r['offers'][e.value.toLowerCase()] case [int price, int stock]) {
            final mean = constructionPrices[e.key];
            if (price <= 0 || stock <= 0 || mean != null && price > mean) {
              continue;
            }
            offers.add((
              symbol: e.key,
              name: needs[e.key]!.name,
              price: price,
              stock: stock,
            ));
          }
        }
        final updated = DateTime.tryParse('${r['market_updated_at']}');
        final old = markets[id]?.updated;
        final body = r['body_name'] ?? recent?['body_name'];
        if (old != null &&
            (updated == null ||
                updated.isBefore(old) ||
                updated == old &&
                    (markets[id]?.surfaceBody != null || body == null))) {
          continue;
        }
        markets[id] = (
          marketId: id is int ? id : null,
          station: r['name'] as String,
          surfaceBody:
              r['is_planetary'] == true &&
                  body is String &&
                  body.trim().isNotEmpty
              ? body.trim()
              : null,
          system: r['system_name'] as String,
          distance: distance,
          arrival: (r['distance_to_arrival'] as num?)?.toDouble(),
          updated: updated,
          offers: offers,
          buy: <String, int>{},
        );
      }
      // Always check the nearest orbital page even if cached offers cover everything.
      if (useCache && !surface) {
        useCache = false;
        continue;
      }
      // Count each market only once, even if it appeared in several searches.
      remaining
        ..clear()
        ..addAll(demand);
      var distantStock = 0;
      for (final market in markets.values) {
        if (market.distance <= _carrierRangeLy) {
          accountFor(market);
        } else if (target != null) {
          for (final offer in market.offers) {
            if (offer.symbol == target) distantStock += offer.stock;
          }
        }
      }
      if (failed) break;
      if (useCache) {
        useCache = false;
        target = remaining.keys.firstOrNull;
        continue;
      }
      final beyondRange = switch (response.lastOrNull) {
        {'distance': num distance} => distance > _carrierRangeLy,
        _ => false,
      };
      if (target != null &&
          remaining.containsKey(target) &&
          response.length == 100 &&
          // Results are distance-sorted. Once the page crosses the limit,
          // keep paging only if even the fallback supply is insufficient.
          (!beyondRange || distantStock < remaining[target]!) &&
          (page == 0 || markets.length > previousCount) &&
          page < 99) {
        page++;
        continue;
      }
      page = 0;
      target = remaining.keys
          .where((key) => !attempted.contains(key))
          .firstOrNull;
      if (target == null) break;
    }
    final nearby = <SupplyMarket>[];
    final fallback = <SupplyMarket>[];
    for (final entry in markets.entries) {
      final station = entry.value;
      if (station.offers.isEmpty) continue;
      if (station.distance <= _carrierRangeLy) {
        nearby.add(station);
      } else if (distantIds.add(entry.key)) {
        fallback.add(station);
      }
    }
    allocate(nearby, demand);
    distant.add(fallback);
  }
  for (final fallback in distant) {
    final demand = {...remaining};
    fallback.forEach(accountFor);
    allocate(fallback, demand);
  }
  final stations = cancelled()
      ? <SupplyMarket>[]
      : pools.any((p) => p.stations.length > 12)
      ? await compute(_plan, pools)
      : _plan(pools);
  final stops = stations.takeWhile((s) => s.buy.isNotEmpty).length;
  return (
    stations: stations,
    stops: stops,
    failed: failed,
    shortfall: {for (final e in remaining.entries) needs[e.key]!.name: e.value},
  );
}

typedef _Pool = ({List<SupplyMarket> stations, Map<String, int> demand});

/// Each pool serves disjoint quantities and cannot share stops with another.
List<SupplyMarket> _plan(List<_Pool> pools) {
  final stations = <SupplyMarket>[];
  for (final pool in pools) {
    if (pool.demand.isNotEmpty) _optimise(pool);
    stations.addAll(pool.stations);
  }
  stations.sort((a, b) {
    final byCoverage = b.buy.length.compareTo(a.buy.length);
    return byCoverage != 0 ? byCoverage : a.distance.compareTo(b.distance);
  });
  return stations;
}

void _optimise(_Pool pool) {
  final stations = pool.stations;
  final suppliers = {
    for (final symbol in pool.demand.keys) symbol: <int, SupplyOffer>{},
  };
  for (var i = 0; i < stations.length; i++) {
    for (final offer in stations[i].offers) {
      suppliers[offer.symbol]?[i] = offer;
    }
  }
  final selected = <int>[];
  final excluded = <int>{};
  var bestCount = stations.length + 1;
  var bestLy = double.infinity, bestLs = double.infinity;
  var bestCost = 0;
  var best = <int, Map<String, int>>{};

  bool farther(double ly, double ls) =>
      ly > bestLy + 1e-8 || (ly - bestLy).abs() < 1e-8 && ls > bestLs + 1e-8;

  void evaluate(double ly, double ls) {
    if (selected.length == bestCount && farther(ly, ls)) return;
    final purchases = <int, Map<String, int>>{};
    var cost = 0;
    for (final entry in pool.demand.entries) {
      var left = entry.value;
      final offers = suppliers[entry.key]!;
      final choices = selected.where(offers.containsKey).toList()
        ..sort((a, b) => offers[a]!.price.compareTo(offers[b]!.price));
      for (final i in choices) {
        final offer = offers[i]!;
        final take = min(left, offer.stock);
        (purchases[i] ??= {})[entry.key] = take;
        cost += take * offer.price;
        left -= take;
        if (left == 0) break;
      }
    }
    if (selected.length == bestCount &&
        (bestLy - ly).abs() < 1e-8 &&
        (bestLs - ls).abs() < 1e-8 &&
        cost >= bestCost) {
      return;
    }
    best = purchases;
    bestCount = selected.length;
    bestLy = ly;
    bestLs = ls;
    bestCost = cost;
  }

  // Bound work on unusually fragmented inventories. Depth-first traversal
  // finds a feasible plan on the first path, before exploring alternatives.
  var budget = 150000;
  void visit(Map<String, int> need, double ly, double ls) {
    if (need.isEmpty) {
      evaluate(ly, ls);
      return;
    }
    if (selected.length >= bestCount || --budget < 0) return;
    List<int>? choices;
    var lowerBound = 1;
    for (final entry in need.entries) {
      final offers = suppliers[entry.key]!;
      final available = <int>[];
      var total = 0, largest = 0;
      for (final e in offers.entries) {
        if (excluded.contains(e.key)) continue;
        available.add(e.key);
        total += e.value.stock;
        if (e.value.stock > largest) largest = e.value.stock;
      }
      if (total < entry.value) return;
      // If even all other suppliers together fall short, this stop
      // belongs to every feasible plan.
      if (total - largest < entry.value) {
        choices = [available.firstWhere((i) => offers[i]!.stock == largest)];
        break;
      }
      final required = (entry.value + largest - 1) ~/ largest;
      if (required > lowerBound) lowerBound = required;
      if (choices == null || available.length < choices.length) {
        choices = available;
      }
    }
    final minimum = selected.length + lowerBound;
    if (minimum > bestCount || minimum == bestCount && farther(ly, ls)) return;

    // Branch on the rarest item. Exclude earlier siblings to avoid
    // evaluating permutations of the same set of markets.
    final candidates = choices!;
    double covered(SupplyMarket station) {
      var score = 0.0;
      for (final offer in station.offers) {
        final quantity = need[offer.symbol];
        if (quantity != null) score += min(1.0, offer.stock / quantity);
      }
      return score;
    }

    final coverage = {for (final i in candidates) i: covered(stations[i])};
    candidates.sort((a, b) {
      final kinds = coverage[b]!.compareTo(coverage[a]!);
      return kinds != 0
          ? kinds
          : stations[a].distance.compareTo(stations[b].distance);
    });
    for (final i in candidates) {
      if (budget < 0) break;
      excluded.add(i);
      final station = stations[i];
      final nextLy = ly + station.distance;
      final nextLs = ls + (station.arrival ?? 10001);
      if (selected.length + lowerBound == bestCount &&
          farther(nextLy, nextLs)) {
        continue;
      }
      final next = {...need};
      for (final offer in station.offers) {
        final left = next[offer.symbol];
        if (left == null) continue;
        if (left <= offer.stock) {
          next.remove(offer.symbol);
        } else {
          next[offer.symbol] = left - offer.stock;
        }
      }
      selected.add(i);
      visit(next, nextLy, nextLs);
      selected.removeLast();
    }
    excluded.removeAll(candidates);
  }

  visit(pool.demand, 0, 0);
  for (final e in best.entries) {
    stations[e.key].buy.addAll(e.value);
  }
}
