import 'dart:async';

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi, EdsmStation;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/status/session_storage.dart';

/// Keeps `SessionStorage.cargo` current on the instance which reads the
/// journal: what is in the hold (see `CargoTracker`) and what it fetches at
/// the stations of the current system - exactly at the market the player
/// opened (`Market.json`), and as EDSM last heard at the others.
///
/// EDSM is only asked in Trading with cargo to sell, once per visit and at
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
  String? _system;
  List<EdsmStation>? _pending;
  CargoPrices _prices = CargoPrices.none;
  List<(EdsmStation, List<Map<String, dynamic>>)> _markets = const [];

  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    EdnaAppSettings().addListener(_update);
    _session!.cargoChanges.addListener(_update);
    _session!.jumpLogChanges.addListener(_update);
    _update();
  }

  void stop() {
    EdnaAppSettings().removeListener(_update);
    _session?.cargoChanges.removeListener(_update);
    _session?.jumpLogChanges.removeListener(_update);
    _session = null;
    _reset(null);
  }

  void _reset(String? system) {
    _system = system;
    _pending = null;
    _prices = CargoPrices.none;
    _markets = [];
  }

  bool get _canFetch {
    final session = _session;
    return session != null &&
        EdnaAppSettings().pilotActivity == PilotActivity.trading &&
        !session.isLoading &&
        session.jumpLog.currentPopulation != 0 &&
        session.cargoTracker.items.any(
          (i) => i.forSale && i.symbol != 'drones',
        );
  }

  void _update() {
    final session = _session;
    if (session == null) return;
    final tracker = session.cargoTracker;
    final system = session.jumpLog.current?.name;
    if (system != _system) _reset(system);
    if (system != null && _canFetch && _prices == CargoPrices.none) {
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
    // A fresh list identifies each visit, even after jumping away and back.
    final markets = _markets;
    if (_pending == null) {
      final listed = await _api.marketStations(system);
      if (markets != _markets) return;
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
      if (stations.isEmpty) {
        _prices = CargoPrices.known;
        _update();
        return;
      }
      _pending = stations.take(maxStations).toList();
    }
    final pending = _pending!;
    while (pending.isNotEmpty) {
      // Finish the in-flight request, then resume at the next station
      // when the pilot returns to Trading.
      if (!_canFetch) {
        _prices = CargoPrices.none;
        _update();
        return;
      }
      final station = pending.removeAt(0);
      final commodities = await _api.market(system, station.name);
      if (markets != _markets) return;
      if (commodities != null) markets.add((station, commodities));
    }
    _prices = markets.isNotEmpty ? CargoPrices.known : CargoPrices.unavailable;
    _update();
  }
}
