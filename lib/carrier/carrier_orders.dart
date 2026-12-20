import 'package:edna/cargo/cargo_model.dart' show commoditySymbol;

enum CarrierMarket { commodity, blackMarket, bartender }

/// Buy and sell are from the carrier owner's perspective.
final class CarrierOrder {
  const CarrierOrder({
    required this.symbol,
    required this.buy,
    required this.quantity,
    this.price,
    this.name,
  });

  final String symbol;
  final bool buy;
  final int quantity;
  final int? price;
  final String? name;

  Map<String, Object?> toJson() => {
    'symbol': symbol,
    if (buy) 'buy': true,
    'quantity': quantity,
    'price': ?price,
    'name': ?name,
  };

  static CarrierOrder fromJson(Map<Object?, Object?> json) => CarrierOrder(
    symbol: json['symbol'] as String,
    buy: json['buy'] == true,
    quantity: json['quantity'] as int,
    price: json['price'] as int?,
    name: json['name'] as String?,
  );

  static CarrierOrder? _parse(
    Object? symbol, {
    required bool buy,
    required Object? quantity,
    Object? price,
    Object? name,
  }) {
    if (symbol is! String ||
        symbol.isEmpty ||
        quantity is! int ||
        quantity <= 0) {
      return null;
    }
    return CarrierOrder(
      symbol: commoditySymbol(symbol),
      buy: buy,
      quantity: quantity,
      price: price is int && price > 0 ? price : null,
      name: name is String && name.isNotEmpty ? name : null,
    );
  }
}

enum CarrierOrderChangeKind { snapshot, setOrder, fill }

typedef CarrierObservation = (int market, CarrierMarket board, DateTime at);

/// A normalized observation or change, kept in journal order.
final class CarrierOrderChange {
  const CarrierOrderChange(this.board, this.kind, this.orders, {this.symbol});

  final CarrierMarket board;
  final CarrierOrderChangeKind kind;
  final List<CarrierOrder> orders;
  final String? symbol;

  Map<String, Object?> toJson() => {
    'board': board.name,
    'kind': kind.name,
    'symbol': ?symbol,
    'orders': [for (final order in orders) order.toJson()],
  };

  static CarrierOrderChange fromJson(Map<Object?, Object?> json) =>
      CarrierOrderChange(
        CarrierMarket.values.byName(json['board'] as String),
        CarrierOrderChangeKind.values.byName(json['kind'] as String),
        (json['orders'] as List<Object?>)
            .cast<Map<Object?, Object?>>()
            .map(CarrierOrder.fromJson)
            .toList(),
        symbol: json['symbol'] as String?,
      );

  static CarrierOrderChange? fromEvent(Map<String, dynamic> event, int market) {
    final black = event['BlackMarket'] == true;
    final board = black ? CarrierMarket.blackMarket : CarrierMarket.commodity;
    if (event['event'] == 'CarrierTradeOrder') {
      if (event['CarrierID'] != market ||
          (event['CarrierType'] != null &&
              event['CarrierType'] != 'FleetCarrier') ||
          event['Commodity'] is! String) {
        return null;
      }
      final symbol = commoditySymbol(event['Commodity'] as String);
      final order = event['CancelTrade'] == true
          ? null
          : CarrierOrder._parse(
              symbol,
              buy: event['PurchaseOrder'] is int,
              quantity: event['PurchaseOrder'] ?? event['SaleOrder'],
              price: event['Price'],
            );
      if (order == null && event['CancelTrade'] != true) return null;
      return CarrierOrderChange(board, CarrierOrderChangeKind.setOrder, [
        ?order,
      ], symbol: symbol);
    }
    if (event['MarketID'] != market) return null;
    final kind = CarrierOrderChangeKind.fill;
    switch (event['event']) {
      case 'MarketBuy' || 'MarketSell':
        final order = CarrierOrder._parse(
          event['Type'],
          buy: event['event'] == 'MarketSell',
          quantity: event['Count'],
        );
        return order == null ? null : CarrierOrderChange(board, kind, [order]);
      case 'BuyMicroResources' || 'BuyMicroResource' || 'SellMicroResources':
        final items = event['MicroResources'];
        final buy = event['event'] == 'SellMicroResources';
        final orders = [
          for (final item in items is List ? items : [event])
            if (item is Map)
              ?CarrierOrder._parse(
                item['Name'],
                buy: buy,
                quantity: item['Count'],
              ),
        ];
        return orders.isEmpty
            ? null
            : CarrierOrderChange(CarrierMarket.bartender, kind, orders);
      default:
        return null;
    }
  }

  static CarrierOrderChange? fromCompanion(CarrierMarket board, Object? items) {
    if (items is! List) return null;
    final bartender = board == CarrierMarket.bartender;
    return CarrierOrderChange(board, CarrierOrderChangeKind.snapshot, [
      for (final item in items)
        if (item is Map) ...[
          ?CarrierOrder._parse(
            item['Name'],
            buy: true,
            quantity: item['Demand'],
            price: item[bartender ? 'Price' : 'SellPrice'],
            name: item['Name_Localised'],
          ),
          ?CarrierOrder._parse(
            item['Name'],
            buy: false,
            quantity: item['Stock'],
            price: item[bartender ? 'Price' : 'BuyPrice'],
            name: item['Name_Localised'],
          ),
        ],
    ]);
  }
}

final class CarrierOrderBook {
  final orders = <CarrierMarket, Map<(String, bool), CarrierOrder>>{
    for (final board in CarrierMarket.values) board: {},
  };
  final _frontier = <CarrierMarket, DateTime>{};

  void loadFrontier(
    Object? data,
    DateTime? at, {
    bool blackMarketOpen = false,
  }) {
    if (data is! Map || at == null) return;
    for (final (name, board) in [
      ('commodities', CarrierMarket.commodity),
      ('onfootmicroresources', CarrierMarket.bartender),
    ]) {
      final entries = data[name];
      if (entries is! Map) continue;
      for (final (key, buy) in [('purchases', true), ('sales', false)]) {
        final rows = entries[key];
        if (rows is! List && rows is! Map) continue;
        _frontier[board] = at;
        // Frontier can omit the black market entirely when the service is off.
        // An empty commodity list then gives no information about its orders.
        if (board == CarrierMarket.commodity && blackMarketOpen) {
          _frontier[CarrierMarket.blackMarket] = at;
        }
        for (final row in rows is Map ? rows.values : rows as List) {
          if (row is! Map) continue;
          final destination =
              board == CarrierMarket.commodity && row['blackmarket'] == true
              ? CarrierMarket.blackMarket
              : board;
          if (destination == CarrierMarket.blackMarket) {
            _frontier[destination] = at;
          }
          final order = CarrierOrder._parse(
            row['name'],
            buy: buy,
            quantity: row[buy ? 'outstanding' : 'stock'],
            price: row['price'],
            name: row['locName'],
          );
          if (order == null) continue;
          orders[destination]![(order.symbol, buy)] = order;
        }
      }
    }
  }

  void apply(CarrierOrderChange change, DateTime at) {
    final board = change.board;
    final baseline = _frontier[board];
    if (baseline != null && !at.isAfter(baseline)) return;
    final entries = orders[board]!;
    switch (change.kind) {
      case CarrierOrderChangeKind.snapshot:
        entries.clear();
      case CarrierOrderChangeKind.setOrder:
        entries.remove((change.symbol, true));
        entries.remove((change.symbol, false));
      case CarrierOrderChangeKind.fill:
        break;
    }
    for (final order in change.orders) {
      final key = (order.symbol, order.buy);
      if (change.kind != CarrierOrderChangeKind.fill) {
        entries[key] = order;
      } else if (entries[key] case final CarrierOrder old) {
        final remaining = old.quantity - order.quantity;
        if (remaining <= 0) {
          entries.remove(key);
        } else {
          entries[key] = CarrierOrder(
            symbol: old.symbol,
            buy: old.buy,
            quantity: remaining,
            price: old.price,
            name: old.name,
          );
        }
      }
    }
  }
}
