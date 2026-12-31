import 'package:edna/player_state/state_table.dart' show StateTable;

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
  const ShipyardItem({
    required this.ship,
    required this.price,
    this.unavailable,
  });

  final String ship;
  final int price;

  /// Why the player may not buy it, as Frontier says (`Insufficient Rank`);
  /// `null` if they may.
  final String? unavailable;

  Map<String, dynamic> toJson() => {
    'ship': ship,
    'price': price,
    'unavailable': ?unavailable,
  };

  static ShipyardItem? tryFromJson(final Object? j) =>
      j is Map && j['ship'] is String && j['price'] is num
      ? ShipyardItem(
          ship: j['ship'] as String,
          price: (j['price'] as num).toInt(),
          unavailable: j['unavailable'] is String
              ? j['unavailable'] as String
              : null,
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
    this.modulesFromFrontier = false,
    this.shipsFromFrontier = false,
    this.marketId,
    this.marketUpdated,
  });

  final String? station;
  final String? system;
  final List<OutfittingItem> modules;
  final List<ShipyardItem> ships;
  final List<MarketItem> market;

  /// Whether [modules] and [ships] are Frontier's list (CAPI `/shipyard`)
  /// rather than what the game showed the player: base prices, before any
  /// discount the game gives.
  final bool modulesFromFrontier;
  final bool shipsFromFrontier;

  /// The `MarketID` of the commodity offers in [market].
  final int? marketId;
  final DateTime? marketUpdated;

  bool get isEmpty => modules.isEmpty && ships.isEmpty && market.isEmpty;

  /// These services with what [frontier] lists (CAPI `/shipyard`, see
  /// `CapiService`) for the station the player docked at in place of what the
  /// game has not shown them yet: what the outfitting or the shipyard showed
  /// stays.
  StationServices withFrontier(final StationServices? frontier) {
    if (frontier == null) return this;
    final same = station == null || station == frontier.station;
    final keepModules = same && modules.isNotEmpty;
    final keepShips = same && ships.isNotEmpty;
    return StationServices(
      station: frontier.station,
      system: frontier.system ?? (same ? system : null),
      modules: keepModules ? modules : frontier.modules,
      ships: keepShips ? ships : frontier.ships,
      market: same ? market : const [],
      marketUpdated: same ? marketUpdated : null,
      marketId: same ? marketId : null,
      modulesFromFrontier: !keepModules && frontier.modules.isNotEmpty,
      shipsFromFrontier: !keepShips && frontier.ships.isNotEmpty,
    );
  }

  Map<String, dynamic> toJson() => {
    'station': ?station,
    'system': ?system,
    'modules': [for (final m in modules) m.toJson()],
    'ships': [for (final s in ships) s.toJson()],
    'market': [for (final m in market) m.toJson()],
    if (modulesFromFrontier) 'modulesFromFrontier': true,
    if (shipsFromFrontier) 'shipsFromFrontier': true,
    'marketId': ?marketId,
    'marketUpdated': ?marketUpdated?.toUtc().toIso8601String(),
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
      modulesFromFrontier: j['modulesFromFrontier'] == true,
      shipsFromFrontier: j['shipsFromFrontier'] == true,
      marketId: j['marketId'] as int?,
      marketUpdated: DateTime.tryParse(j['marketUpdated'] as String? ?? ''),
    );
  }
}

/// `Outfitting`, `Shipyard` and `Market` events (with the file of the same
/// name as the companion) tell what the station sells; leaving the station
/// forgets it, leaving the game does not.
class StationServicesTracker {
  static const tables = [
    StateTable(
      'commander_station',
      {
        'station': 'station TEXT',
        'system': 'system TEXT',
        'marketId': 'market_id INTEGER',
        'marketUpdated': 'market_updated TEXT',
      },
      children: [
        StateTable(
          'commander_station_module',
          {'item': 'item TEXT', 'price': 'price INTEGER'},
          at: 'modules',
          index: 'position',
        ),
        StateTable(
          'commander_station_ship',
          {'ship': 'ship TEXT', 'price': 'price INTEGER'},
          at: 'ships',
          index: 'position',
        ),
        StateTable(
          'commander_station_market',
          {
            'symbol': 'symbol TEXT',
            'name': 'name TEXT',
            'category': 'category TEXT',
            'buy': 'buy_price INTEGER',
            'sell': 'sell_price INTEGER',
            'mean': 'mean_price INTEGER',
            'stock': 'stock INTEGER',
            'demand': 'demand INTEGER',
          },
          at: 'market',
          index: 'position',
        ),
      ],
    ),
  ];

  static const events = {
    'Outfitting',
    'Shipyard',
    'Market',
    'MarketBuy',
    'MarketSell',
    'Undocked',
    'FSDJump',
    'Died',
    'Location',
  };

  /// Whether [json] tells that the player is not at [station] (any more).
  static bool leaves(final Map<String, dynamic> json, final String? station) =>
      switch (json['event']) {
        'Undocked' || 'FSDJump' || 'Died' => true,
        'Location' =>
          json['Docked'] != true ||
              (station != null &&
                  _s(json['StationName']) != null &&
                  json['StationName'] != station),
        _ => false,
      };

  StationServices _state = const StationServices();
  StationServices get state => _state;

  void clear() => _state = const StationServices();

  /// `null` if nothing is known of any station.
  Object? toJson() =>
      _state.isEmpty && _state.station == null ? null : _state.toJson();

  void restore(final Object? json) =>
      _state = StationServices.tryFromJson(json) ?? const StationServices();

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
          marketUpdated: _state.marketUpdated,
        );
      case 'Shipyard':
        _state = StationServices(
          station: _s(data['StationName']),
          system: _s(data['StarSystem']),
          modules: _state.modules,
          market: _state.market,
          marketId: _state.marketId,
          marketUpdated: _state.marketUpdated,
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
      case 'MarketBuy' || 'MarketSell':
        if (_state.marketId == null || json['MarketID'] != _state.marketId) {
          return false;
        }
        final at = DateTime.tryParse('${json['timestamp']}');
        if (at == null || (_state.marketUpdated?.isAfter(at) ?? false)) {
          return false;
        }
        final symbol = _s(json['Type'])?.toLowerCase();
        final index = _state.market.indexWhere((item) => item.symbol == symbol);
        if (index < 0) return false;
        final item = _state.market[index];
        final buying = json['event'] == 'MarketBuy';
        final count = _n(json['Count']);
        final market = [..._state.market];
        market[index] = MarketItem(
          symbol: item.symbol,
          name: item.name,
          category: item.category,
          buyPrice: buying && json['BuyPrice'] is num
              ? _n(json['BuyPrice'])
              : item.buyPrice,
          sellPrice: !buying && json['SellPrice'] is num
              ? _n(json['SellPrice'])
              : item.sellPrice,
          meanPrice: item.meanPrice,
          stock: buying
              ? (item.stock - count).clamp(0, item.stock)
              : item.stock + count,
          demand: item.demand,
        );
        _state = StationServices(
          station: _state.station,
          system: _state.system,
          marketId: _state.marketId,
          market: market,
          marketUpdated: at,
          modules: _state.modules,
          ships: _state.ships,
        );
      case 'Market':
        final marketId = data['MarketID'] ?? json['MarketID'];
        if (data['Items'] is! List ||
            (json['MarketID'] != null && marketId != json['MarketID'])) {
          return false;
        }
        _state = StationServices(
          station: _s(data['StationName']),
          system: _s(data['StarSystem']),
          modules: _state.modules,
          ships: _state.ships,
          marketUpdated: DateTime.tryParse(
            '${data['timestamp'] ?? json['timestamp']}',
          ),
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
      case _ when leaves(json, _state.station):
        _state = const StationServices();
    }
    return before != _state.toJson().toString();
  }
}
