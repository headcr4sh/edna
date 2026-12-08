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

/// What the docked station offers in its outfitting and shipyard.
class StationServices {
  const StationServices({
    this.station,
    this.system,
    this.modules = const [],
    this.ships = const [],
  });

  final String? station;
  final String? system;
  final List<OutfittingItem> modules;
  final List<ShipyardItem> ships;

  bool get isEmpty => modules.isEmpty && ships.isEmpty;

  Map<String, dynamic> toJson() => {
    'station': ?station,
    'system': ?system,
    'modules': [for (final m in modules) m.toJson()],
    'ships': [for (final s in ships) s.toJson()],
  };

  static StationServices? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    return StationServices(
      station: j['station'] as String?,
      system: j['system'] as String?,
      modules: [
        if (j['modules'] is List)
          for (final m in j['modules'] as List)
            if (OutfittingItem.tryFromJson(m) case final v?) v,
      ],
      ships: [
        if (j['ships'] is List)
          for (final s in j['ships'] as List)
            if (ShipyardItem.tryFromJson(s) case final v?) v,
      ],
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
        );
      case 'Shipyard':
        _state = StationServices(
          station: _s(data['StationName']),
          system: _s(data['StarSystem']),
          modules: _state.modules,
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
      case 'Undocked' || 'FSDJump' || 'Shutdown' || 'Died':
        _state = const StationServices();
      case 'Location':
        if (json['Docked'] != true) _state = const StationServices();
    }
    return before != _state.toJson().toString();
  }
}
