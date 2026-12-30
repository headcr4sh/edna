import 'package:edna/cargo/cargo_model.dart' show CargoItem, commoditySymbol;

/// Where credits of a session came from, or went to.
enum EarningKind {
  exploration('Exploration data'),
  exobiology('Exobiology'),
  trade('Trade'),
  mining('Mining & salvage'),
  combat('Bounties & bonds'),
  missions('Missions'),
  operations('Operations'),
  other('Other income'),
  purchases('Commodity purchases', cost: true),
  repairs('Repairs', cost: true),
  fuel('Fuel', cost: true),
  supplies('Ammo, limpets & restock', cost: true),
  rebuy('Rebuy', cost: true),
  fines('Fines & bounties paid', cost: true);

  const EarningKind(this.label, {this.cost = false});

  /// The English name, translated with `tr`.
  final String label;

  /// Whether credits of this kind were spent, not earned.
  final bool cost;

  static EarningKind? byName(final Object? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

/// One payment of the session: a sale, a reward or a cost.
class EarningEntry {
  const EarningEntry({
    required this.at,
    required this.kind,
    required this.amount,
    this.note,
    this.commodities = const [],
    this.constructionDelivery = false,
  });

  final DateTime at;
  final EarningKind kind;

  /// Credits, always counted from the side of [kind]: what was earned for
  /// income, what was paid for a cost.
  final int amount;

  /// Context such as the name of a mission.
  final String? note;

  /// The commodities exchanged in this payment.
  final List<CargoItem> commodities;

  /// Whether this payment came from a construction depot.
  final bool constructionDelivery;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'kind': kind.name,
    'amount': amount,
    'note': ?note,
    if (commodities.isNotEmpty)
      'commodities': [for (final item in commodities) item.toJson()],
    if (constructionDelivery) 'constructionDelivery': true,
  };

  static EarningEntry? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    final kind = EarningKind.byName(j['kind']);
    final amount = j['amount'];
    final commodities = j['commodities'];
    if (at == null || kind == null || amount is! num) return null;
    return EarningEntry(
      at: at,
      kind: kind,
      amount: amount.toInt(),
      note: j['note'] is String ? j['note'] as String : null,
      commodities: [
        if (commodities is List)
          for (final item in commodities) ?CargoItem.tryFromJson(item),
      ],
      constructionDelivery: j['constructionDelivery'] == true,
    );
  }
}

/// The credits of one session of the game, by [EarningKind].
class EarningsState {
  const EarningsState({
    this.started,
    this.last,
    this.totals = const {},
    this.recent = const [],
  });

  /// When the session began (`LoadGame`), else the first payment.
  final DateTime? started;

  /// The last payment.
  final DateTime? last;

  final Map<EarningKind, int> totals;

  /// The latest payments, newest first, at most [EarningsTracker.keep].
  final List<EarningEntry> recent;

  bool get isEmpty => totals.isEmpty;

  int _sum(final bool cost) => totals.entries
      .where((e) => e.key.cost == cost)
      .fold(0, (a, e) => a + e.value);

  int get income => _sum(false);
  int get costs => _sum(true);
  int get net => income - costs;

  /// From [started] to the last payment.
  Duration? get span {
    final from = started, to = last;
    return from == null || to == null ? null : to.difference(from);
  }

  /// [credits] per hour of [span]; `null` before five minutes, which tell
  /// nothing yet.
  double? perHour(final int credits) {
    final s = span;
    if (s == null || s < const Duration(minutes: 5)) return null;
    return credits / (s.inSeconds / 3600);
  }

  Map<String, Object?> toJson() => {
    if (started != null) 'started': started!.toUtc().toIso8601String(),
    if (last != null) 'last': last!.toUtc().toIso8601String(),
    'totals': {for (final e in totals.entries) e.key.name: e.value},
    'recent': [for (final e in recent) e.toJson()],
  };

  static EarningsState tryFromJson(final Object? j) {
    if (j is! Map) return const EarningsState();
    final totals = j['totals'];
    final recent = j['recent'];
    return EarningsState(
      started: DateTime.tryParse('${j['started']}'),
      last: DateTime.tryParse('${j['last']}'),
      totals: {
        if (totals is Map)
          for (final e in totals.entries)
            if ((EarningKind.byName(e.key), e.value) case (
              final k?,
              final num v,
            ))
              k: v.toInt(),
      },
      recent: [
        if (recent is List)
          for (final e in recent) ?EarningEntry.tryFromJson(e),
      ],
    );
  }
}

/// Folds the payments of the journal into an [EarningsState]: exploration
/// and organic data sold, commodity sales and construction payouts, vouchers,
/// mission rewards and expenses. Commodity purchases and proceeds are recorded
/// when each happens. Buying ships and modules is no cost of the session:
/// the credits are kept in the ship. Operations belong to the same session
/// even though entering and leaving them both emit `LoadGame`.
class EarningsTracker {
  /// How many payments [EarningsState.recent] keeps.
  static const keep = 30;

  EarningsState _state = const EarningsState();
  ({int marketId, Map<String, int> prices})? _depot;
  String? _fid;
  String? _mode;
  ({DateTime at, int? credits})? _load;
  ({int credits, int net})? _operation;
  String? _operationName;
  EarningsState get state => _state;

  void clear() {
    _state = const EarningsState();
    _depot = null;
    _fid = null;
    _mode = null;
    _load = null;
    _operation = null;
    _operationName = null;
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static int _i(final Object? v) => v is num ? v.toInt() : 0;

  // LoadGame.GameMode is Open/Solo/Group. The following GameModeChange
  // distinguishes a fresh login from an Operation, including back-to-back runs.
  bool _changeMode(DateTime at, int? credits, String? next) {
    final previous = _mode;
    _mode = next;
    final start = _operation;
    final name = _operationName;
    _operation = null;
    _operationName = null;
    var changed = false;
    switch ((previous, next)) {
      case (null, _) || ('MainGame', 'Operation'):
        break;
      case ('Operation', 'MainGame' || 'Operation'):
        if (start == null || credits == null) break;
        // The journal gives the new balance without a reward event. Deduct
        // the net of payments already booked during this run exactly once.
        final payout = credits - start.credits - (_state.net - start.net);
        if (payout <= 0) break;
        _record(
          EarningEntry(
            at: at,
            kind: EarningKind.operations,
            amount: payout,
            note: name,
          ),
        );
        changed = true;
      default:
        _state = EarningsState(started: at);
        changed = true;
    }
    if (next == 'Operation' && credits != null) {
      _operation = (credits: credits, net: _state.net);
    }
    return changed;
  }

  /// Takes the journal event [json] into account; returns whether the state
  /// changed. Trades with [ownCarrierMarketId] transfer credits between the
  /// commander's own accounts.
  bool apply(final Map<String, dynamic> json, {final int? ownCarrierMarketId}) {
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    var changed = false;
    if (_load case final load?) {
      _load = null;
      final mode = json['event'] == 'GameModeChange'
          ? _s(json['GameMode'])
          : null;
      changed = _changeMode(load.at, load.credits, mode);
    }
    switch (json['event']) {
      case 'Fileheader' when json['part'] == 1:
      case 'Shutdown' || 'NewCommander':
        _mode = null;
        _operation = null;
        return changed;
      case 'LoadGame':
        _depot = null;
        final fid = _s(json['FID']);
        if (fid != _fid) _mode = null;
        _fid = fid;
        final credits = json['Credits'];
        _load = (at: at, credits: credits is num ? credits.toInt() : null);
        if (_mode != null) return changed;
        _state = EarningsState(started: at);
        return true;
      case 'Missions' when _operation != null:
        if (json['Active'] case [final Map<Object?, Object?> mission]) {
          _operationName ??=
              _s(mission['LocalisedName']) ?? _s(mission['Name']);
        }
        return changed;
      case 'Undocked':
        _depot = null;
      case 'ColonisationConstructionDepot':
        if (json case {
          'MarketID': final int marketId,
          'ResourcesRequired': final List<Object?> resources,
        }) {
          _depot = (
            marketId: marketId,
            prices: {
              for (final resource in resources)
                if (resource case {
                  'Name': final String name,
                  'Payment': final num price,
                })
                  commoditySymbol(name): price.toInt(),
            },
          );
        }
        return changed;
      case 'MarketBuy' || 'MarketSell'
          when ownCarrierMarketId != null &&
              json['MarketID'] == ownCarrierMarketId:
        return changed;
    }
    final payment = _payment(at, json);
    if (payment == null || payment.amount == 0) return changed;
    _record(payment);
    return true;
  }

  void _record(EarningEntry payment) {
    final kind = payment.kind;
    final s = _state;
    _state = EarningsState(
      started: s.started ?? payment.at,
      last: payment.at,
      totals: {...s.totals, kind: (s.totals[kind] ?? 0) + payment.amount},
      recent: [payment, ...s.recent.take(keep - 1)],
    );
  }

  EarningEntry? _payment(final DateTime at, final Map<String, dynamic> j) {
    EarningEntry entry(
      final EarningKind kind,
      final int amount, {
      final String? note,
      final List<CargoItem> commodities = const [],
      final bool constructionDelivery = false,
    }) => EarningEntry(
      at: at,
      kind: kind,
      amount: amount,
      note: note,
      commodities: commodities,
      constructionDelivery: constructionDelivery,
    );

    switch (j['event']) {
      case 'SellExplorationData' || 'MultiSellExplorationData':
        return entry(EarningKind.exploration, _i(j['TotalEarnings']));
      case 'SellOrganicData':
        final data = j['BioData'];
        if (data is! List) return null;
        var sum = 0;
        for (final d in data) {
          if (d is Map) sum += _i(d['Value']) + _i(d['Bonus']);
        }
        return entry(EarningKind.exobiology, sum);
      case 'MarketBuy' || 'MarketSell':
        final items = [
          ?CargoItem.fromJournal({
            'Name': j['Type'],
            'Name_Localised': j['Type_Localised'],
            'Count': j['Count'],
          }),
        ];
        if (j['event'] == 'MarketBuy') {
          return entry(
            EarningKind.purchases,
            _i(j['TotalCost']),
            commodities: items,
          );
        }
        final kind = _i(j['AvgPricePaid']) > 0
            ? EarningKind.trade
            : EarningKind.mining;
        return entry(kind, _i(j['TotalSale']), commodities: items);
      case 'ColonisationContribution':
        final depot = _depot;
        final deliveries = j['Contributions'];
        if (depot == null ||
            depot.marketId != j['MarketID'] ||
            deliveries is! List<Object?>) {
          return null;
        }
        var total = 0;
        final items = <CargoItem>[];
        for (final delivery in deliveries) {
          if (delivery is! Map<Object?, Object?>) continue;
          final item = CargoItem.fromJournal({
            'Name': delivery['Name'],
            'Name_Localised': delivery['Name_Localised'],
            'Count': delivery['Amount'],
          });
          if (item == null || item.count <= 0) continue;
          final price = depot.prices[item.symbol];
          if (price == null) continue;
          items.add(item);
          total += item.count * price;
        }
        return entry(
          EarningKind.trade,
          total,
          commodities: items,
          constructionDelivery: true,
        );
      case 'RedeemVoucher':
        final type = _s(j['Type']);
        return entry(
          type == 'bounty' || type == 'CombatBond'
              ? EarningKind.combat
              : EarningKind.other,
          _i(j['Amount']),
        );
      case 'MissionCompleted':
        return entry(
          EarningKind.missions,
          _i(j['Reward']),
          note: _s(j['LocalisedName']) ?? _s(j['Name']),
        );
      case 'CommunityGoalReward':
        return entry(EarningKind.other, _i(j['Reward']), note: _s(j['Name']));
      case 'SearchAndRescue':
        return entry(
          EarningKind.other,
          _i(j['Reward']),
          note: _s(j['Name_Localised']),
        );
      case 'PowerplaySalary':
        return entry(EarningKind.other, _i(j['Amount']), note: _s(j['Power']));
      case 'RepairAll' || 'Repair':
        return entry(EarningKind.repairs, _i(j['Cost']));
      case 'RefuelAll' || 'RefuelPartial':
        return entry(EarningKind.fuel, _i(j['Cost']));
      case 'BuyAmmo' || 'RestockVehicle':
        return entry(EarningKind.supplies, _i(j['Cost']));
      case 'BuyDrones':
        return entry(EarningKind.supplies, _i(j['TotalCost']));
      case 'Resurrect':
        return entry(EarningKind.rebuy, _i(j['Cost']));
      case 'PayFines' || 'PayBounties' || 'PayLegacyFines':
        return entry(EarningKind.fines, _i(j['Amount']));
    }
    return null;
  }
}
