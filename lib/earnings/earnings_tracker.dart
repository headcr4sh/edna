import 'package:edna/cargo/cargo_model.dart' show CargoItem, commoditySymbol;
import 'package:edna/commander/commander.dart' show creditChange, creditEvents;
import 'package:edna/earnings/session_log.dart';
import 'package:edna/player_state/place.dart' show Place;
import 'package:edna/player_state/state_table.dart';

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
  fines('Fines & bounties paid', cost: true),

  /// Only in the history: what is bought is still there. What was sold counts
  /// as negative costs.
  assets('Ships, equipment & services', cost: true);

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
    this.system,
    this.station,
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

  /// Where the commander was, as far as the journal told.
  final String? system;
  final String? station;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'kind': kind.name,
    'amount': amount,
    'note': ?note,
    if (commodities.isNotEmpty)
      'commodities': [for (final item in commodities) item.toJson()],
    if (constructionDelivery) 'constructionDelivery': true,
    'system': ?system,
    'station': ?station,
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
      system: j['system'] is String ? j['system'] as String : null,
      station: j['station'] is String ? j['station'] as String : null,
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
///
/// [takeHistory] tells what is new for the history of all sessions.
class EarningsTracker {
  /// How many payments [EarningsState.recent] keeps.
  static const keep = 30;

  static const tables = [
    StateTable(
      'commander_earnings',
      {
        'started': 'started TEXT',
        'last': 'last TEXT',
        'count': 'payments INTEGER',
        'number': 'transactions INTEGER',
        'logged': 'logged BOOLEAN',
        'paused': 'paused BOOLEAN',
        'mode': 'mode TEXT',
        'load.at': 'load_at TEXT',
        'load.credits': 'load_credits INTEGER',
        'load.mode': 'load_mode TEXT',
        'load.group': 'load_group TEXT',
        'operation.credits': 'operation_credits INTEGER',
        'operation.net': 'operation_net INTEGER',
        'operation.name': 'operation_name TEXT',
        'depot.market': 'depot_market INTEGER',
      },
      children: [
        StateTable(
          'commander_earning',
          {'#': 'kind TEXT', '': 'amount INTEGER'},
          at: 'totals',
          index: 'position',
        ),
        StateTable(
          'commander_depot_price',
          {'#': 'symbol TEXT', '': 'price INTEGER'},
          at: 'depot.prices',
          index: 'position',
        ),
        StateTable(
          'commander_payment',
          {
            'at': 'at TEXT',
            'kind': 'kind TEXT',
            'amount': 'amount INTEGER',
            'note': 'note TEXT',
            'constructionDelivery': 'construction BOOLEAN',
            'system': 'system TEXT',
            'station': 'station TEXT',
          },
          at: 'recent',
          index: 'number',
          keyed: true,
          children: [
            StateTable(
              'commander_payment_item',
              {
                'symbol': 'symbol TEXT',
                'name': 'name TEXT',
                'count': 'count INTEGER',
              },
              at: 'commodities',
              index: 'position',
            ),
          ],
        ),
      ],
    ),
  ];

  static const events = {
    ...creditEvents,
    'ColonisationConstructionDepot',
    'ColonisationContribution',
    'Commander',
    'GameModeChange',
    'LoadGame',
    'Missions',
    'NewCommander',
    'Shutdown',
    'Undocked',
  };

  EarningsState _state = const EarningsState();
  ({int marketId, Map<String, int> prices})? _depot;
  String? _mode;
  ({DateTime at, int? credits, String? mode, String? group})? _load;
  ({int credits, int net, String? name})? _operation;

  /// The payments of the session so far.
  int _count = 0;

  /// Those in the history: also what the state leaves out.
  int _number = 0;

  /// Whether the history has the session: not if its beginning is missing.
  bool _logged = false;

  /// Whether the player is not in the game: nothing which is told then
  /// makes the session longer.
  bool _paused = false;

  /// How long the session went on, if the history was not told yet.
  DateTime? _reached;
  final List<(String, List<Object?>)> _history = [];

  EarningsState get state => _state;

  void clear() {
    restore(null);
    _history.clear();
  }

  Map<String, Object?> toJson() => {
    ..._state.toJson(),
    'count': _count,
    'number': _number,
    'logged': _logged,
    'paused': _paused,
    'mode': ?_mode,
    if (_load case final load?)
      'load': {
        'at': load.at.toIso8601String(),
        'credits': ?load.credits,
        'mode': ?load.mode,
        'group': ?load.group,
      },
    if (_operation case final run?)
      'operation': {'credits': run.credits, 'net': run.net, 'name': ?run.name},
    'depot': {
      'market': ?_depot?.marketId,
      'prices': _depot?.prices ?? const <String, int>{},
    },
    // By number: a new one leaves the rows of the others alone.
    'recent': {
      for (final (i, payment) in _state.recent.indexed)
        '${_count - i}': {
          ...payment.toJson(),
          'commodities': [
            for (final item in payment.commodities) item.toJson(),
          ],
        },
    },
  };

  void restore(final Object? json) {
    final j = json is Map ? json : const <Object?, Object?>{};
    final recent = j['recent'];
    _state = EarningsState.tryFromJson({
      ...j,
      'recent': [
        if (recent is Map)
          for (final number
              in recent.keys.map((n) => int.parse('$n')).toList()
                ..sort((a, b) => b.compareTo(a)))
            recent['$number'],
      ],
    });
    _count = _i(j['count']);
    _number = _i(j['number']);
    _logged = j['logged'] == true;
    _paused = j['paused'] == true;
    _mode = _s(j['mode']);
    _load = switch (j['load']) {
      {'at': final String at} && final Map<Object?, Object?> load => (
        at: DateTime.parse(at),
        credits: load['credits'] as int?,
        mode: _s(load['mode']),
        group: _s(load['group']),
      ),
      _ => null,
    };
    _operation = switch (j['operation']) {
      {'credits': final int credits, 'net': final int net} &&
          final Map<Object?, Object?> run =>
        (credits: credits, net: net, name: _s(run['name'])),
      _ => null,
    };
    _depot = switch (j['depot']) {
      {'market': final int market, 'prices': final Map<Object?, Object?> p} => (
        marketId: market,
        prices: p.cast(),
      ),
      _ => null,
    };
    _reached = null;
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static int _i(final Object? v) => v is num ? v.toInt() : 0;

  /// The commander plays in a new log of the game, or again after another
  /// one did: nothing is carried on from before. The game writes an end of the
  /// session before, unless it crashed or was killed.
  void logIn() {
    if (_logged && !_paused) {
      _tellReached();
      _history.add(SessionLog.interrupted(_state.started!));
    }
    logOut();
  }

  /// The commander went to the main menu, and another one plays.
  void logOut() {
    _paused = true;
    _mode = null;
    _operation = null;
    _load = null;
  }

  /// The player did something at [at].
  void reached(final DateTime at) {
    if (_logged && !_paused) _reached = at;
  }

  /// The statements for the history since the last call, see [SessionLog].
  List<(String, List<Object?>)> takeHistory() {
    _tellReached();
    final history = List.of(_history);
    _history.clear();
    return history;
  }

  void _tellReached() {
    if (_reached case final at?) {
      _history.add(SessionLog.reached(_state.started!, at));
    }
    _reached = null;
  }

  void _begin(final DateTime at, {int? credits, String? mode, String? group}) {
    _tellReached();
    _state = EarningsState(started: at);
    _count = _number = 0;
    _logged = true;
    _paused = false;
    _history.addAll(
      SessionLog.begin(at, mode: mode, group: group, credits: credits),
    );
  }

  // LoadGame.GameMode is Open/Solo/Group. The following GameModeChange
  // distinguishes a fresh login from an Operation, including back-to-back runs.
  bool _changeMode(
    final ({DateTime at, int? credits, String? mode, String? group}) load,
    final String? next,
  ) {
    final (:at, :credits, :mode, :group) = load;
    final previous = _mode;
    _mode = next;
    final start = _operation;
    _operation = null;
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
            note: start.name,
          ),
        );
        changed = true;
      default:
        _begin(at, credits: credits, mode: mode, group: group);
        changed = true;
    }
    _paused = false;
    if (next == 'Operation' && credits != null) {
      _operation = (credits: credits, net: _state.net, name: null);
    }
    return changed;
  }

  /// Takes the journal event [json] into account; returns whether the state
  /// changed. Trades with [ownCarrierMarketId] transfer credits between the
  /// commander's own accounts; [place] is where the commander is.
  bool apply(
    final Map<String, dynamic> json, {
    final int? ownCarrierMarketId,
    final Place? place,
  }) {
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    var changed = false;
    if (_load case final load?) {
      _load = null;
      final mode = json['event'] == 'GameModeChange'
          ? _s(json['GameMode'])
          : null;
      changed = _changeMode(load, mode);
    }
    switch (json['event']) {
      case 'Shutdown':
        reached(at);
        _paused = true;
        _mode = null;
        _operation = null;
        return changed;
      case 'NewCommander':
        _paused = true;
        _mode = null;
        _operation = null;
        return changed;
      case 'Commander':
        _paused = true;
        return changed;
      case 'LoadGame':
        _depot = null;
        final credits = json['Credits'];
        final load = (
          at: at,
          credits: credits is num ? credits.toInt() : null,
          mode: _s(json['GameMode']),
          group: _s(json['Group']),
        );
        _load = load;
        if (_mode != null) return changed;
        _begin(at, credits: load.credits, mode: load.mode, group: load.group);
        return true;
      case 'Missions':
        if ((_operation, json['Active']) case (
          (:final credits, :final net, name: null),
          [final Map<Object?, Object?> mission],
        )) {
          _operation = (
            credits: credits,
            net: net,
            name: _s(mission['LocalisedName']) ?? _s(mission['Name']),
          );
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
    final payment = _payment(at, json, place);
    if (payment == null || payment.amount == 0) return changed;
    if (payment.kind == EarningKind.assets) {
      _log(payment, _s(json['event']), place);
      return changed;
    }
    _record(payment, _s(json['event']), place);
    return true;
  }

  void _log(
    final EarningEntry payment,
    final String? event,
    final Place? place,
  ) {
    if (!_logged) return;
    _history.addAll(
      SessionLog.payment(_state.started!, ++_number, payment, event, place),
    );
  }

  void _record(
    final EarningEntry payment, [
    final String? event,
    final Place? place,
  ]) {
    final kind = payment.kind;
    final s = _state;
    _count++;
    _state = EarningsState(
      started: s.started ?? payment.at,
      last: payment.at,
      totals: {...s.totals, kind: (s.totals[kind] ?? 0) + payment.amount},
      recent: [payment, ...s.recent.take(keep - 1)],
    );
    _log(payment, event, place);
  }

  EarningEntry? _payment(
    final DateTime at,
    final Map<String, dynamic> j,
    final Place? place,
  ) {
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
      system: place?.system,
      station: place?.station,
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
      default:
        final change = creditChange(j);
        if (change == null) return null;
        return entry(
          EarningKind.assets,
          -change,
          note:
              _s(j['BuyItem_Localised']) ??
              _s(j['SellItem_Localised']) ??
              _s(j['ShipType_Localised']) ??
              _s(j['Name_Localised']),
        );
    }
  }
}
