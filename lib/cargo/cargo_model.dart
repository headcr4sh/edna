import 'package:edna/player_state/state_table.dart';

/// One kind of commodity in the hold of the ship.
final class CargoItem {
  const CargoItem({
    required this.symbol,
    required this.name,
    required this.count,
    this.stolen = 0,
    this.missionId,
  });

  /// The name the game uses internally, in lower case, e.g. `gold`, `drones`.
  /// Markets name their commodities the same way.
  final String symbol;

  /// The name in the language of the game, e.g. `Gold`, `Limpet`.
  final String name;

  /// How many tons.
  final int count;

  /// How many of them are stolen: those only sell at black markets.
  final int stolen;

  /// The mission the cargo belongs to, `null` if it is the player's.
  final int? missionId;

  /// Whether the cargo is the player's to sell.
  bool get forSale => missionId == null;

  Map<String, Object?> toJson() => {
    'symbol': symbol,
    'name': name,
    'count': count,
    if (stolen > 0) 'stolen': stolen,
    if (missionId != null) 'missionId': missionId,
  };

  static CargoItem? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['symbol'] is! String ||
        json['name'] is! String ||
        json['count'] is! int) {
      return null;
    }
    return CargoItem(
      symbol: json['symbol'] as String,
      name: json['name'] as String,
      count: json['count'] as int,
      stolen: json['stolen'] is int ? json['stolen'] as int : 0,
      missionId: json['missionId'] is int ? json['missionId'] as int : null,
    );
  }

  /// One entry of the `Inventory` of a `Cargo` event (or `Cargo.json`).
  static CargoItem? fromJournal(final Object? json) {
    if (json is! Map || json['Name'] is! String || json['Count'] is! num) {
      return null;
    }
    final symbol = commoditySymbol(json['Name'] as String);
    final localised = json['Name_Localised'];
    return CargoItem(
      symbol: symbol,
      name: localised is String && localised.isNotEmpty
          ? localised
          : _titleCase(symbol),
      count: (json['Count'] as num).toInt(),
      stolen: json['Stolen'] is num ? (json['Stolen'] as num).toInt() : 0,
      missionId: json['MissionID'] is num
          ? (json['MissionID'] as num).toInt()
          : null,
    );
  }
}

/// `$gold_name;` (markets) or `Gold` as `gold`: the symbol cargo and markets
/// share.
String commoditySymbol(final String name) {
  var s = name.trim().toLowerCase();
  if (s.startsWith(r'$') && s.endsWith('_name;')) {
    s = s.substring(1, s.length - '_name;'.length);
  }
  return s;
}

String _titleCase(final String symbol) =>
    symbol.isEmpty ? symbol : symbol[0].toUpperCase() + symbol.substring(1);

/// What a station of the current system pays for a commodity.
final class CargoOffer {
  const CargoOffer({
    required this.station,
    required this.sellPrice,
    this.stationType,
    this.distanceLs,
    this.demand,
    this.live = false,
  });

  final String station;
  final String? stationType;

  /// How far the station is from the arrival star, in light seconds.
  final double? distanceLs;

  /// Credits per ton.
  final int sellPrice;

  /// How many tons the station buys, if known.
  final int? demand;

  /// Whether the price is from the market the player has open (or had open)
  /// rather than what EDSM last heard.
  final bool live;

  Map<String, Object?> toJson() => {
    'station': station,
    'sellPrice': sellPrice,
    if (stationType != null) 'stationType': stationType,
    if (distanceLs != null) 'distanceLs': distanceLs,
    if (demand != null) 'demand': demand,
    if (live) 'live': true,
  };

  static CargoOffer? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['station'] is! String ||
        json['sellPrice'] is! int) {
      return null;
    }
    return CargoOffer(
      station: json['station'] as String,
      sellPrice: json['sellPrice'] as int,
      stationType: json['stationType'] is String
          ? json['stationType'] as String
          : null,
      distanceLs: json['distanceLs'] is num
          ? (json['distanceLs'] as num).toDouble()
          : null,
      demand: json['demand'] is int ? json['demand'] as int : null,
      live: json['live'] == true,
    );
  }
}

/// How far the prices of the current system are known.
enum CargoPrices {
  /// Nothing to sell, or no system known: nobody was asked.
  none,

  /// EDSM is being asked.
  loading,

  /// Known as far as anybody knows them.
  known,

  /// EDSM cannot be reached and nothing was known before.
  unavailable,
}

/// The hold of the ship and what its cargo fetches in the current system.
final class CargoHold {
  const CargoHold({
    this.items = const [],
    this.capacity,
    this.system,
    this.offers = const {},
    this.prices = CargoPrices.none,
  });

  /// The cargo, largest amount first.
  final List<CargoItem> items;

  /// How many tons the ship carries, `null` if unknown.
  final int? capacity;

  /// The system the [offers] are of.
  final String? system;

  /// The best offers of the system per [CargoItem.symbol], best first.
  final Map<String, List<CargoOffer>> offers;

  final CargoPrices prices;

  /// The tons in the hold.
  int get used => items.fold(0, (sum, item) => sum + item.count);

  /// What the cargo which is the player's fetches at the best offer for each
  /// commodity; only cargo with an offer counts.
  int get value => items.fold(0, (sum, item) {
    final best = item.forSale ? offers[item.symbol]?.firstOrNull : null;
    return best == null ? sum : sum + best.sellPrice * item.count;
  });

  CargoHold copyWith({
    final String? system,
    final Map<String, List<CargoOffer>>? offers,
    final CargoPrices? prices,
  }) => CargoHold(
    items: items,
    capacity: capacity,
    system: system ?? this.system,
    offers: offers ?? this.offers,
    prices: prices ?? this.prices,
  );

  Map<String, Object?> toJson() => {
    'items': [for (final i in items) i.toJson()],
    if (capacity != null) 'capacity': capacity,
    if (system != null) 'system': system,
    if (offers.isNotEmpty)
      'offers': {
        for (final e in offers.entries)
          e.key: [for (final o in e.value) o.toJson()],
      },
    'prices': prices.name,
  };

  static CargoHold? tryFromJson(final Object? json) {
    if (json is! Map || json['items'] is! List) return null;
    final offers = json['offers'];
    return CargoHold(
      items: [for (final i in json['items'] as List) ?CargoItem.tryFromJson(i)],
      capacity: json['capacity'] is int ? json['capacity'] as int : null,
      system: json['system'] is String ? json['system'] as String : null,
      offers: {
        if (offers is Map)
          for (final e in offers.entries)
            if (e.key is String && e.value is List)
              e.key as String: [
                for (final o in e.value as List) ?CargoOffer.tryFromJson(o),
              ],
      },
      prices:
          CargoPrices.values.asNameMap()[json['prices']] ?? CargoPrices.none,
    );
  }
}

/// The market the player opened last: its station and what it trades, as
/// `Market.json` tells.
typedef OpenedMarket = ({
  int marketId,
  String station,
  String? system,
  List<Map<String, dynamic>> items,
});

/// What the journal says about the hold of the ship: `Cargo` events tell what
/// is in it - or, without an `Inventory`, `Cargo.json` does, which the source
/// of the journal attaches to the event (`companion`) - and `Loadout` events
/// how much fits. Only the ship counts, not an SRV. `Market` events bring the
/// market the player opened, from `Market.json` the same way.
class CargoTracker {
  static const tables = [
    StateTable('commander_hold', {
      'capacity': 'capacity INTEGER',
      'known': 'known BOOLEAN',
    }),
    StateTable(
      'commander_cargo',
      {
        'symbol': 'symbol TEXT',
        'name': 'name TEXT',
        'count': 'count INTEGER',
        'stolen': 'stolen INTEGER',
        'missionId': 'mission_id INTEGER',
      },
      at: 'items',
      index: 'position',
    ),
  ];

  static const events = {
    'CarrierDepositFuel',
    'CargoTransfer',
    'ShipyardSwap',
    'Cargo',
    'Loadout',
    'Market',
  };

  /// The hold, to go on from with [restore]. The [market] is one the player
  /// has open: it is not kept.
  Map<String, Object?> toJson() => {
    'capacity': ?_capacity,
    'known': _hasInventory,
    'items': [for (final i in _items) i.toJson()],
  };

  void restore(final Object? json) {
    clear();
    if (json is! Map) return;
    _capacity = json['capacity'] as int?;
    _hasInventory = json['known'] == true;
    _items = [
      if (json['items'] case final List<Object?> items)
        for (final i in items) ?CargoItem.tryFromJson(i),
    ];
  }

  List<CargoItem> _items = const [];
  bool _hasInventory = false;
  int? _capacity;
  OpenedMarket? _market;

  List<CargoItem> get items => _items;
  bool get hasInventory => _hasInventory;
  int? get capacity => _capacity;

  /// The market the player opened last, `null` before any (or when the file
  /// was not current enough to be attached).
  OpenedMarket? get market => _market;

  /// Takes the journal event [json] into account, with the [companion] file
  /// the event announced; returns whether it was about the hold or the
  /// market.
  bool apply(
    final Map<String, dynamic> json, {
    final Map<String, dynamic>? companion,
  }) {
    switch (json['event']) {
      case 'CarrierDepositFuel' || 'CargoTransfer' || 'ShipyardSwap':
        // Wait for the ship's next Cargo report. The previous manifest
        // can still include fuel which is already in the carrier.
        _hasInventory = false;
      case 'Cargo':
        if (json['Vessel'] != null && json['Vessel'] != 'Ship') return false;
        final inventory = json['Count'] == 0
            ? const []
            : json['Inventory'] ?? companion?['Inventory'];
        // Replayed from an old journal: Cargo.json is of a later event.
        if (inventory is! List) {
          _hasInventory = false;
          return false;
        }
        _hasInventory = true;
        _items = _sorted([
          for (final i in inventory) ?CargoItem.fromJournal(i),
        ]);
        return true;
      case 'Loadout':
        final capacity = json['CargoCapacity'];
        if (capacity is! num) return false;
        _capacity = capacity.toInt();
        return true;
      case 'Market':
        final id = json['MarketID'];
        final station = json['StationName'];
        final items = companion?['Items'];
        if (id is! num ||
            station is! String ||
            items is! List ||
            companion?['MarketID'] != id) {
          return false;
        }
        _market = (
          marketId: id.toInt(),
          station: station,
          system: json['StarSystem'] is String
              ? json['StarSystem'] as String
              : null,
          items: [
            for (final i in items)
              if (i is Map<String, dynamic>) i,
          ],
        );
        return true;
    }
    return false;
  }

  /// Takes [market] as the market the player has open - e.g. the one CAPI
  /// told about the station they docked at.
  void useMarket(final OpenedMarket market) => _market = market;

  static List<CargoItem> _sorted(final List<CargoItem> items) =>
      items..sort((a, b) => b.count.compareTo(a.count));

  void clear() {
    _items = const [];
    _hasInventory = false;
    _capacity = null;
    _market = null;
  }
}
