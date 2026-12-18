import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/foundation.dart' show listEquals;

/// Plan in the same orbital frame as the Orrery. Positions in disconnected
/// frames (for example an undated EDSM orbit) cannot be compared.
final class SurveyRoute {
  SurveyRoute(this.map, this.lastMappedId, this.targets) {
    final model = OrreryModel(map);
    final stars = model.bodies.where((n) => n.body.kind == BodyKind.star);
    final mapped = model.bodies.where(
      (n) => n.body.kind == BodyKind.planet && n.body.id == lastMappedId,
    );
    final start = lastMappedId != null
        ? mapped.firstOrNull
        : stars.where((n) => n.body.isMainStar).firstOrNull ??
              stars.where((n) => n.body.distanceLs == 0).firstOrNull ??
              stars.singleOrNull;
    if (start == null) return;
    final frame = start.frame;
    final nodes = {
      for (final node in model.bodies)
        if (node.frame == frame) node.body: node,
    };
    _stops.add(start);
    for (final target in targets) {
      final node = nodes[target];
      if (node != null && node != start) _stops.add(node);
    }
  }

  final SystemMap map;
  final int? lastMappedId;
  final List<SystemBody> targets;
  final _stops = <OrreryNode>[];

  bool matches(SystemMap system, int? origin, List<SystemBody> pending) =>
      origin == lastMappedId &&
      listEquals(system.bodies, map.bodies) &&
      listEquals(pending, targets);

  bool get canReorder => _stops.length > 2;
  bool get approximate => _approximate;
  bool _approximate = false;

  /// The first stop is the fixed origin. There is no return leg.
  List<SystemBody> at(DateTime utc) {
    if (_stops.length < 2) return const [];
    if (!canReorder) return [for (final n in _stops) n.body];
    final positions = _stops.first.frame.positions(utc);
    final points = [for (final n in _stops) positions[n]!];
    double distance(OrbitPoint a, OrbitPoint b) {
      final delta = a - b;
      return math.sqrt(delta.dot(delta));
    }

    final distances = [
      for (final a in points)
        Float64List.fromList([for (final b in points) distance(a, b)]),
    ];
    final List<int> order;
    if (points.length - 1 <= _exactLimit) {
      order = _shortest(distances);
    } else {
      order = _improve(distances);
      _approximate = !_refine(distances, order);
    }
    return [for (final i in order) _stops[i].body];
  }
}

// Bound the subset table and work on the UI thread, including web clients.
const _exactLimit = 14;

/// Held–Karp for an open path. Each bit represents a remaining destination.
/// Iterate in natural name order so equal-length alternatives stay stable.
List<int> _shortest(List<Float64List> distances) {
  final n = distances.length;
  final subsets = 1 << (n - 1);
  final costs = Float64List(n * subsets);
  final next = Uint8List(n * subsets);
  double visit(int from, int remaining) {
    if (remaining == 0) return 0;
    final index = from * subsets + remaining;
    if (next[index] != 0) return costs[index];
    var best = double.infinity;
    for (var bits = remaining; bits != 0; bits &= bits - 1) {
      final bit = bits & -bits;
      final to = bit.bitLength;
      final cost = distances[from][to] + visit(to, remaining ^ bit);
      if (cost < best) {
        best = cost;
        next[index] = to;
      }
    }
    return costs[index] = best;
  }

  var remaining = subsets - 1;
  visit(0, remaining);
  final order = [0];
  while (remaining != 0) {
    final to = next[order.last * subsets + remaining];
    order.add(to);
    remaining ^= 1 << (to - 1);
  }
  return order;
}

/// For unusually long lists, start with the nearest neighbour and shorten
/// the route by reversing subsequences (2-opt), including the free end.
List<int> _improve(List<Float64List> distances) {
  final n = distances.length;
  final remaining = {for (var i = 1; i < n; i++) i};
  final order = [0];
  while (remaining.isNotEmpty) {
    final row = distances[order.last];
    final next = remaining.reduce((a, b) => row[a] <= row[b] ? a : b);
    order.add(next);
    remaining.remove(next);
  }
  for (var pass = 0; pass < n; pass++) {
    var changed = false;
    for (var i = 1; i < n - 1; i++) {
      final before = distances[order[i - 1]];
      for (var j = i + 1; j < n; j++) {
        final after = j + 1 == n ? null : distances[order[j + 1]];
        final old = before[order[i]] + (after?[order[j]] ?? 0);
        final shorter = before[order[j]] + (after?[order[i]] ?? 0);
        if (shorter >= old) continue;
        for (var a = i, b = j; a < b; a++, b--) {
          final temp = order[a];
          order[a] = order[b];
          order[b] = temp;
        }
        changed = true;
      }
    }
    if (!changed) break;
  }
  return order;
}

/// Try to prove or improve the long route within a fixed search budget.
/// A spanning tree of the remaining stops plus the leg to reach them is
/// a lower bound on any continuation. Cache that tree cost per subset.
bool _refine(List<Float64List> d, List<int> best) {
  final n = d.length;
  if (n > 31) return false; // Keep subset masks portable to web clients.
  var budget = 4000000 ~/ (n * n);
  final trees = <int, double>{};
  final nearest = Float64List(n);
  double tree(int mask) {
    if (trees[mask] case final cost?) return cost;
    var at = (mask & -mask).bitLength;
    nearest.fillRange(0, n, double.infinity);
    var length = 0.0;
    for (var left = mask & (mask - 1); left != 0;) {
      var next = 0;
      for (var bits = left; bits != 0; bits &= bits - 1) {
        final i = (bits & -bits).bitLength;
        if (d[at][i] < nearest[i]) nearest[i] = d[at][i];
        if (nearest[i] < nearest[next]) next = i;
      }
      length += nearest[next];
      left ^= 1 << (next - 1);
      at = next;
    }
    return trees[mask] = length;
  }

  final neighbours = [
    for (final row in d)
      List.generate(n - 1, (i) => i + 1)
        ..sort((a, b) => row[a].compareTo(row[b])),
  ];
  var limit = 0.0;
  for (var i = 1; i < n; i++) {
    limit += d[best[i - 1]][best[i]];
  }
  final path = List.filled(n, 0);
  void visit(int index, int mask, double length) {
    if (length >= limit || budget <= 0) return;
    if (mask == 0) {
      limit = length;
      best.setAll(0, path);
      return;
    }
    budget--;
    final from = path[index - 1];
    final bound = length + tree(mask);
    candidates:
    for (final to in neighbours[from]) {
      final bit = 1 << (to - 1);
      if (mask & bit == 0) continue;
      final step = d[from][to];
      if (bound + step >= limit || budget <= 0) return;
      // Discard a prefix if reversing a section already shortens it
      // without changing either endpoint or the remaining destinations.
      for (var k = 1; k < index - 1; k++) {
        final a = path[k - 1], b = path[k];
        if (d[a][from] + d[b][to] < d[a][b] + step) continue candidates;
      }
      path[index] = to;
      visit(index + 1, mask ^ bit, length + step);
    }
  }

  visit(1, (1 << (n - 1)) - 1, 0);
  return budget > 0;
}
