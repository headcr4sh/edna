import 'package:edna/cargo/cargo_model.dart' show commoditySymbol;
import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/network/response_cache.dart';

import 'construction_prices.dart';

const marketPrefix = 'supply-market:';

/// A Market event alone has no inventory. Only use its matching companion
/// file, including an empty list when the entire market has sold out.
Map<String, Object?>? visitedMarket(
  Map<String, dynamic> event,
  Map<String, dynamic>? file,
  Map<String, dynamic>? dock,
  GalaxySystem? position,
) {
  final id = event['MarketID'];
  if (id is! int ||
      file == null ||
      file['MarketID'] != id ||
      file['Items'] is! List) {
    return null;
  }
  if (dock?['MarketID'] != id) dock = null;
  final type =
      event['StationType'] ?? dock?['StationType'] ?? file['StationType'];
  if (type is! String ||
      type.contains('Carrier') ||
      type.contains('Construction') ||
      type.contains('Colonisation')) {
    return null;
  }
  final pads = dock?['LandingPads'];
  final system = event['StarSystem'] ?? file['StarSystem'];
  final offers = <String, List<int>>{};
  for (final item in file['Items'] as List) {
    if (item case {
      'Name': String name,
      'Stock': int stock,
      'BuyPrice': int price,
    } when stock > 0 && price > 0) {
      final symbol = commoditySymbol(name);
      if (constructionPrices.containsKey(symbol)) {
        offers[(commodityNameOf(symbol) ?? symbol).toLowerCase()] = [
          price,
          stock,
        ];
      }
    }
  }
  return {
    'market_id': id,
    'market_updated_at': file['timestamp'] ?? event['timestamp'],
    'name': event['StationName'] ?? file['StationName'],
    'system_name': system,
    'is_planetary':
        type == 'OnFootSettlement' ||
        type == 'Settlement' ||
        type.contains('Planetary') ||
        type == 'SurfaceStation' ||
        type == 'CraterPort' ||
        type == 'CraterOutpost',
    if (pads is Map) ...{
      'large_pads': pads['Large'],
      'medium_pads': pads['Medium'],
      'small_pads': pads['Small'],
    },
    if (dock?['DistFromStarLS'] case final num ls) 'distance_to_arrival': ls,
    if (position != null && position.name == system) ...{
      'system_x': position.x,
      'system_y': position.y,
      'system_z': position.z,
    },
    'offers': offers,
  };
}

Future<void> rememberMarkets(
  ResponseCache? cache,
  Iterable<dynamic> rows,
) async {
  if (cache == null) return;
  final snapshots = <String, ({DateTime at, Map<String, Object?> data})>{};
  for (final r in rows.whereType<Map<dynamic, dynamic>>()) {
    final id = r['market_id'];
    final at = DateTime.tryParse('${r['market_updated_at']}');
    if (id is! int || id <= 0 || at == null || r['offers'] is! Map) continue;
    final key = '$marketPrefix$id';
    if (snapshots[key]?.at.isAfter(at) ?? false) continue;
    snapshots[key] = (
      at: at,
      data: {
        for (final key in [
          'market_id',
          'market_updated_at',
          'name',
          'system_name',
          'distance_to_arrival',
          'system_x',
          'system_y',
          'system_z',
          'large_pads',
          'medium_pads',
          'small_pads',
          'is_planetary',
          'body_name',
        ])
          if (r[key] != null) key: r[key],
        'offers': {
          for (final e in (r['offers'] as Map).entries)
            if (_materials.contains(e.key)) e.key: e.value,
        },
      },
    );
  }
  await cache.writeSnapshots(snapshots);
}

final _materials = {
  for (final symbol in constructionPrices.keys)
    (commodityNameOf(symbol) ?? symbol).toLowerCase(),
};
