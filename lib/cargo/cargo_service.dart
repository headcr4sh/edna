import 'dart:async';

import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi, EdsmStation;
import 'package:edna/status/session_storage.dart';

/// Keeps `SessionStorage.cargo` current on the instance which reads the
/// journal: what is in the hold (see `CargoTracker`) and what it fetches at
/// the stations of the current system - exactly at the market the player
/// opened (`Market.json`), and as EDSM last heard at the others.
///
/// EDSM is only asked while there is cargo to sell, once per system and at
/// most [maxStations] markets. Clients do not run this; they take the hold over
/// from their server.
class CargoService {
  CargoService({EdsmApi? api}) : _api = api ?? EdsmApi();

  static final CargoService instance = CargoService();

  /// How many markets of a system EDSM is asked about at most - one request
  /// each, on every jump with cargo to sell: EDSM limits requests.
  static const int maxStations = 4;

  /// How many offers per commodity are kept.
  static const int offersPerItem = 3;

  final EdsmApi _api;
  SessionStorage? _session;

  /// The system whose markets were asked for, and what came of it.
  String? _pricedSystem;
  CargoPrices _prices = CargoPrices.none;
  List<(EdsmStation, List<Map<String, dynamic>>)> _markets = const [];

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
  }

  void _update() {
    final session = _session;
    if (session == null) return;
    final tracker = session.cargoTracker;
    final system = session.jumpLog.current?.name;
    final unpopulated = session.jumpLog.currentPopulation == 0;
    // Keep limpets in the hold, but don't ask EDSM for buyers for them.
    final needsPrices = tracker.items.any(
      (i) => i.forSale && i.symbol != 'drones',
    );
    if (system != _pricedSystem ||
        unpopulated ||
        (!needsPrices && _prices == CargoPrices.loading)) {
      _markets = const [];
      _prices = CargoPrices.none;
      _pricedSystem = null;
    }
    // Wait for replay to finish before looking up the current system.
    if (system != null &&
        !unpopulated &&
        needsPrices &&
        _pricedSystem == null &&
        !session.isLoading) {
      _pricedSystem = system;
      _prices = CargoPrices.loading;
      unawaited(_fetch(system));
    }
    session.setCargo(
      _hold(tracker.items, tracker.capacity, system, tracker.market),
    );
  }

  CargoHold _hold(
    final List<CargoItem> items,
    final int? capacity,
    final String? system,
    final OpenedMarket? market,
  ) {
    final live = market != null && market.system == system ? market : null;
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
    _markets = markets;
    _prices = answered || stations.isEmpty
        ? CargoPrices.known
        : CargoPrices.unavailable;
    _update();
  }
}
