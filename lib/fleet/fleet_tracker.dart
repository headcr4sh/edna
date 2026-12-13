/// A ship of the commander that is not the one flown now.
class StoredShip {
  const StoredShip({
    required this.id,
    required this.type,
    this.name,
    this.system,
    this.station,
    this.marketId,
    this.address,
    this.value,
    this.hot = false,
    this.transferPrice,
    this.transferSeconds,
    this.inTransit = false,
  });

  final int id;
  final String type;
  final String? name;
  final String? system;
  final String? station;
  final int? marketId;
  final String? address;
  final int? value;
  final bool hot;
  final int? transferPrice;
  final int? transferSeconds;
  final bool inTransit;

  StoredShip copyWith({final bool? inTransit}) => StoredShip(
    id: id,
    type: type,
    name: name,
    system: system,
    station: station,
    marketId: marketId,
    address: address,
    value: value,
    hot: hot,
    transferPrice: transferPrice,
    transferSeconds: transferSeconds,
    inTransit: inTransit ?? this.inTransit,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'name': ?name,
    'system': ?system,
    'station': ?station,
    'marketId': ?marketId,
    'address': ?address,
    'value': ?value,
    if (hot) 'hot': true,
    'transferPrice': ?transferPrice,
    'transferSeconds': ?transferSeconds,
    if (inTransit) 'inTransit': true,
  };

  static StoredShip? tryFromJson(final Object? j) {
    if (j is! Map || j['id'] is! num || j['type'] is! String) return null;
    return StoredShip(
      id: (j['id'] as num).toInt(),
      type: j['type'] as String,
      name: j['name'] as String?,
      system: j['system'] as String?,
      station: j['station'] as String?,
      marketId: (j['marketId'] as num?)?.toInt(),
      address: j['address'] as String?,
      value: (j['value'] as num?)?.toInt(),
      hot: j['hot'] == true,
      transferPrice: (j['transferPrice'] as num?)?.toInt(),
      transferSeconds: (j['transferSeconds'] as num?)?.toInt(),
      inTransit: j['inTransit'] == true,
    );
  }
}

/// A module in storage.
class StoredModule {
  const StoredModule({
    required this.name,
    this.system,
    this.station,
    this.value,
    this.hot = false,
    this.engineered = false,
    this.inTransit = false,
  });

  final String name;
  final String? system;
  final String? station;
  final int? value;
  final bool hot;
  final bool engineered;
  final bool inTransit;

  Map<String, dynamic> toJson() => {
    'name': name,
    'system': ?system,
    'station': ?station,
    'value': ?value,
    if (hot) 'hot': true,
    if (engineered) 'engineered': true,
    if (inTransit) 'inTransit': true,
  };

  static StoredModule? tryFromJson(final Object? j) {
    if (j is! Map || j['name'] is! String) return null;
    return StoredModule(
      name: j['name'] as String,
      system: j['system'] as String?,
      station: j['station'] as String?,
      value: (j['value'] as num?)?.toInt(),
      hot: j['hot'] == true,
      engineered: j['engineered'] == true,
      inTransit: j['inTransit'] == true,
    );
  }
}

class FleetState {
  const FleetState({this.ships = const [], this.modules = const []});

  final List<StoredShip> ships;
  final List<StoredModule> modules;

  bool get isEmpty => ships.isEmpty && modules.isEmpty;

  Map<String, dynamic> toJson() => {
    'ships': [for (final s in ships) s.toJson()],
    'modules': [for (final m in modules) m.toJson()],
  };

  static FleetState? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    return FleetState(
      ships: [
        if (j['ships'] is List)
          for (final s in j['ships'] as List) ?StoredShip.tryFromJson(s),
      ],
      modules: [
        if (j['modules'] is List)
          for (final m in j['modules'] as List) ?StoredModule.tryFromJson(m),
      ],
    );
  }
}

/// The ships and modules in storage: `StoredShips` and `StoredModules` tell
/// the whole picture whenever the commander opens the shipyard or outfitting;
/// `ShipyardSell`, `SellShipOnRebuy` and `ShipyardTransfer` change single
/// ships in between.
class FleetTracker {
  FleetState _state = const FleetState();
  FleetState get state => _state;

  void clear() => _state = const FleetState();

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static List<dynamic> _list(final Object? v) => v is List ? v : const [];
  static int? _i(final Object? v) => v is num ? v.toInt() : null;

  /// Returns whether the fleet changed.
  bool apply(final Map<String, dynamic> json) {
    final before = _state.toJson().toString();
    switch (json['event']) {
      case 'StoredShips':
        final ships = <StoredShip>[];
        final here = _s(json['StationName']);
        final system = _s(json['StarSystem']);
        void add(final Object? raw, final bool local) {
          if (raw is! Map) return;
          final id = _i(raw['ShipID']);
          final type = _s(raw['ShipType']);
          if (id == null || type == null) return;
          ships.add(
            StoredShip(
              id: id,
              type: type,
              name: _s(raw['Name']),
              system: local ? system : _s(raw['StarSystem']),
              station: local ? here : null,
              marketId: _i(local ? json['MarketID'] : raw['ShipMarketID']),
              address: _i(
                local ? json['SystemAddress'] : raw['SystemAddress'],
              )?.toString(),
              value: _i(raw['Value']),
              hot: raw['Hot'] == true,
              transferPrice: _i(raw['TransferPrice']),
              transferSeconds: _i(raw['TransferTime']),
              inTransit: raw['InTransit'] == true,
            ),
          );
        }

        for (final r in _list(json['ShipsHere'])) {
          add(r, true);
        }
        for (final r in _list(json['ShipsRemote'])) {
          add(r, false);
        }
        _state = FleetState(ships: ships, modules: _state.modules);
      case 'StoredModules':
        final system = _s(json['StarSystem']);
        final station = _s(json['StationName']);
        _state = FleetState(
          ships: _state.ships,
          modules: [
            for (final m in _list(json['Items']))
              if (m is Map && _s(m['Name']) != null)
                StoredModule(
                  name: _s(m['Name_Localised']) ?? '${m['Name']}',
                  system: m['InTransit'] == true
                      ? null
                      : _s(m['StarSystem']) ?? system,
                  station: m['InTransit'] == true ? null : station,
                  value: _i(m['BuyPrice']),
                  hot: m['Hot'] == true,
                  engineered: m['EngineerModifications'] != null,
                  inTransit: m['InTransit'] == true,
                ),
          ],
        );
      case 'ShipyardSell' || 'SellShipOnRebuy':
        final id = _i(json['SellShipID'] ?? json['SellShipId']);
        if (id != null) {
          _state = FleetState(
            ships: [
              for (final s in _state.ships)
                if (s.id != id) s,
            ],
            modules: _state.modules,
          );
        }
      case 'ShipyardTransfer':
        final id = _i(json['ShipID']);
        _state = FleetState(
          ships: [
            for (final s in _state.ships)
              if (s.id == id) s.copyWith(inTransit: true) else s,
          ],
          modules: _state.modules,
        );
    }
    return before != _state.toJson().toString();
  }
}
