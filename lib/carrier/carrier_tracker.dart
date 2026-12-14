import 'package:edna/cargo/cargo_model.dart' show commoditySymbol;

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
  });

  final DateTime at;

  /// The market id of the carrier.
  final int marketId;

  /// See `commoditySymbol`.
  final String symbol;
  final int tons;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'market': marketId,
    'symbol': symbol,
    'tons': tons,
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
    );
  }
}

/// The fleet carrier of the player as the journal tells it.
class CarrierState {
  const CarrierState({
    this.id,
    this.callsign,
    this.name,
    this.system,
    this.tritium,
    this.jumpRange,
    this.jumpRangeMax,
    this.dockingAccess,
    this.allowNotorious,
    this.balance,
    this.reserve,
    this.available,
    this.taxRate,
    this.spaceTotal,
    this.spaceFree,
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

  /// Tons of tritium in the tank.
  final int? tritium;
  final double? jumpRange;
  final double? jumpRangeMax;
  final String? dockingAccess;
  final bool? allowNotorious;
  final int? balance;
  final int? reserve;
  final int? available;
  final int? taxRate;
  final int? spaceTotal;
  final int? spaceFree;
  final List<CarrierService> services;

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
    final int? tritium,
    final double? jumpRange,
    final double? jumpRangeMax,
    final String? dockingAccess,
    final bool? allowNotorious,
    final int? balance,
    final int? reserve,
    final int? available,
    final int? taxRate,
    final int? spaceTotal,
    final int? spaceFree,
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
    tritium: tritium ?? this.tritium,
    jumpRange: jumpRange ?? this.jumpRange,
    jumpRangeMax: jumpRangeMax ?? this.jumpRangeMax,
    dockingAccess: dockingAccess ?? this.dockingAccess,
    allowNotorious: allowNotorious ?? this.allowNotorious,
    balance: balance ?? this.balance,
    reserve: reserve ?? this.reserve,
    available: available ?? this.available,
    taxRate: taxRate ?? this.taxRate,
    spaceTotal: spaceTotal ?? this.spaceTotal,
    spaceFree: spaceFree ?? this.spaceFree,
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
    'tritium': ?tritium,
    'range': ?jumpRange,
    'rangeMax': ?jumpRangeMax,
    'docking': ?dockingAccess,
    'notorious': ?allowNotorious,
    'balance': ?balance,
    'reserve': ?reserve,
    'available': ?available,
    'tax': ?taxRate,
    'space': ?spaceTotal,
    'free': ?spaceFree,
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
      tritium: i('tritium'),
      jumpRange: d('range'),
      jumpRangeMax: d('rangeMax'),
      dockingAccess: s('docking'),
      allowNotorious: json['notorious'] as bool?,
      balance: i('balance'),
      reserve: i('reserve'),
      available: i('available'),
      taxRate: i('tax'),
      spaceTotal: i('space'),
      spaceFree: i('free'),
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
  CarrierState _state = const CarrierState();
  CarrierState get state => _state;

  /// The market id of the fleet carrier the player is docked at.
  int? _dockedCarrier;

  void clear() {
    _state = const CarrierState();
    _dockedCarrier = null;
  }

  static int? _int(final Object? v) => v is num ? v.toInt() : null;
  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static DateTime? _time(final Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  /// Takes the journal event [json] into account, returns whether the carrier
  /// changed.
  bool apply(final Map<String, dynamic> json) {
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
      case 'Undocked' || 'FSDJump':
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
      case 'MarketSell' when _int(json['MarketID']) == _dockedCarrier:
        _move(at, _dockedCarrier, json['Type'], _int(json['Count']), 1);
      case 'MarketBuy' when _int(json['MarketID']) == _dockedCarrier:
        _move(at, _dockedCarrier, json['Type'], _int(json['Count']), -1);
      case 'CarrierStats' when personal:
        final fin = json['Finance'];
        final space = json['SpaceUsage'];
        _state = _state.copyWith(
          id: id,
          clearJump: _state.id != null && id != null && id != _state.id,
          callsign: _s(json['Callsign']),
          name: _s(json['Name']),
          tritium: _int(json['FuelLevel']),
          jumpRange: (json['JumpRangeCurr'] as num?)?.toDouble(),
          jumpRangeMax: (json['JumpRangeMax'] as num?)?.toDouble(),
          dockingAccess: _s(json['DockingAccess']),
          allowNotorious: json['AllowNotorious'] as bool?,
          pendingDecommission: json['PendingDecommission'] == true,
          clearDecommission: json['PendingDecommission'] != true,
          balance: fin is Map ? _int(fin['CarrierBalance']) : null,
          reserve: fin is Map ? _int(fin['ReserveBalance']) : null,
          available: fin is Map ? _int(fin['AvailableBalance']) : null,
          taxRate: fin is Map ? _int(fin['TaxRate']) : null,
          spaceTotal: space is Map ? _int(space['TotalCapacity']) : null,
          spaceFree: space is Map ? _int(space['FreeSpace']) : null,
          services: [
            if (json['Crew'] is List)
              for (final c in json['Crew'] as List)
                if (c is Map && _s(c['CrewRole']) != null)
                  CarrierService(
                    role: c['CrewRole'] as String,
                    activated: c['Activated'] == true,
                    enabled: c['Enabled'] as bool?,
                    crewName: _s(c['CrewName']),
                  ),
          ],
        );
      case 'CarrierFinance':
        _state = _state.copyWith(
          balance: _int(json['CarrierBalance']),
          reserve: _int(json['ReserveBalance']),
          available: _int(json['AvailableBalance']),
          taxRate: _int(json['TaxRate']),
        );
      case 'CarrierBankTransfer':
        _state = _state.copyWith(balance: _int(json['CarrierBalance']));
      case 'CarrierDepositFuel':
        _state = _state.copyWith(tritium: _int(json['Total']));
      case 'CarrierDockingPermission':
        _state = _state.copyWith(
          dockingAccess: _s(json['DockingAccess']),
          allowNotorious: json['AllowNotorious'] as bool?,
        );
      case 'CarrierNameChange':
        _state = _state.copyWith(
          name: _s(json['Name']),
          callsign: _s(json['Callsign']),
        );
      case 'CarrierCrewServices':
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
        _state = _state.copyWith(services: list);
      case 'CarrierJumpRequest' when own:
        final plan = CarrierJumpPlan.fromRequest(json);
        _state = _state.copyWith(id: id, jump: plan, clearJump: plan == null);
      case 'CarrierJumpCancelled' when own:
        _state = _state.copyWith(clearJump: true);
      case 'CarrierJump' when personal:
        final market = _int(json['MarketID']);
        if (market != null && _state.id != null && market != _state.id) break;
        if (_state.jump case final plan? when market == null) {
          final address = json['SystemAddress'];
          final matches = address != null && plan.address != null
              ? address.toString() == plan.address
              : json['StarSystem'] == plan.system;
          if (!matches) break;
        }
        // The player was aboard: this is where the carrier is now.
        _state = _state.copyWith(
          system: _s(json['StarSystem']),
          clearJump: true,
          jumpedAt: at,
        );
      case 'CarrierDecommission':
        final scrap = json['ScrapTime'];
        _state = _state.copyWith(
          pendingDecommission: true,
          decommission: scrap is num
              ? DateTime.fromMillisecondsSinceEpoch(
                  scrap.toInt() * 1000,
                  isUtc: true,
                )
              : null,
        );
      case 'CarrierCancelDecommission':
        _state = _state.copyWith(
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
    final int sign,
  ) {
    if (at == null || carrier == null || type is! String) return;
    if (count == null || count <= 0 || sign == 0) return;
    final moves = [
      ..._state.cargoMoves,
      CarrierCargoMove(
        at: at,
        marketId: carrier,
        symbol: commoditySymbol(type),
        tons: sign * count,
      ),
    ];
    _state = _state.copyWith(
      cargoMoves: moves.length > CarrierState.maxCargoMoves
          ? moves.sublist(moves.length - CarrierState.maxCargoMoves)
          : moves,
    );
  }
}
