import 'dart:async';
import 'dart:convert' show jsonDecode;
import 'dart:io' show Directory, File;

import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi, EdsmStation;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as path;

/// Keeps `SessionStorage.cargo` current on the instance which reads the
/// journal: what is in the hold (journal and `Cargo.json`) and what it fetches
/// at the stations of the current system - exactly at the market the player
/// opened (`Market.json`), and as EDSM last heard at the others.
///
/// EDSM is only asked while there is cargo to sell, once per system and at
/// most [maxStations] markets. Clients do not run this; they take the hold over
/// from their server.
class CargoService {
  CargoService({EdsmApi? api, Directory? Function()? journalDirectory})
    : _api = api ?? EdsmApi(),
      _journalDirectory = journalDirectory ?? PlayerJournal.journalDirectory;

  static final CargoService instance = CargoService();

  /// How many markets of a system EDSM is asked about at most.
  static const int maxStations = 10;

  /// How many offers per commodity are kept.
  static const int offersPerItem = 3;

  final EdsmApi _api;
  final Directory? Function() _journalDirectory;
  SessionStorage? _session;

  /// The system whose markets were asked for, and what came of it.
  String? _pricedSystem;
  CargoPrices _prices = CargoPrices.none;
  List<(EdsmStation, List<Map<String, dynamic>>)> _markets = const [];

  /// The market the player opened last, read from `Market.json`.
  ({String station, String? system, List<Map<String, dynamic>> items})? _live;
  int? _liveMarketId;

  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    _session!.cargoChanges.addListener(_update);
    _session!.jumpLogChanges.addListener(_update);
    _update();
  }

  void stop() {
    _session?.cargoChanges.removeListener(_update);
    _session?.jumpLogChanges.removeListener(_update);
    _session = null;
    _pricedSystem = null;
    _prices = CargoPrices.none;
    _markets = const [];
    _live = null;
    _liveMarketId = null;
  }

  void _update() {
    final session = _session;
    if (session == null) return;
    final tracker = session.cargoTracker;
    if (tracker.takeFileChanged()) {
      final json = _readCompanion('Cargo.json');
      if (json != null && json['Inventory'] is List) tracker.apply(json);
    }
    final market = tracker.market;
    if (market != null && market.marketId != _liveMarketId) {
      final json = _readCompanion('Market.json');
      // The file is of the market opened last; an older one does not count.
      if (json != null && json['MarketID'] == market.marketId) {
        _liveMarketId = market.marketId;
        _live = (
          station: market.station,
          system: market.system,
          items: [
            if (json['Items'] case final List<Object?> items)
              for (final i in items)
                if (i is Map<String, dynamic>) i,
          ],
        );
      }
    }

    final system = session.jumpLog.current?.name;
    final forSale = tracker.items.any((i) => i.forSale);
    if (system != _pricedSystem) {
      _markets = const [];
      _prices = CargoPrices.none;
      _pricedSystem = null;
    }
    if (system != null && forSale && _pricedSystem == null) {
      _pricedSystem = system;
      _prices = CargoPrices.loading;
      unawaited(_fetch(system));
    }
    session.setCargo(_hold(tracker.items, tracker.capacity, system));
  }

  CargoHold _hold(
    final List<CargoItem> items,
    final int? capacity,
    final String? system,
  ) {
    final live = _live != null && _live!.system == system ? _live : null;
    final offers = <String, List<CargoOffer>>{};
    for (final item in items) {
      if (!item.forSale || offers.containsKey(item.symbol)) continue;
      final found = <CargoOffer>[
        if (live != null)
          for (final c in live.items)
            if (commoditySymbol('${c['Name']}') == item.symbol &&
                c['SellPrice'] is num &&
                (c['SellPrice'] as num) > 0)
              CargoOffer(
                station: live.station,
                sellPrice: (c['SellPrice'] as num).toInt(),
                demand: c['Demand'] is num
                    ? (c['Demand'] as num).toInt()
                    : null,
                live: true,
              ),
        for (final (station, commodities) in _markets)
          if (station.name != live?.station)
            for (final c in commodities)
              if (commoditySymbol('${c['id']}') == item.symbol &&
                  c['sellPrice'] is num &&
                  (c['sellPrice'] as num) > 0)
                CargoOffer(
                  station: station.name,
                  stationType: station.type,
                  distanceLs: station.distanceLs,
                  sellPrice: (c['sellPrice'] as num).toInt(),
                  demand: c['demand'] is num
                      ? (c['demand'] as num).toInt()
                      : null,
                ),
      ]..sort((a, b) => b.sellPrice.compareTo(a.sellPrice));
      if (found.isNotEmpty) {
        offers[item.symbol] = found.take(offersPerItem).toList();
      }
    }
    return CargoHold(
      items: items,
      capacity: capacity,
      system: system,
      offers: offers,
      prices: live != null && _prices != CargoPrices.loading
          ? CargoPrices.known
          : _prices,
    );
  }

  Future<void> _fetch(final String system) async {
    final listed = await _api.marketStations(system);
    if (_pricedSystem != system || _session == null) return;
    if (listed == null) {
      _prices = CargoPrices.unavailable;
      _update();
      return;
    }
    // Fleet carriers come and go and are many; their markets are their
    // owners' business.
    final stations = listed.where((s) => s.type != 'Fleet Carrier').toList();
    // The large stations first, the nearest of each kind first.
    int rank(final EdsmStation s) =>
        s.type == null || s.type!.contains('Settlement') ? 1 : 0;
    stations.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : (a.distanceLs ?? 0).compareTo(b.distanceLs ?? 0);
    });
    final markets = <(EdsmStation, List<Map<String, dynamic>>)>[];
    var answered = false;
    for (final station in stations.take(maxStations)) {
      if (_pricedSystem != system || _session == null) return;
      final commodities = await _api.market(system, station.name);
      if (commodities == null) continue;
      answered = true;
      markets.add((station, commodities));
    }
    if (_pricedSystem != system || _session == null) return;
    debugPrint(
      'E.D.N.A. cargo: $system: ${markets.length} of '
      '${stations.length} markets known',
    );
    _markets = markets;
    _prices = answered || stations.isEmpty
        ? CargoPrices.known
        : CargoPrices.unavailable;
    _update();
  }

  Map<String, dynamic>? _readCompanion(final String name) {
    final dir = _journalDirectory();
    if (dir == null) return null;
    final file = File(path.join(dir.path, name));
    try {
      if (!file.existsSync()) return null;
      final content = file.readAsStringSync().trim();
      if (content.isEmpty) return null;
      final decoded = jsonDecode(content);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on Object catch (error) {
      // The game may be writing the file right now; the next event reads it.
      debugPrint('E.D.N.A. cargo: $name cannot be read: $error');
      return null;
    }
  }
}
