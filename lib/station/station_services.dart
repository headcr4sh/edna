/// A module the station sells.
class OutfittingItem {
  const OutfittingItem({required this.item, required this.price});

  /// The internal name, e.g. `int_hyperdrive_size5_class5`.
  final String item;
  final int price;

  Map<String, dynamic> toJson() => {'item': item, 'price': price};

  static OutfittingItem? tryFromJson(final Object? j) =>
      j is Map && j['item'] is String && j['price'] is num
      ? OutfittingItem(
          item: j['item'] as String,
          price: (j['price'] as num).toInt(),
        )
      : null;
}

/// A ship the station sells.
class ShipyardItem {
  const ShipyardItem({required this.ship, required this.price});

  final String ship;
  final int price;

  Map<String, dynamic> toJson() => {'ship': ship, 'price': price};

  static ShipyardItem? tryFromJson(final Object? j) =>
      j is Map && j['ship'] is String && j['price'] is num
      ? ShipyardItem(
          ship: j['ship'] as String,
          price: (j['price'] as num).toInt(),
        )
      : null;
}

/// One commodity of the market of the docked station.
class MarketItem {
  const MarketItem({
    required this.symbol,
    required this.name,
    this.category,
    this.buyPrice = 0,
    this.sellPrice = 0,
    this.meanPrice = 0,
    this.stock = 0,
    this.demand = 0,
  });

  final String symbol;
  final String name;
  final String? category;

  /// What the station asks when the player buys.
  final int buyPrice;

  /// What the station pays when the player sells.
  final int sellPrice;
  final int meanPrice;
  final int stock;
  final int demand;

  bool get forSale => buyPrice > 0 && stock > 0;
  bool get wanted => sellPrice > 0 && demand > 0;

  /// How far the sell price is above the galactic mean, in percent.
  int? get sellVsMean => meanPrice > 0 && sellPrice > 0
      ? ((sellPrice - meanPrice) * 100 / meanPrice).round()
      : null;

  Map<String, dynamic> toJson() => {
    'symbol': symbol,
    'name': name,
    'category': ?category,
    'buy': buyPrice,
    'sell': sellPrice,
    'mean': meanPrice,
    'stock': stock,
    'demand': demand,
  };

  static MarketItem? tryFromJson(final Object? j) {
    if (j is! Map || j['symbol'] is! String || j['name'] is! String) {
      return null;
    }
    int i(final String k) => (j[k] as num?)?.toInt() ?? 0;
    return MarketItem(
      symbol: j['symbol'] as String,
      name: j['name'] as String,
      category: j['category'] as String?,
      buyPrice: i('buy'),
      sellPrice: i('sell'),
      meanPrice: i('mean'),
      stock: i('stock'),
      demand: i('demand'),
    );
  }
}

/// What the docked station offers in its outfitting and shipyard.
class StationServices {
  const StationServices({
    this.station,
    this.system,
    this.modules = const [],
    this.ships = const [],
    this.market = const [],
    this.marketId,
  });

  final String? station;
  final String? system;
  final List<OutfittingItem> modules;
  final List<ShipyardItem> ships;
  final List<MarketItem> market;

  /// The `MarketID` of the commodity offers in [market].
  final int? marketId;

  bool get isEmpty => modules.isEmpty && ships.isEmpty && market.isEmpty;

  Map<String, dynamic> toJson() => {
    'station': ?station,
    'system': ?system,
    'modules': [for (final m in modules) m.toJson()],
    'ships': [for (final s in ships) s.toJson()],
    'market': [for (final m in market) m.toJson()],
    'marketId': ?marketId,
  };

  static StationServices? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    return StationServices(
      station: j['station'] as String?,
      system: j['system'] as String?,
      modules: [
        if (j['modules'] is List)
          for (final m in j['modules'] as List) ?OutfittingItem.tryFromJson(m),
      ],
      ships: [
        if (j['ships'] is List)
          for (final s in j['ships'] as List) ?ShipyardItem.tryFromJson(s),
      ],
      market: [
        if (j['market'] is List)
          for (final m in j['market'] as List) ?MarketItem.tryFromJson(m),
      ],
      marketId: j['marketId'] as int?,
    );
  }
}

/// `Outfitting` and `Shipyard` events (with `Outfitting.json` and
/// `Shipyard.json` as the companion) tell what the station sells; leaving the
/// station forgets it.
class StationServicesTracker {
  StationServices _state = const StationServices();
  StationServices get state => _state;

  void clear() => _state = const StationServices();

  static int _n(final Object? v) => v is num ? v.toInt() : 0;
  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;

  /// Returns whether the services changed.
  bool apply(final Map<String, dynamic> json, {final Object? companion}) {
    final before = _state.toJson().toString();
    final data = companion is Map ? companion : json;
    switch (json['event']) {
      case 'Outfitting':
        _state = StationServices(
          station: _s(data['StationName']),
          system: _s(data['StarSystem']),
          modules: [
            if (data['Items'] is List)
              for (final i in data['Items'] as List)
                if (i is Map && _s(i['Name']) != null && i['BuyPrice'] is num)
                  OutfittingItem(
                    item: i['Name'] as String,
                    price: (i['BuyPrice'] as num).toInt(),
                  ),
          ],
          ships: _state.ships,
          market: _state.market,
          marketId: _state.marketId,
        );
      case 'Shipyard':
        _state = StationServices(
          station: _s(data['StationName']),
          system: _s(data['StarSystem']),
          modules: _state.modules,
          market: _state.market,
          marketId: _state.marketId,
          ships: [
            if (data['PriceList'] is List)
              for (final i in data['PriceList'] as List)
                if (i is Map &&
                    _s(i['ShipType']) != null &&
                    i['ShipPrice'] is num)
                  ShipyardItem(
                    ship: i['ShipType'] as String,
                    price: (i['ShipPrice'] as num).toInt(),
                  ),
          ],
        );
      case 'Market':
        final marketId = data['MarketID'] ?? json['MarketID'];
        _state = StationServices(
          station: _s(data['StationName']),
          system: _s(data['StarSystem']),
          modules: _state.modules,
          ships: _state.ships,
          marketId: marketId is num ? marketId.toInt() : null,
          market: [
            if (data['Items'] is List)
              for (final i in data['Items'] as List)
                if (i is Map && _s(i['Name']) != null)
                  MarketItem(
                    symbol: '${i['Name']}'
                        .replaceAll(r'$', '')
                        .replaceAll('_name;', '')
                        .toLowerCase(),
                    name: _s(i['Name_Localised']) ?? '${i['Name']}',
                    category: _s(i['Category_Localised']),
                    buyPrice: _n(i['BuyPrice']),
                    sellPrice: _n(i['SellPrice']),
                    meanPrice: _n(i['MeanPrice']),
                    stock: _n(i['Stock']),
                    demand: _n(i['Demand']),
                  ),
          ],
        );
      case 'Undocked' || 'FSDJump' || 'Shutdown' || 'Died':
        _state = const StationServices();
      case 'Location':
        if (json['Docked'] != true) _state = const StationServices();
    }
    return before != _state.toJson().toString();
  }
}
