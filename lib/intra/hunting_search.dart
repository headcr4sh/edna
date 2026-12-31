import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/intra/intra_lookup.dart';
import 'package:edna/intra/intra_model.dart';
import 'package:flutter/foundation.dart';

/// The search for places to hunt bounties at. It outlives the list showing
/// it, which is built anew for every system the map shows: neither the
/// filters nor the place searched around may be lost by that.
class HuntingSearch extends ChangeNotifier {
  HuntingSearch({final IntraLookup? lookup})
    : _lookup = lookup ?? IntraLookup();

  static final HuntingSearch instance = HuntingSearch();

  final IntraLookup _lookup;

  IntraMode get mode => _mode;
  IntraMode _mode = IntraMode.shopAndArena;

  /// The search radius in light years, `null` for the whole galaxy.
  double? get range => _range;
  double? _range = 100;
  static const ranges = <double?>[25, 50, 100, 200, null];

  /// Whether an Arena must have a Compromised Nav Beacon.
  bool get requireCnb => _requireCnb;
  bool _requireCnb = false;

  bool get shops => _mode != IntraMode.arena;
  bool get arenas => _mode != IntraMode.shop;

  /// The place [results] were searched around, `null` for anywhere; their
  /// distances are from there.
  GalaxySystem? get around => _around;
  GalaxySystem? _around;

  Future<List<IntraResult>>? get results => _results;
  Future<List<IntraResult>>? _results;

  /// Searches around [from], where the player is; a list calls it when it
  /// appears. An answer less than an hour old comes from the cache.
  void open(final GalaxySystem? from) {
    if (_isElsewhere(from)) _around = from;
    _search();
  }

  /// Follows the player. A short jump keeps the results: I.N.T.R.A. would
  /// answer much the same.
  void follow(final GalaxySystem? from) {
    if (!_isElsewhere(from)) return;
    _around = from;
    _search();
  }

  bool _isElsewhere(final GalaxySystem? from) {
    if (from == null) return false;
    final around = _around;
    return around == null ||
        from.distanceTo(around) > intraSearchAgainLy(_range);
  }

  /// Shops, Arenas or both: one of them always stays on.
  void show({final bool? shops, final bool? arenas}) {
    final s = shops ?? this.shops;
    final a = arenas ?? this.arenas;
    _mode = s && a
        ? IntraMode.shopAndArena
        : s
        ? IntraMode.shop
        : IntraMode.arena;
    retry();
  }

  set range(final double? range) {
    if (_range == range) return;
    _range = range;
    retry();
  }

  set requireCnb(final bool on) {
    _requireCnb = on;
    retry();
  }

  void retry() {
    _search();
    notifyListeners();
  }

  void _search() => _results = _lookup.search(
    IntraQuery(
      mode: _mode,
      x: _around?.x,
      y: _around?.y,
      z: _around?.z,
      maxLy: _around == null ? null : _range,
      requireCnb: _requireCnb && arenas,
    ),
  );
}
