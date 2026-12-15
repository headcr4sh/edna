import 'dart:math' as math;

import 'package:async/async.dart' show StreamGroup;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart' show galaxyCell;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/system_address.dart' show parseSystemAddress;
import 'package:edna/network/protocol.dart' show DataKind, Protocol;

/// Only search suggestions carry the alternative spelling that matched.
typedef GalaxyCompletion = ({GalaxySystem system, String? alias});

/// One complete database cell. Renderers can keep a buffer keyed by this
/// object until the contents change or the cell leaves the cache.
final class GalaxyStarCell {
  const GalaxyStarCell(this.id, this.stars);

  final int id;
  final List<GalaxySystem> stars;

  bool _matches(final List<GalaxySystem> rows) {
    if (stars.length != rows.length) return false;
    // The cell index usually returns the same order. Only build an address
    // lookup if the server returned this cell in a different order.
    Map<String?, GalaxySystem>? byAddress;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final old = stars[i].addressKey == row.addressKey
          ? stars[i]
          : (byAddress ??= {
              for (final star in stars) star.addressKey: star,
            })[row.addressKey];
      if (old == null ||
          old.name != row.name ||
          old.starClass != row.starClass ||
          old.x != row.x ||
          old.y != row.y ||
          old.z != row.z) {
        return false;
      }
    }
    return true;
  }
}

/// One map's working set. Cache complete cells, including empty ones, so
/// orbiting the camera usually needs neither a query nor a network request.
class GalaxyStars {
  GalaxyStars({final RemoteData? data, final GalaxyCellChanges? cellChanges})
    : _data = data ?? RemoteData.instance,
      changes =
          cellChanges?.stream ??
          StreamGroup.mergeBroadcast([
            GalaxyCellChanges.local.stream,
            GalaxyCellChanges.remote.stream,
          ]),
      visits =
          cellChanges?.visits ??
          StreamGroup.mergeBroadcast([
            GalaxyCellChanges.local.visits,
            GalaxyCellChanges.remote.visits,
          ]);

  final RemoteData _data;
  final Stream<Set<int>> changes;
  final Stream<void> visits;
  final _cells = <int, GalaxyStarCell>{};
  final _stale = <int>{};
  Set<int> _reading = const {};
  int _count = 0;

  /// Mark affected cells, including any whose reads are currently in flight.
  void invalidate(final Set<int> cells) {
    _stale.addAll(
      cells.where((id) => _cells.containsKey(id) || _reading.contains(id)),
    );
  }

  /// Pin the current view until the next call. Publish it after all batches
  /// have succeeded so a failed read keeps the previous view intact.
  Future<List<GalaxyStarCell>> cells(final Iterable<int> ids) async {
    final wanted = {for (final id in ids) id: _cells[id]};
    final missing = [
      for (final entry in wanted.entries)
        if (_stale.remove(entry.key) || entry.value == null) entry.key,
    ];
    final loaded = {for (final id in missing) id: <GalaxySystem>[]};
    const batchSize = Protocol.galaxyCellBatchSize;
    _reading = missing.toSet();
    try {
      for (var start = 0; start < missing.length; start += batchSize) {
        final batch = missing.sublist(
          start,
          math.min(start + batchSize, missing.length),
        );
        final response =
            await _data.get(DataKind.galaxyStars, {'cells': batch})
                as Map<String, Object?>;
        for (final star in _decode(response['rows'])) {
          loaded[galaxyCell(star.x, star.y, star.z)]?.add(star);
        }
      }
    } catch (_) {
      _stale.addAll(missing);
      _stale.removeWhere((id) => !_cells.containsKey(id));
      rethrow;
    } finally {
      _reading = const {};
    }

    // Move the entire active set to the end of the insertion-ordered map.
    // Only the inactive prefix counts towards the two eviction limits.
    final active = <GalaxyStarCell>[];
    var activeCount = 0;
    for (final entry in wanted.entries) {
      final id = entry.key;
      final cached = _cells.remove(id);
      final old = entry.value;
      final rows = loaded[id];
      final cell = old != null && (rows == null || old._matches(rows))
          ? old
          : GalaxyStarCell(id, List.unmodifiable(rows!));
      _cells[id] = cell;
      _count += cell.stars.length - (cached?.stars.length ?? 0);
      activeCount += cell.stars.length;
      active.add(cell);
    }
    while (_cells.length - active.length > 256 ||
        _count - activeCount > 150000) {
      final id = _cells.keys.first;
      _stale.remove(id);
      _count -= _cells.remove(id)!.stars.length;
    }
    return active;
  }

  Future<GalaxySystem?> byName(
    final String name, {
    bool unique = false,
  }) async =>
      (await _systems({'name': name, if (unique) 'unique': true})).firstOrNull;

  Future<GalaxySystem?> byAddress(final String address) async =>
      (await byAddresses([address])).firstOrNull;

  /// Resolve the bundled destinations once, in a single server round trip.
  Future<List<GalaxySystem>> landmarks() => _systems({'landmarks': true});

  Future<List<GalaxySystem>> byAddresses(
    final Iterable<String> addresses,
  ) async {
    final systems = <GalaxySystem>[];
    final ids = addresses.toSet().toList();
    const size = Protocol.galaxyCellBatchSize;
    for (var start = 0; start < ids.length; start += size) {
      systems.addAll(
        await _systems({
          'addresses': ids.sublist(start, math.min(start + size, ids.length)),
        }),
      );
    }
    return systems;
  }

  /// Visits within the inclusive journal seconds, in chronological order.
  /// Missing coordinates leave a gap so the map never connects across them.
  Future<List<GalaxySystem?>> history(
    final String fid, {
    required DateTime from,
    required DateTime to,
  }) async {
    final rows =
        await _data.get(DataKind.galaxyStars, {
              'history': [
                from.millisecondsSinceEpoch ~/ 1000,
                to.millisecondsSinceEpoch ~/ 1000,
              ],
              'commander': fid,
            })
            as List<Object?>;
    return [
      for (final row in rows)
        if (row case [...final star, final int at])
          _decodeStar(star, at: at)
        else
          null,
    ];
  }

  /// Complete stored names, procedural prefixes and exact decimal addresses.
  Future<List<GalaxyCompletion>> complete(final String prefix) async {
    final rows =
        await _data.get(DataKind.galaxyStars, {
              'prefix': prefix,
              'aliases': true,
            })
            as List<Object?>;
    final results = <GalaxyCompletion>[];
    for (final row in rows) {
      final (fields, alias) = switch (row) {
        [...final star, final String alias] when star.length == 6 => (
          star,
          alias,
        ),
        _ => (row, null),
      };
      final system = _decodeStar(fields);
      if (system != null) results.add((system: system, alias: alias));
    }
    return results;
  }

  /// The closest stored system to a click on the grid, even in a sparse area.
  Future<GalaxySystem?> nearest(
    final double x,
    final double y,
    final double z,
  ) async => (await _systems({
    'nearest': [x, y, z],
  })).firstOrNull;

  Future<List<GalaxySystem>> _systems(final Map<String, Object?> query) async =>
      _decode(await _data.get(DataKind.galaxyStars, query));

  List<GalaxySystem> _decode(final Object? rows) => [
    for (final row in rows as List<Object?>) ?_decodeStar(row),
  ];

  GalaxySystem? _decodeStar(final Object? row, {int? at}) => switch (row) {
    [
      final Object address,
      final String name,
      final num x,
      final num y,
      final num z,
      final String? type,
    ]
        when address is int || address is String =>
      GalaxySystem(
        address: parseSystemAddress(address),
        addressKey: address is String ? address : null,
        name: name,
        x: x.toDouble(),
        y: y.toDouble(),
        z: z.toDouble(),
        starClass: type,
        lastVisit: at == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true),
      ),
    _ => null,
  };
}
