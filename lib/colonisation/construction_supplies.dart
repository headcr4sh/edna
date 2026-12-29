import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot, ConstructionResource;
import 'package:edna/station/station_services.dart' show MarketItem;

typedef ConstructionCargo = ({int aboard, int onCarrier});
typedef ConstructionSiteCargo = Map<String, ConstructionCargo>;
typedef ConstructionShoppingLine = ({String name, MarketItem offer, int need});

const emptyConstructionCargo = (aboard: 0, onCarrier: 0);

/// What a site still needs beyond its share of the ship and carrier inventory.
int constructionAmountToBuy(
  final ConstructionResource resource,
  final ConstructionCargo cargo,
) => resource.remaining - cargo.aboard - cargo.onCarrier;

/// Inventory and market offers used to plan construction purchases.
class ConstructionSupplies {
  const ConstructionSupplies({
    required this.hold,
    required this.carrier,
    required this.market,
    this.demolitions = const {},
  });

  final Map<String, int> hold;
  final Map<String, int>? carrier;
  final List<MarketItem> market;
  final Set<int> demolitions;

  bool _needsDeliveries(ConstructionDepot site) =>
      site.active && site.enabled && !demolitions.contains(site.marketId);

  int toBuy(ConstructionResource item) =>
      (item.remaining - (hold[item.symbol] ?? 0) - (carrier?[item.symbol] ?? 0))
          .clamp(0, item.remaining);

  Map<String, ({String name, int quantity})> needs(
    Iterable<ConstructionResource> items,
  ) => {
    for (final item in items)
      if (toBuy(item) > 0)
        item.symbol: (name: item.name, quantity: toBuy(item)),
  };

  /// System-wide demand is independent of the current market and site priority.
  List<ConstructionResource> systemDemand(Iterable<ConstructionDepot> sites) {
    final totals = <String, ConstructionResource>{};
    for (final site in sites) {
      if (!_needsDeliveries(site)) continue;
      for (final item in site.resources) {
        final previous = totals[item.symbol];
        totals[item.symbol] = ConstructionResource(
          symbol: item.symbol,
          name: item.name,
          required: (previous?.required ?? 0) + item.required,
          provided:
              (previous?.provided ?? 0) + item.provided.clamp(0, item.required),
        );
      }
    }
    return totals.values.where((item) => item.remaining > 0).toList()
      ..sort((a, b) {
        final byMissing = b.remaining.compareTo(a.remaining);
        return byMissing != 0 ? byMissing : a.name.compareTo(b.name);
      });
  }

  /// Each enabled site draws from the remaining inventory before the next one.
  Map<int, ConstructionSiteCargo> allocate(
    final List<ConstructionDepot> depots,
  ) {
    final ship = {...hold};
    final fleet = {...?carrier};
    final assigned = <int, ConstructionSiteCargo>{};
    for (final depot in depots) {
      if (!_needsDeliveries(depot)) continue;
      final siteCargo = assigned[depot.marketId] = {};
      for (final resource in depot.resources) {
        final symbol = resource.symbol;
        final aboard = _takeCargo(ship, symbol, resource.remaining);
        final onCarrier = _takeCargo(
          fleet,
          symbol,
          resource.remaining - aboard,
        );
        if (aboard > 0 || onCarrier > 0) {
          siteCargo[symbol] = (aboard: aboard, onCarrier: onCarrier);
        }
      }
    }
    return assigned;
  }

  /// Adds the outstanding need across enabled sites for goods sold here.
  List<ConstructionShoppingLine> shoppingList(
    final List<ConstructionDepot> depots, {
    final Map<int, ConstructionSiteCargo>? allocated,
  }) {
    if (market.isEmpty) return const [];
    final cargo = allocated ?? allocate(depots);
    final offers = {
      for (final item in market)
        if (item.forSale) item.symbol: item,
    };
    final needed = <String, ConstructionShoppingLine>{};
    for (final depot in depots) {
      if (!_needsDeliveries(depot)) continue;
      final assigned = cargo[depot.marketId];
      if (assigned == null) continue;
      for (final resource in depot.resources) {
        final symbol = resource.symbol;
        final offer = offers[symbol];
        if (offer == null) continue;
        final amount = constructionAmountToBuy(
          resource,
          assigned[symbol] ?? emptyConstructionCargo,
        );
        if (amount <= 0) continue;
        final previous = needed[symbol];
        needed[symbol] = (
          name: previous?.name ?? resource.name,
          offer: offer,
          need: (previous?.need ?? 0) + amount,
        );
      }
    }
    return needed.values.toList()..sort((a, b) => b.need.compareTo(a.need));
  }

  static int _takeCargo(
    final Map<String, int> stock,
    final String symbol,
    final int need,
  ) {
    final available = stock[symbol] ?? 0;
    final taken = available.clamp(0, need);
    if (taken > 0) stock[symbol] = available - taken;
    return taken;
  }
}
