import 'package:edna/cargo/cargo_model.dart' show commoditySymbol;
import 'package:edna/carrier/carrier_orders.dart';

// Storage differences observed in CarrierStats.SpaceUsage.Crew after
// installing or uninstalling these services on a personal fleet carrier.
const _serviceSpace = {
  'bartender': 150,
  'blackmarket': 250,
  'exploration': 120,
  'outfitting': 1750,
  'pioneersupplies': 200,
  'rearm': 250,
  'refuel': 500,
  'repair': 180,
  'shipyard': 3000,
  'vistagenomics': 120,
  'voucherredemption': 100,
};

/// A crew service of the carrier.
class CarrierService {
  const CarrierService({
    required this.role,
    this.activated = false,
    this.enabled,
    this.crewName,
  });

  /// `Captain`, `Refuel`, `Repair`, `Commodities`, ... as the journal names it.
  final String role;
  final bool activated;

  /// `false` while the service is paused.
  final bool? enabled;
  final String? crewName;

  Map<String, Object?> toJson() => {
    'role': role,
    if (activated) 'on': true,
    'en': ?enabled,
    'crew': ?crewName,
  };

  static CarrierService? tryFromJson(final Object? json) {
    if (json is! Map || json['role'] is! String) return null;
    return CarrierService(
      role: json['role'] as String,
      activated: json['on'] == true,
      enabled: json['en'] as bool?,
      crewName: json['crew'] as String?,
    );
  }
}

/// A jump of the carrier somebody asked for.
class CarrierJumpPlan {
  const CarrierJumpPlan({
    required this.system,
    required this.departure,
    this.address,
    this.body,
  });

  final String system;
  final String? address;
  final String? body;
  final DateTime departure;

  bool _matches(final Map<String, dynamic> event) {
    final actual = event['SystemAddress'];
    return address != null && actual != null
        ? actual.toString() == address
        : event['StarSystem'] == system;
  }

  /// Older journal entries may omit the departure time. Never assume a
  /// fixed delay after the request, as the jump queue can vary.
  static CarrierJumpPlan? fromRequest(final Map<String, dynamic> event) {
    final system = event['SystemName'];
    final departure = DateTime.tryParse('${event['DepartureTime']}');
    if (system is! String || system.isEmpty || departure == null) return null;
    final address = event['SystemAddress'] ?? event['SystemID'];
    final body = event['Body'];
    return CarrierJumpPlan(
      system: system,
      address: address is int ? address.toString() : null,
      body: body is String && body.isNotEmpty ? body : null,
      departure: departure.toUtc(),
    );
  }

  Map<String, Object?> toJson() => {
    'system': system,
    'address': ?address,
    'body': ?body,
    'departure': departure.toUtc().toIso8601String(),
  };

  static CarrierJumpPlan? tryFromJson(final Object? json) {
    if (json is! Map || json['system'] is! String) return null;
    final departure = DateTime.tryParse('${json['departure']}');
    if (departure == null) return null;
    return CarrierJumpPlan(
      system: json['system'] as String,
      address: json['address'] as String?,
      body: json['body'] as String?,
      departure: departure,
    );
  }
}

/// Tons the journal saw go into (positive) or out of (negative) the hold of
/// a fleet carrier: a cargo transfer, or a trade at its market.
class CarrierCargoMove {
  const CarrierCargoMove({
    required this.at,
    required this.marketId,
    required this.symbol,
    required this.tons,
    int? spaceTons,
  }) : spaceTons = spaceTons ?? tons;

  final DateTime at;

  /// The market id of the carrier.
  final int marketId;

  /// See `commoditySymbol`.
  final String symbol;
  final int tons;

  /// Change in occupied capacity, including space already reserved by orders.
  final int spaceTons;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'market': marketId,
    'symbol': symbol,
    'tons': tons,
    if (spaceTons != tons) 'spaceTons': spaceTons,
  };

  static CarrierCargoMove? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    final market = json['market'];
    final symbol = json['symbol'];
    final tons = json['tons'];
    if (at == null || market is! int || symbol is! String || tons is! int) {
      return null;
    }
    return CarrierCargoMove(
      at: at,
      marketId: market,
      symbol: symbol,
      tons: tons,
      spaceTons: json['spaceTons'] is int ? json['spaceTons'] as int : null,
    );
  }
}

/// Confirmed host body. Keep system addresses exact on web clients.
typedef CarrierOrbit = ({String address, int body});

/// The fleet carrier of the player as the journal tells it.
class CarrierState {
  const CarrierState({
    this.id,
    this.callsign,
    this.name,
    this.system,
    this.orbit,
    this.tritium,
    this.jumpRange,
    this.jumpRangeMax,
    this.dockingAccess,
    this.allowNotorious,
    this.balance,
    this.reserve,
    this.available,
    this.serviceTariffs = const {},
    this.spaceTotal,
    this.spaceFree,
    this.spacePacks,
    this.spaceReserved,
    this.spaceServices,
    this.services = const [],
    this.decommission,
    this.pendingDecommission = false,
    this.jump,
    this.jumpedAt,
    this.cargoMoves = const [],
  });

  final int? id;
  final String? callsign;
  final String? name;

  /// Where the carrier is, as far as the journal tells: after a jump the
  /// player was aboard of, or a completed requested jump.
  final String? system;

  final CarrierOrbit? orbit;

  /// Tons of tritium in the tank.
  final int? tritium;
  final double? jumpRange;
  final double? jumpRangeMax;
  final String? dockingAccess;
  final bool? allowNotorious;
  final int? balance;
  final int? reserve;
  final int? available;
  final Map<String, int> serviceTariffs;
  final int? spaceTotal;
  final int? spaceFree;
  final int? spacePacks;
  final int? spaceReserved;
  final int? spaceServices;
  final List<CarrierService> services;

  bool get blackMarketOpen => services.any(
    (service) =>
        service.role.toLowerCase() == 'blackmarket' &&
        service.activated &&
        service.enabled != false,
  );

  /// When the carrier is scrapped, if it is being decommissioned.
  final DateTime? decommission;
  final bool pendingDecommission;
  final CarrierJumpPlan? jump;

  /// When the carrier last jumped (as the journal told).
  final DateTime? jumpedAt;

  /// The latest cargo moves at carriers the player docked at, oldest first:
  /// the journal tells no more than these about the hold of a carrier.
  final List<CarrierCargoMove> cargoMoves;

  /// The most [cargoMoves] kept.
  static const int maxCargoMoves = 500;

  /// The hold of the carrier [marketId]: [base], as CAPI told it [at], and
  /// what the journal saw moved since.
  Map<String, int> cargoOf(
    final int marketId,
    final Map<String, int> base,
    final DateTime at,
  ) {
    final hold = {...base};
    for (final m in cargoMoves) {
      if (m.marketId != marketId || !m.at.isAfter(at)) continue;
      final tons = (hold[m.symbol] ?? 0) + m.tons;
      if (tons > 0) {
        hold[m.symbol] = tons;
      } else {
        hold.remove(m.symbol);
      }
    }
    return hold;
  }

  bool get isKnown => id != null || callsign != null || name != null;

  /// The jump as of [now]: `null` once it has been made.
  CarrierJumpPlan? pendingJump(final DateTime now) =>
      jump != null && jump!.departure.isAfter(now) ? jump : null;

  /// Time until the carrier leaves, `null` if no jump is pending at [now].
  Duration? countdown(final DateTime now) =>
      pendingJump(now)?.departure.difference(now);

  /// Where the carrier is at [now]: the destination once the jump departed.
  String? systemAt(final DateTime now) =>
      jump != null && !jump!.departure.isAfter(now) ? jump!.system : system;

  CarrierState copyWith({
    final int? id,
    final String? callsign,
    final String? name,
    final String? system,
    final CarrierOrbit? orbit,
    final bool clearOrbit = false,
    final int? tritium,
    final double? jumpRange,
    final double? jumpRangeMax,
    final String? dockingAccess,
    final bool? allowNotorious,
    final int? balance,
    final int? reserve,
    final int? available,
    final Map<String, int>? serviceTariffs,
    final int? spaceTotal,
    final int? spaceFree,
    final int? spacePacks,
    final int? spaceReserved,
    final int? spaceServices,
    final List<CarrierService>? services,
    final DateTime? decommission,
    final bool? pendingDecommission,
    final CarrierJumpPlan? jump,
    final bool clearJump = false,
    final bool clearDecommission = false,
    final DateTime? jumpedAt,
    final List<CarrierCargoMove>? cargoMoves,
  }) => CarrierState(
    id: id ?? this.id,
    callsign: callsign ?? this.callsign,
    name: name ?? this.name,
    system: system ?? this.system,
    orbit: clearOrbit ? null : orbit ?? this.orbit,
    tritium: tritium ?? this.tritium,
    jumpRange: jumpRange ?? this.jumpRange,
    jumpRangeMax: jumpRangeMax ?? this.jumpRangeMax,
    dockingAccess: dockingAccess ?? this.dockingAccess,
    allowNotorious: allowNotorious ?? this.allowNotorious,
    balance: balance ?? this.balance,
    reserve: reserve ?? this.reserve,
    available: available ?? this.available,
    serviceTariffs: serviceTariffs ?? this.serviceTariffs,
    spaceTotal: spaceTotal ?? this.spaceTotal,
    spaceFree: spaceFree ?? this.spaceFree,
    spacePacks: spacePacks ?? this.spacePacks,
    spaceReserved: spaceReserved ?? this.spaceReserved,
    spaceServices: spaceServices ?? this.spaceServices,
    services: services ?? this.services,
    decommission: clearDecommission ? null : decommission ?? this.decommission,
    pendingDecommission: pendingDecommission ?? this.pendingDecommission,
    jump: clearJump ? null : jump ?? this.jump,
    jumpedAt: jumpedAt ?? this.jumpedAt,
    cargoMoves: cargoMoves ?? this.cargoMoves,
  );

  Map<String, Object?> toJson() => {
    'id': ?id,
    'callsign': ?callsign,
    'name': ?name,
    'system': ?system,
    'orbitAddress': ?orbit?.address,
    'orbitBody': ?orbit?.body,
    'tritium': ?tritium,
    'range': ?jumpRange,
    'rangeMax': ?jumpRangeMax,
    'docking': ?dockingAccess,
    'notorious': ?allowNotorious,
    'balance': ?balance,
    'reserve': ?reserve,
    'available': ?available,
    if (serviceTariffs.isNotEmpty) 'serviceTariffs': serviceTariffs,
    'space': ?spaceTotal,
    'free': ?spaceFree,
    'spacePacks': ?spacePacks,
    'spaceReserved': ?spaceReserved,
    'spaceServices': ?spaceServices,
    if (services.isNotEmpty) 'services': [for (final s in services) s.toJson()],
    if (decommission != null)
      'decommission': decommission!.toUtc().toIso8601String(),
    if (pendingDecommission) 'pending': true,
    if (jump != null) 'jump': jump!.toJson(),
    if (jumpedAt != null) 'jumpedAt': jumpedAt!.toUtc().toIso8601String(),
    if (cargoMoves.isNotEmpty)
      'cargoMoves': [for (final m in cargoMoves) m.toJson()],
  };

  static CarrierState? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    int? i(final String k) => json[k] is num ? (json[k] as num).toInt() : null;
    double? d(final String k) =>
        json[k] is num ? (json[k] as num).toDouble() : null;
    String? s(final String k) => json[k] is String ? json[k] as String : null;
    return CarrierState(
      id: i('id'),
      callsign: s('callsign'),
      name: s('name'),
      system: s('system'),
      orbit: switch ((s('orbitAddress'), i('orbitBody'))) {
        (final address?, final body?) => (address: address, body: body),
        _ => null,
      },
      tritium: i('tritium'),
      jumpRange: d('range'),
      jumpRangeMax: d('rangeMax'),
      dockingAccess: s('docking'),
      allowNotorious: json['notorious'] as bool?,
      balance: i('balance'),
      reserve: i('reserve'),
      available: i('available'),
      serviceTariffs: {
        if (json['serviceTariffs'] case final Map<Object?, Object?> tariffs)
          for (final MapEntry(:key, :value) in tariffs.entries)
            if (key is String && key.isNotEmpty && value is int) key: value,
      },
      spaceTotal: i('space'),
      spaceFree: i('free')?.toSigned(32),
      spacePacks: i('spacePacks'),
      spaceReserved: i('spaceReserved'),
      spaceServices: i('spaceServices'),
      services: [
        if (json['services'] is List)
          for (final x in json['services'] as List)
            ?CarrierService.tryFromJson(x),
      ],
      decommission: DateTime.tryParse('${json['decommission']}'),
      pendingDecommission: json['pending'] == true,
      jump: CarrierJumpPlan.tryFromJson(json['jump']),
      jumpedAt: DateTime.tryParse('${json['jumpedAt']}'),
      cargoMoves: [
        if (json['cargoMoves'] is List)
          for (final m in json['cargoMoves'] as List)
            ?CarrierCargoMove.tryFromJson(m),
      ],
    );
  }
}

/// Folds the carrier events of the journal into a [CarrierState].
class CarrierTracker {
  CarrierTracker() : _keepRecentMoves = true;

  CarrierTracker.fromJournalState(
    final Map<String, Object?> json, {
    this._keepRecentMoves = false,
  }) : _state = CarrierState.tryFromJson(json['state']) ?? const CarrierState(),
       _dockedCarrier = _int(json['docked']),
       _cargoTons = _int(json['cargoTons']),
       _statsAt = _time(json['statsAt']),
       _knownFuel = _int(json['knownFuel']) {
    final orders = json['purchaseQuantities'];
    if (orders is Map<Object?, Object?>) {
      for (final MapEntry(:key, :value) in orders.entries) {
        if (key is String && value is int && value >= 0) {
          _purchaseQuantities[key] = value;
        }
      }
    }
    _reservationUncertain = json['reservationUncertain'] == true;
    _marketObserved = json['marketObserved'] == true;
    _shipPacks.load(json['shipPacks']);
    _modulePacks.load(json['modulePacks']);
  }

  static const events = {
    'Commander',
    'LoadGame',
    'Docked',
    'Location',
    'Undocked',
    'FSDJump',
    'SupercruiseEntry',
    'Died',
    'CargoTransfer',
    'MarketBuy',
    'MarketSell',
    'CarrierBuy',
    'CarrierStats',
    'CarrierFinance',
    'CarrierBankTransfer',
    'CarrierDepositFuel',
    'CarrierDockingPermission',
    'CarrierNameChange',
    'CarrierNameChanged',
    'CarrierCrewServices',
    'CarrierModulePack',
    'CarrierShipPack',
    'CarrierJumpRequest',
    'CarrierJumpCancelled',
    'CarrierLocation',
    'CarrierJump',
    'CarrierDecommission',
    'CarrierCancelDecommission',
    'CarrierTradeOrder',
    'Market',
    'FCMaterials',
    'BuyMicroResources',
    'BuyMicroResource',
    'SellMicroResources',
  };

  CarrierState _state = const CarrierState();
  CarrierState get state => _state;
  final bool _keepRecentMoves;
  int? get currentFuel => _knownFuel;

  Map<String, Object?> toJournalState() => {
    'state': _state.toJson()..remove('cargoMoves'),
    'docked': ?_dockedCarrier,
    'cargoTons': ?_cargoTons,
    'statsAt': ?_statsAt?.toIso8601String(),
    'knownFuel': ?_knownFuel,
    if (_purchaseQuantities.isNotEmpty)
      'purchaseQuantities': _purchaseQuantities,
    if (_reservationUncertain) 'reservationUncertain': true,
    if (_marketObserved) 'marketObserved': true,
    'shipPacks': ?_shipPacks.toJson(),
    'modulePacks': ?_modulePacks.toJson(),
  };

  /// As [toJournalState], with what only the running session needs.
  Map<String, Object?> toCheckpoint() => {
    ...toJournalState(),
    'state': _state.toJson(),
    'tritium': _knownTritium,
    if (_carrierOrbit case final orbit?)
      'orbit': {
        'carrier': orbit.carrier,
        'address': orbit.location.address,
        'body': orbit.location.body,
      },
  };

  factory CarrierTracker.fromCheckpoint(final Object? json) {
    final saved = (json! as Map).cast<String, Object?>();
    final tracker = CarrierTracker.fromJournalState(
      saved,
      keepRecentMoves: true,
    ).._knownTritium = saved['tritium']! as int;
    if (saved['orbit'] case final Map<Object?, Object?> orbit) {
      tracker._carrierOrbit = (
        carrier: orbit['carrier']! as int,
        location: (
          address: orbit['address']! as String,
          body: orbit['body']! as int,
        ),
      );
    }
    return tracker;
  }

  /// The movements emitted by the most recent event, including several entries
  /// in one cargo transfer. The journal writer stores them without the UI cap.
  final List<CarrierCargoMove> lastMoves = [];

  /// The market id of the fleet carrier the player is docked at.
  int? _dockedCarrier;
  ({int carrier, CarrierOrbit location})? _carrierOrbit;

  /// Only set for the event which starts a jump with the commander aboard.
  CarrierJumpPlan? get rideStarted => _rideStarted;
  CarrierJumpPlan? _rideStarted;

  /// Journal depot reading before [rideStarted], if fresh for this jump.
  int? get departureFuel => _departureFuel;
  int? _departureFuel;
  int? _knownFuel;

  /// Cargo tonnage from CarrierStats, updated for subsequent transfers.
  int? get cargoTons => _cargoTons;
  int? _cargoTons;
  DateTime? _statsAt;
  final _purchaseQuantities = <String, int>{};
  bool _reservationUncertain = false;
  bool _marketObserved = false;
  final _shipPacks = _CarrierPackSpace();
  final _modulePacks = _CarrierPackSpace();

  int? get modulePackSpace => _modulePacks._space;
  int? get shipPackSpace => _shipPacks._space;

  int get _knownReserved =>
      _purchaseQuantities.values.fold(0, (sum, n) => sum + n);

  String _orderKey(CarrierMarket board, String symbol) =>
      '${board.name}:$symbol';

  /// Demand from the matching Market.json at the owner's carrier.
  void observeMarket(CarrierOrderChange change) {
    if (change.board != CarrierMarket.commodity ||
        change.kind != CarrierOrderChangeKind.snapshot) {
      return;
    }
    final observed = {
      for (final order in change.orders)
        if (order.buy) _orderKey(change.board, order.symbol): order.quantity,
    };
    final prefix = '${change.board.name}:';
    final changedDemand = _purchaseQuantities.entries.any(
      (entry) =>
          entry.key.startsWith(prefix) &&
          entry.value != (observed[entry.key] ?? 0),
    );
    _purchaseQuantities.removeWhere((key, _) => key.startsWith(prefix));
    _purchaseQuantities.addAll(observed);
    _marketObserved = true;
    if (_knownReserved == _state.spaceReserved) {
      _reservationUncertain = false;
    } else if (changedDemand) {
      _reservationUncertain = true;
    }
  }

  void _setTradeOrder(CarrierOrderChange change) {
    final key = _orderKey(change.board, change.symbol!);
    final reserved = _state.spaceReserved;
    final knowAbsent =
        _knownReserved == reserved ||
        (_marketObserved && change.board == CarrierMarket.commodity);
    final previous = _purchaseQuantities[key] ?? (knowAbsent ? 0 : null);
    final order = change.orders.firstOrNull;
    final quantity = order?.buy == true ? order!.quantity : 0;
    _purchaseQuantities[key] = quantity;
    if (reserved == null || _reservationUncertain) return;
    if (previous == null || previous > reserved) {
      // Some orders predate the available journal, or visitors filled them.
      // Keep the last reading until the game gives a new baseline.
      _reservationUncertain = true;
      return;
    }
    final delta = quantity - previous;
    final free = _state.spaceFree;
    _state = _state.copyWith(
      spaceReserved: reserved + delta,
      spaceFree: free == null ? null : free - delta,
    );
  }

  void _clearCapacityTracking() {
    _purchaseQuantities.clear();
    _reservationUncertain = false;
    _marketObserved = false;
    _shipPacks.load(null);
    _modulePacks.load(null);
  }

  // The journal lists transfers by commodity but only the total hold in
  // CarrierStats. Start at zero and discard the bound on unobserved changes.
  int _knownTritium = 0;
  int get knownTritium => _knownTritium;

  void clear() {
    _state = const CarrierState();
    _dockedCarrier = null;
    _carrierOrbit = null;
    _rideStarted = null;
    _departureFuel = _knownFuel = null;
    _cargoTons = null;
    _knownTritium = 0;
    _statsAt = null;
    _clearCapacityTracking();
  }

  static CarrierOrbit? _reportedOrbit(Map<String, dynamic> event) {
    final address = _int(event['SystemAddress']);
    final body = _int(event['BodyID']);
    if (address == null || body == null || body < 0) return null;
    return (address: address.toString(), body: body);
  }

  static int? _int(final Object? v) => v is num ? v.toInt() : null;
  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static DateTime? _time(final Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  Map<String, int>? _serviceTariffs(Object? finance) {
    if (finance is! Map) return null;
    const prefix = 'TaxRate_';
    final legacy = _int(finance['TaxRate']);
    final tariffs = {
      if (legacy != null)
        for (final service in {
          'pioneersupplies',
          'shipyard',
          'rearm',
          'outfitting',
          'refuel',
          'repair',
          ..._state.serviceTariffs.keys,
        })
          service: legacy,
      for (final MapEntry(:key, :value) in finance.entries)
        if (key is String &&
            key.startsWith(prefix) &&
            key.length > prefix.length &&
            value is int)
          key.substring(prefix.length).toLowerCase(): value,
    };
    return tariffs.isEmpty ? null : {..._state.serviceTariffs, ...tariffs};
  }

  /// Takes the journal event [json] into account, returns whether the carrier
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    lastMoves.clear();
    _rideStarted = null;
    _departureFuel = null;
    final before = _state.toJson().toString();
    final at = _time(json['timestamp']);
    final id = _int(json['CarrierID']);
    final type = json['CarrierType'];
    final personal = type == null || type == 'FleetCarrier';
    final own =
        personal && (id == null || _state.id == null || _state.id == id);
    switch (json['event']) {
      case 'Docked' || 'Location':
        final docked = json['event'] == 'Docked' || json['Docked'] == true;
        _dockedCarrier = docked && json['StationType'] == 'FleetCarrier'
            ? _int(json['MarketID'])
            : null;
        // When logging in on the concourse, Location can report the parent
        // star instead of a station. Only infer a ride for that same orbit.
        final orbit = _carrierOrbit;
        _carrierOrbit = null;
        if (!docked &&
            orbit != null &&
            json['OnFoot'] == true &&
            json['BodyType'] == 'Star' &&
            json['StationType'] == null &&
            json['MarketID'] == null &&
            json['SystemAddress']?.toString() == orbit.location.address &&
            json['BodyID'] == orbit.location.body) {
          _dockedCarrier = orbit.carrier;
        }
      // Disembark on a carrier can say OnStation=false even on its
      // concourse. Walking out of the hangar keeps the docking context.
      case 'Undocked' ||
          'FSDJump' ||
          'SupercruiseEntry' ||
          'Died' ||
          'Commander':
        _dockedCarrier = null;
        _carrierOrbit = null;
      case 'LoadGame':
        // CarrierLocation can precede LoadGame by a fraction of a second.
        _dockedCarrier = null;
      case 'CargoTransfer':
        final transfers = json['Transfers'];
        if (transfers is! List) break;
        for (final t in transfers) {
          if (t is! Map) continue;
          final sign = switch (t['Direction']) {
            'tocarrier' => 1,
            'toship' => -1,
            _ => 0,
          };
          _move(at, _dockedCarrier, t['Type'], _int(t['Count']), sign);
        }
      case 'MarketSell' || 'MarketBuy':
        final market = _int(json['MarketID']);
        if (market != _state.id && market != _dockedCarrier) break;
        final fillsPurchaseOrder = json['event'] == 'MarketSell';
        _move(
          at,
          market,
          json['Type'],
          _int(json['Count']),
          fillsPurchaseOrder ? 1 : -1,
          fillsPurchaseOrder: fillsPurchaseOrder,
          blackMarket: json['BlackMarket'] == true,
        );
      case 'CarrierBuy' when personal && id != null:
        _state = CarrierState(
          id: id,
          callsign: _s(json['Callsign']),
          system: _s(json['Location']),
        );
        _knownFuel = _cargoTons = null;
        _knownTritium = 0;
        _statsAt = null;
        _clearCapacityTracking();
      case 'CarrierTradeOrder' when own && id != null:
        _state = _state.copyWith(id: id);
        if (CarrierOrderChange.fromEvent(json, id)
            case final CarrierOrderChange change) {
          _setTradeOrder(change);
        }
      case 'CarrierStats' when personal:
        final fin = json['Finance'];
        final space = json['SpaceUsage'];
        int? capacity(String field) => space is Map ? _int(space[field]) : null;
        if (_state.id != null && id != null && id != _state.id) {
          _state = CarrierState(cargoMoves: _state.cargoMoves);
          _knownFuel = null;
          _knownTritium = 0;
          _statsAt = null;
          _clearCapacityTracking();
        }
        final reported = capacity('Cargo');
        final ships = capacity('ShipPacks');
        final modules = capacity('ModulePacks');
        _shipPacks.readStats(json['ShipPacks'], ships);
        _modulePacks.readStats(json['ModulePacks'], modules);
        final reserved = capacity('CargoSpaceReserved');
        if (reserved != null) {
          if (_knownReserved > reserved) {
            _purchaseQuantities.clear();
            _marketObserved = false;
          }
          _reservationUncertain = false;
        }
        if (_statsAt == null && id != null) {
          // A commander can unload the ship before opening carrier management
          // for the first time in this session.
          for (final move in _state.cargoMoves) {
            if (move.marketId == id && move.symbol == 'tritium') {
              _knownTritium = (_knownTritium + move.tons).clamp(0, 25000);
            }
          }
          if (_knownTritium > (reported ?? 0)) _knownTritium = 0;
        } else if (reported != _cargoTons) {
          _knownTritium = 0;
        }
        _statsAt = at;
        _cargoTons = reported;
        _knownFuel = _int(json['FuelLevel']) ?? _knownFuel;
        _state = _state.copyWith(
          id: id,
          callsign: _s(json['Callsign']),
          name: _s(json['Name']),
          tritium: _knownFuel,
          jumpRange: (json['JumpRangeCurr'] as num?)?.toDouble(),
          jumpRangeMax: (json['JumpRangeMax'] as num?)?.toDouble(),
          dockingAccess: _s(json['DockingAccess']),
          allowNotorious: json['AllowNotorious'] as bool?,
          pendingDecommission: json['PendingDecommission'] == true,
          clearDecommission: json['PendingDecommission'] != true,
          balance: fin is Map ? _int(fin['CarrierBalance']) : null,
          reserve: fin is Map ? _int(fin['ReserveBalance']) : null,
          available: fin is Map ? _int(fin['AvailableBalance']) : null,
          serviceTariffs: _serviceTariffs(fin),
          spaceTotal: capacity('TotalCapacity'),
          // Overcommitted carriers can report a negative FreeSpace as uint32.
          spaceFree: capacity('FreeSpace')?.toSigned(32),
          spacePacks: ships != null && modules != null ? ships + modules : null,
          spaceReserved: reserved,
          spaceServices: capacity('Crew'),
          services: json['Crew'] is List
              ? [
                  for (final c in json['Crew'] as List)
                    if (c is Map && _s(c['CrewRole']) != null)
                      CarrierService(
                        role: c['CrewRole'] as String,
                        activated: c['Activated'] == true,
                        enabled: c['Enabled'] as bool?,
                        crewName: _s(c['CrewName']),
                      ),
                ]
              : null,
        );
      case 'CarrierFinance' when own:
        _state = _state.copyWith(
          id: id,
          balance: _int(json['CarrierBalance']),
          reserve: _int(json['ReserveBalance']),
          available: _int(json['AvailableBalance']),
          serviceTariffs: _serviceTariffs(json),
        );
      case 'CarrierBankTransfer' when own:
        _state = _state.copyWith(balance: _int(json['CarrierBalance']));
      case 'CarrierDepositFuel'
          when personal && (id == null || id == _state.id):
        _knownFuel = _int(json['Total']) ?? _knownFuel;
        _state = _state.copyWith(tritium: _knownFuel);
      case 'CarrierDockingPermission' when own:
        _state = _state.copyWith(
          dockingAccess: _s(json['DockingAccess']),
          allowNotorious: json['AllowNotorious'] as bool?,
        );
      case 'CarrierNameChange' || 'CarrierNameChanged' when own:
        _state = _state.copyWith(
          name: _s(json['Name']),
          callsign: _s(json['Callsign']),
        );
      case 'CarrierCrewServices' when own:
        final role = _s(json['CrewRole']);
        if (role == null) break;
        final op = '${json['Operation']}'.toLowerCase();
        final list = [..._state.services];
        final i = list.indexWhere((s) => s.role == role);
        final old = i >= 0 ? list[i] : CarrierService(role: role);
        final next = switch (op) {
          'activate' => CarrierService(
            role: role,
            activated: true,
            enabled: true,
            crewName: _s(json['CrewName']) ?? old.crewName,
          ),
          'deactivate' => CarrierService(role: role),
          'pause' => CarrierService(
            role: role,
            activated: true,
            enabled: false,
            crewName: old.crewName,
          ),
          'resume' => CarrierService(
            role: role,
            activated: true,
            enabled: true,
            crewName: old.crewName,
          ),
          'replace' => CarrierService(
            role: role,
            activated: old.activated,
            enabled: old.enabled,
            crewName: _s(json['CrewName']) ?? old.crewName,
          ),
          _ => old,
        };
        if (i >= 0) {
          list[i] = next;
        } else {
          list.add(next);
        }
        final occupancy = _serviceSpace[role.toLowerCase()];
        final installed = _state.spaceServices;
        final free = _state.spaceFree;
        final delta = occupancy == null || old.activated == next.activated
            ? 0
            : next.activated
            ? occupancy
            : -occupancy;
        if (delta != 0 && (installed == null || installed + delta >= 0)) {
          _state = _state.copyWith(
            spaceServices: installed == null ? null : installed + delta,
            spaceFree: free == null ? null : free - delta,
          );
        }
        _state = _state.copyWith(id: id, services: list);
      case 'CarrierShipPack' || 'CarrierModulePack'
          when own && id != null && id == _state.id:
        final packs = json['event'] == 'CarrierShipPack'
            ? _shipPacks
            : _modulePacks;
        final released = packs.apply(json);
        if (released == 0) break;
        final occupied = _state.spacePacks;
        final free = _state.spaceFree;
        if (occupied != null && occupied >= released) {
          _state = _state.copyWith(
            spacePacks: occupied - released,
            spaceFree: free == null ? null : free + released,
          );
        }
      case 'CarrierJumpRequest' when own:
        final plan = CarrierJumpPlan.fromRequest(json);
        _state = _state.copyWith(id: id, jump: plan, clearJump: plan == null);
      case 'CarrierJumpCancelled' when own:
        _state = _state.copyWith(clearJump: true);
      case 'CarrierLocation' when personal && id != null:
        final orbit = _reportedOrbit(json);
        _carrierOrbit = orbit == null ? null : (carrier: id, location: orbit);
        if (_state.id != null && id != _state.id) break;
        // The game can report the owner's carrier at login before any
        // management or market event in this session.
        _state = _state.copyWith(
          id: id,
          system: _s(json['StarSystem']),
          orbit: orbit,
          clearOrbit: orbit == null,
        );
        final plan = _state.jump;
        if (plan == null || at == null || !plan._matches(json)) break;
        // The game also emits CarrierLocation on login and for remote
        // jumps. Actual departures can lead DepartureTime by a few seconds.
        if (at.difference(plan.departure).abs() > const Duration(seconds: 15)) {
          break;
        }
        if (_dockedCarrier == id) {
          _rideStarted = plan;
          _departureFuel = _knownFuel;
        }
        _knownFuel = null;
        _state = _state.copyWith(system: plan.system, clearJump: true);
      case 'CarrierJump' when personal:
        // On foot, CarrierJump has no MarketID. Check the planned
        // destination, or use the last docking after CarrierLocation.
        final market = _int(json['MarketID']);
        if (market != null) {
          _dockedCarrier = market;
          if (market != _state.id) break;
        } else if (_state.jump case final plan?) {
          if (!plan._matches(json)) break;
        } else if (_state.id == null || _dockedCarrier != _state.id) {
          break;
        }
        // The player was aboard: this is where the carrier is now.
        _knownFuel = null;
        final orbit = _reportedOrbit(json);
        _state = _state.copyWith(
          system: _s(json['StarSystem']),
          orbit: orbit,
          clearOrbit: orbit == null && _state.system != json['StarSystem'],
          clearJump: true,
          jumpedAt: at,
        );
      case 'CarrierDecommission' when own:
        final scrap = json['ScrapTime'];
        _state = _state.copyWith(
          id: id,
          pendingDecommission: true,
          decommission: scrap is num
              ? DateTime.fromMillisecondsSinceEpoch(
                  scrap.toInt() * 1000,
                  isUtc: true,
                )
              : null,
        );
      case 'CarrierCancelDecommission' when own:
        _state = _state.copyWith(
          id: id,
          pendingDecommission: false,
          clearDecommission: true,
        );
    }
    return before != _state.toJson().toString();
  }

  void _move(
    final DateTime? at,
    final int? carrier,
    final Object? type,
    final int? count,
    final int sign, {
    bool fillsPurchaseOrder = false,
    bool blackMarket = false,
  }) {
    if (at == null || carrier == null || type is! String) return;
    if (count == null || count <= 0 || sign == 0) return;
    final tons = sign * count;
    final free = _state.spaceFree;
    final adjust =
        carrier == _state.id && _statsAt != null && !at.isBefore(_statsAt!);
    final symbol = commoditySymbol(type);
    if (fillsPurchaseOrder && carrier == _state.id) {
      final board = blackMarket
          ? CarrierMarket.blackMarket
          : CarrierMarket.commodity;
      final key = _orderKey(board, symbol);
      if (_purchaseQuantities[key] case final int remaining
          when remaining > 0) {
        _purchaseQuantities[key] = (remaining - count).clamp(0, remaining);
      }
    }
    if (adjust && _cargoTons != null) {
      _cargoTons = _cargoTons! + tons;
      if (symbol == 'tritium') {
        _knownTritium = (_knownTritium + tons).clamp(0, 25000);
      }
      if (_knownTritium > _cargoTons!) _knownTritium = 0;
    }
    final move = CarrierCargoMove(
      at: at,
      marketId: carrier,
      symbol: symbol,
      tons: tons,
      // Filling a buy order turns reserved space into cargo at the same rate.
      spaceTons: fillsPurchaseOrder ? 0 : tons,
    );
    lastMoves.add(move);
    final reserved = _state.spaceReserved;
    final spaceReserved =
        adjust &&
            fillsPurchaseOrder &&
            !_reservationUncertain &&
            reserved != null &&
            reserved > 0
        ? (reserved - tons).clamp(0, reserved)
        : null;
    if (!_keepRecentMoves) {
      if (adjust && (free != null || spaceReserved != null)) {
        _state = _state.copyWith(
          spaceFree: free == null ? null : free - move.spaceTons,
          spaceReserved: spaceReserved,
        );
      }
      return;
    }
    final moves = [..._state.cargoMoves, move];
    _state = _state.copyWith(
      spaceFree: adjust && free != null ? free - move.spaceTons : null,
      spaceReserved: spaceReserved,
      cargoMoves: moves.length > CarrierState.maxCargoMoves
          ? moves.sublist(moves.length - CarrierState.maxCargoMoves)
          : moves,
    );
  }
}

/// Tracks which packs are installed and the last observed occupied space.
/// Removing the last pack clears that space even if visitors bought stock.
final class _CarrierPackSpace {
  int? _space;
  Set<String>? _packs;

  void load(Object? data) {
    _space = data is Map ? CarrierTracker._int(data['space']) : null;
    final packs = data is Map ? data['packs'] : null;
    _packs = packs is List ? packs.whereType<String>().toSet() : null;
  }

  Map<String, Object?>? toJson() => _space == null && _packs == null
      ? null
      : {
          'space': ?_space,
          if (_packs case final packs?) 'packs': packs.toList(),
        };

  static String? _key(Object? raw) => switch (raw) {
    {'PackTheme': final String theme, 'PackTier': final int tier} =>
      '$tier:$theme',
    _ => null,
  };

  void readStats(Object? raw, int? space) {
    if (space != null) _space = space;
    if (raw is List) {
      final packs = {for (final item in raw) ?_key(item)};
      _packs = packs.length == raw.length ? packs : null;
    }
  }

  int apply(Map<String, dynamic> event) {
    final packs = _packs;
    final key = _key(event);
    if (packs == null || key == null) return 0;
    final operation = '${event['Operation']}'.toLowerCase();
    if (operation == 'buypack' || operation == 'restockpack') {
      packs.add(key);
    } else if (operation == 'sellpack' && packs.remove(key) && packs.isEmpty) {
      final released = _space ?? 0;
      _space = 0;
      return released;
    }
    return 0;
  }
}
