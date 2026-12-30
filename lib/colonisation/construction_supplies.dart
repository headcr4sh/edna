import 'package:edna/colonisation/colonisation_tracker.dart'
    show ColonisationState, ConstructionResource;
import 'package:edna/station/station_services.dart' show MarketItem;

typedef ConstructionShoppingLine = ({String name, MarketItem offer, int need});

/// Inventory and market offers used to plan construction purchases.
class ConstructionSupplies {
  const ConstructionSupplies({
    required this.hold,
    required this.carrier,
    required this.market,
  });

  final Map<String, int> hold;
  final Map<String, int>? carrier;
  final List<MarketItem> market;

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

  /// Use the same totals for the shopping panel, market search and Buy Here.
  /// Deduct inventory only after combining actual and planned deliveries.
  List<ConstructionResource> systemDemand(
    ColonisationState colonies, {
    String? system,
    String? address,
  }) {
    final totals = <String, ConstructionResource>{};
    void add(Iterable<ConstructionResource> resources) {
      for (final item in resources) {
        final previous = totals[item.symbol];
        totals[item.symbol] = ConstructionResource(
          symbol: item.symbol,
          name: previous?.name ?? item.name,
          required: (previous?.required ?? 0) + item.required,
          provided:
              (previous?.provided ?? 0) + item.provided.clamp(0, item.required),
        );
      }
    }

    final sites = system == null
        ? colonies.depots
        : colonies.sitesFor(system, address);
    for (final site in sites) {
      if (site.active &&
          site.enabled &&
          !colonies.demolitions.contains(site.marketId)) {
        add(site.resources);
      }
    }
    for (final entry in colonies.plans.entries) {
      if (system != null && entry.key != address) continue;
      for (final plan in entry.value) {
        if (!plan.paused) {
          add(
            ConstructionResource.planned(
              plan.type,
              plan.subtype,
              primary: plan.primary,
            ),
          );
        }
      }
    }
    return totals.values.where((item) => item.remaining > 0).toList()
      ..sort((a, b) {
        final byMissing = b.remaining.compareTo(a.remaining);
        return byMissing != 0 ? byMissing : a.name.compareTo(b.name);
      });
  }

  List<ConstructionShoppingLine> shoppingList(ColonisationState colonies) {
    if (market.isEmpty) return const [];
    final offers = {
      for (final item in market)
        if (item.forSale) item.symbol: item,
    };
    final needed = needs(systemDemand(colonies));
    return <ConstructionShoppingLine>[
      for (final entry in needed.entries)
        if (offers[entry.key] case final offer?)
          (name: entry.value.name, offer: offer, need: entry.value.quantity),
    ]..sort((a, b) => b.need.compareTo(a.need));
  }
}
