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
      items: [
        for (final i in json['items'] as List)
          if (CargoItem.tryFromJson(i) case final item?) item,
      ],
      capacity: json['capacity'] is int ? json['capacity'] as int : null,
      system: json['system'] is String ? json['system'] as String : null,
      offers: {
        if (offers is Map)
          for (final e in offers.entries)
            if (e.key is String && e.value is List)
              e.key as String: [
                for (final o in e.value as List)
                  if (CargoOffer.tryFromJson(o) case final offer?) offer,
              ],
      },
      prices:
          CargoPrices.values.asNameMap()[json['prices']] ?? CargoPrices.none,
    );
  }
}

/// What the journal says about the hold of the ship: `Cargo` events tell what
/// is in it - or, without an `Inventory`, that `Cargo.json` does - and
/// `Loadout` events how much fits. Only the ship counts, not an SRV.
class CargoTracker {
  List<CargoItem> _items = const [];
  int? _capacity;
  bool _fileChanged = false;
  ({int marketId, String station, String? system})? _market;

  List<CargoItem> get items => _items;
  int? get capacity => _capacity;

  /// Whether a `Cargo` event without inventory said that `Cargo.json` holds
  /// what is in the hold now; see [takeFileChanged].
  bool get fileChanged => _fileChanged;

  /// The market the player opened last, see `Market.json`.
  ({int marketId, String station, String? system})? get market => _market;

  /// Returns and resets [fileChanged].
  bool takeFileChanged() {
    final changed = _fileChanged;
    _fileChanged = false;
    return changed;
  }

  /// Takes the journal event [json] into account; returns whether it was about
  /// the hold or the market.
  bool apply(final Map<String, dynamic> json) {
    switch (json['event']) {
      case 'Cargo':
        if (json['Vessel'] != null && json['Vessel'] != 'Ship') return false;
        final inventory = json['Inventory'];
        if (inventory is List) {
          _items = _sorted([
            for (final i in inventory)
              if (CargoItem.fromJournal(i) case final item?) item,
          ]);
        } else {
          _fileChanged = true;
        }
        return true;
      case 'Loadout':
        final capacity = json['CargoCapacity'];
        if (capacity is! num) return false;
        _capacity = capacity.toInt();
        return true;
      case 'Market':
        final id = json['MarketID'];
        final station = json['StationName'];
        if (id is! num || station is! String) return false;
        _market = (
          marketId: id.toInt(),
          station: station,
          system: json['StarSystem'] is String
              ? json['StarSystem'] as String
              : null,
        );
        return true;
    }
    return false;
  }

  static List<CargoItem> _sorted(final List<CargoItem> items) =>
      items..sort((a, b) => b.count.compareTo(a.count));

  void clear() {
    _items = const [];
    _capacity = null;
    _fileChanged = false;
    _market = null;
  }
}
