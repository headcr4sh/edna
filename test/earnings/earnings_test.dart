import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/earnings/earnings_view.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  final String name,
  final int minute, [
  final Map<String, dynamic>? fields,
]) => {
  'timestamp': DateTime.utc(2026, 12, 8, 10, minute).toIso8601String(),
  'event': name,
  ...?fields,
};

/// A session of an hour: exploration, organics, trade with profit and loss,
/// mined goods, vouchers, a mission and some costs.
EarningsTracker played() {
  final t = EarningsTracker();
  for (final e in [
    ev('LoadGame', 0),
    ev('MultiSellExplorationData', 5, {
      'Discovered': [
        {'SystemName': 'Sol', 'NumBodies': 3},
      ],
      'BaseValue': 900000,
      'Bonus': 100000,
      'TotalEarnings': 1000000,
    }),
    ev('SellOrganicData', 10, {
      'BioData': [
        {'Genus': 'Bacterium', 'Value': 500000, 'Bonus': 0},
        {'Genus': 'Tussock', 'Value': 200000, 'Bonus': 50000},
      ],
    }),
    ev('MarketBuy', 18, {'Type': 'gold', 'Count': 10, 'TotalCost': 90000}),
    ev('MarketBuy', 19, {'Type': 'grain', 'Count': 10, 'TotalCost': 1500}),
    ev('MarketSell', 20, {
      'Type': 'gold',
      'Type_Localised': 'Gold',
      'Count': 10,
      'SellPrice': 12000,
      'TotalSale': 120000,
      'AvgPricePaid': 9000,
    }),
    ev('MarketSell', 25, {
      'Type': 'grain',
      'Count': 10,
      'SellPrice': 100,
      'TotalSale': 1000,
      'AvgPricePaid': 150,
    }),
    ev('MarketSell', 30, {
      'Type': 'painite',
      'Type_Localised': 'Painite',
      'Count': 2,
      'SellPrice': 300000,
      'TotalSale': 600000,
      'AvgPricePaid': 0,
    }),
    ev('RedeemVoucher', 35, {'Type': 'bounty', 'Amount': 40000}),
    ev('RedeemVoucher', 36, {'Type': 'CombatBond', 'Amount': 10000}),
    ev('RedeemVoucher', 37, {'Type': 'codex', 'Amount': 5000}),
    ev('MissionCompleted', 40, {
      'Name': 'Mission_Courier_name',
      'LocalisedName': 'Courier to Sol',
      'Reward': 75000,
    }),
    ev('RepairAll', 45, {'Cost': 3000}),
    ev('RefuelAll', 46, {'Cost': 500, 'Amount': 8.0}),
    ev('BuyDrones', 47, {'Count': 4, 'TotalCost': 404}),
    ev('BuyAmmo', 48, {'Cost': 96}),
    ev('PayFines', 50, {'Amount': 400}),
    // Not a cost of the session: the credits are kept in the ship.
    ev('ModuleBuy', 55, {'BuyPrice': 1000000}),
    ev('Resurrect', 60, {'Option': 'rebuy', 'Cost': 20000, 'Bankrupt': false}),
  ]) {
    t.apply(e);
  }
  return t;
}

void main() {
  tearDown(() => TrLocale.language = null);

  Widget host(final Widget view) => MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: view)),
  );

  test('payments are folded by kind', () {
    final s = played().state;
    expect(s.totals[EarningKind.exploration], 1000000);
    expect(s.totals[EarningKind.exobiology], 750000);
    expect(s.totals[EarningKind.trade], 120000 + 1000);
    expect(s.totals[EarningKind.purchases], 90000 + 1500);
    expect(s.totals[EarningKind.mining], 600000);
    expect(s.totals[EarningKind.combat], 50000);
    expect(s.totals[EarningKind.other], 5000);
    expect(s.totals[EarningKind.missions], 75000);
    expect(s.totals[EarningKind.repairs], 3000);
    expect(s.totals[EarningKind.fuel], 500);
    expect(s.totals[EarningKind.supplies], 500);
    expect(s.totals[EarningKind.fines], 400);
    expect(s.totals[EarningKind.rebuy], 20000);
    expect(s.costs, 90000 + 1500 + 3000 + 500 + 500 + 400 + 20000);
    expect(s.net, s.income - s.costs);
    expect(s.span, const Duration(hours: 1));
    expect(s.perHour(s.net), s.net.toDouble());
    expect(s.recent.first.kind, EarningKind.rebuy);
    expect(
      s.recent.firstWhere((e) => e.kind == EarningKind.missions).note,
      'Courier to Sol',
    );
    final mined = s.recent.firstWhere((e) => e.kind == EarningKind.mining);
    expect(mined.commodities.single.symbol, 'painite');
    expect(mined.commodities.single.count, 2);
  });

  test(
    'a carrier purchase and construction delivery are booked separately',
    () {
      final tracker = EarningsTracker()..apply(ev('LoadGame', 0));
      tracker.apply(
        ev('MarketBuy', 1, {
          'MarketID': 3704616192,
          'Type': 'titanium',
          'Count': 1302,
          'TotalCost': 5788692,
        }),
      );
      expect(tracker.state.costs, 5788692);
      expect(tracker.state.net, -5788692);

      tracker.apply(
        ev('ColonisationConstructionDepot', 2, {
          'MarketID': 3963598082,
          'ResourcesRequired': [
            {'Name': r'$titanium_name;', 'Payment': 5360},
          ],
        }),
      );
      Map<String, dynamic> deliver(final int marketId) =>
          ev('ColonisationContribution', 3, {
            'MarketID': marketId,
            'Contributions': [
              {'Name': r'$Titanium_name;', 'Amount': 1302},
            ],
          });

      expect(tracker.apply(deliver(1)), isFalse);
      expect(tracker.apply(deliver(3963598082)), isTrue);
      expect(tracker.state.totals[EarningKind.trade], 6978720);
      expect(tracker.state.net, 1190028);

      tracker.apply(ev('Undocked', 4));
      expect(tracker.apply(deliver(3963598082)), isFalse);
    },
  );

  test('a new game session starts a new tally', () {
    final t = played();
    expect(t.apply(ev('LoadGame', 59)), isTrue);
    expect(t.state.isEmpty, isTrue);
    expect(t.state.started, DateTime.utc(2026, 12, 8, 10, 59));
  });

  void load(
    EarningsTracker tracker,
    int minute,
    String mode,
    int? credits, {
    String fid = 'F1',
    String? name,
  }) {
    tracker.apply(
      ev('LoadGame', minute, {
        'FID': fid,
        'GameMode': 'Group',
        'Credits': ?credits,
      }),
    );
    tracker.apply(ev('GameModeChange', minute, {'GameMode': mode}));
    if (name != null) {
      tracker.apply(
        ev('Missions', minute, {
          'Active': [
            {'Name': name},
          ],
        }),
      );
    }
  }

  testWidgets('Operations keep the session and settle the previous run once', (
    tester,
  ) async {
    final tracker = EarningsTracker();
    load(tracker, 0, 'MainGame', 1000);
    tracker.apply(ev('RedeemVoucher', 1, {'Type': 'bounty', 'Amount': 200}));
    load(tracker, 2, 'Operation', 1200, name: 'Biohazard Takedown');
    tracker.apply(ev('NpcCrewPaidWage', 3, {'Amount': 294400}));
    load(tracker, 4, 'Operation', 3681200, name: 'Found Adrift');
    expect(tracker.state.recent.first.note, 'Biohazard Takedown');
    load(tracker, 5, 'MainGame', 3681200); // Aborted.
    load(tracker, 6, 'Operation', 3681200, name: 'Found Adrift');
    tracker.apply(ev('Bounty', 7, {'TotalReward': 148450}));
    load(tracker, 8, 'MainGame', 7385120);
    final state = EarningsState.tryFromJson(tracker.state.toJson());
    expect(state.started, DateTime.utc(2026, 12, 8, 10));
    expect(state.totals[EarningKind.operations], 7383920);
    expect(state.recent.map((p) => p.amount), [3703920, 3680000, 200]);
    await tester.pumpWidget(host(EarningsView(earnings: state)));
    expect(find.byKey(const ValueKey('earnings-operations')), findsOneWidget);
    expect(find.text('Operations · Found Adrift'), findsOneWidget);
    expect(find.text('Operations · Biohazard Takedown'), findsOneWidget);
    load(tracker, 9, 'MainGame', 7385120);
    expect(tracker.state.isEmpty, isTrue);
  });

  test(
    'only the unaccounted part of the balance change is an operation payout',
    () {
      final tracker = EarningsTracker();
      load(tracker, 0, 'Operation', 1000);
      tracker.apply(ev('RedeemVoucher', 1, {'Type': 'bounty', 'Amount': 200}));
      tracker.apply(ev('RepairAll', 2, {'Cost': 50}));
      load(tracker, 3, 'Operation', 1450);
      expect(tracker.state.totals[EarningKind.operations], 300);
      expect(tracker.state.net, 450);
      tracker.apply(ev('MissionCompleted', 4, {'Reward': 100}));
      load(tracker, 5, 'MainGame', 1550);
      expect(tracker.state.totals[EarningKind.operations], 300);
      expect(tracker.state.net, 550);
    },
  );

  test(
    'missing balances, commander switches and new logs cannot create payouts',
    () {
      final tracker = EarningsTracker();
      load(tracker, 0, 'Operation', null);
      load(tracker, 1, 'Operation', 1000);
      load(tracker, 2, 'MainGame', null);
      expect(tracker.state.isEmpty, isTrue);
      load(tracker, 3, 'Operation', 1000);
      load(tracker, 4, 'MainGame', 2000, fid: 'F2');
      expect(tracker.state.isEmpty, isTrue);
      load(tracker, 5, 'Operation', 2000, fid: 'F2');
      tracker.apply(ev('Fileheader', 6, {'part': 1}));
      load(tracker, 7, 'MainGame', 3000, fid: 'F2');
      expect(tracker.state.isEmpty, isTrue);
    },
  );

  test('no rate before five minutes, and only so many payments', () {
    final t = EarningsTracker()..apply(ev('LoadGame', 0));
    for (var i = 0; i < EarningsTracker.keep + 5; i++) {
      t.apply(ev('RedeemVoucher', 1, {'Type': 'bounty', 'Amount': 1}));
    }
    expect(t.state.perHour(100), isNull);
    expect(t.state.recent.length, EarningsTracker.keep);
    expect(t.state.totals[EarningKind.combat], EarningsTracker.keep + 5);
    // Nothing paid, nothing changed.
    expect(t.apply(ev('MissionCompleted', 2, {'Reward': 0})), isFalse);
    expect(t.apply(ev('Docked', 2)), isFalse);
  });

  test('the state survives a round trip to the clients', () {
    final state = played().state;
    expect(EarningsState.tryFromJson(state.toJson()).toJson(), state.toJson());
    expect(EarningsState.tryFromJson('nonsense').isEmpty, isTrue);
    final storage = SessionStorage();
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      sections: {'earnings': state.toJson()},
    );
    StateSections.instance.applyAll(
      GameStateMessage.tryDecode(message.encode())!.sections,
    );
    expect(storage.earnings.net, state.net);
    StateSections.instance.applyAll(null);
    expect(storage.earnings.isEmpty, isTrue);
  });

  testWidgets('the panels show totals, rates and the latest payments', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(EarningsView(earnings: played().state)));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('earnings-net')), findsOneWidget);
    expect(find.byKey(const ValueKey('earnings-rate')), findsOneWidget);
    expect(find.byKey(const ValueKey('earnings-exploration')), findsOneWidget);
    expect(find.byKey(const ValueKey('earnings-risk')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('earnings-rebuy')),
      200,
    );
    expect(find.text('Commodity purchases'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('earnings-recent')),
      200,
    );
    expect(find.textContaining('Courier to Sol'), findsOneWidget);
  });

  testWidgets('recent commodity payments use catalogue names and bare counts', (
    tester,
  ) async {
    TrLocale.language = 'en';
    final tracker = EarningsTracker()
      ..apply(
        ev('MarketBuy', 1, {
          'Type': 'aluminium',
          'Count': 1033,
          'TotalCost': 2623820,
        }),
      )
      ..apply(
        ev('MarketSell', 2, {
          'Type': 'steel',
          'Count': 20,
          'AvgPricePaid': 250,
          'TotalSale': 6000,
        }),
      )
      ..apply(
        ev('ColonisationConstructionDepot', 3, {
          'MarketID': 1,
          'ResourcesRequired': [
            {'Name': r'$titanium_name;', 'Payment': 5360},
            {'Name': r'$liquidoxygen_name;', 'Payment': 1500},
            {'Name': r'$insulatingmembrane_name;', 'Payment': 12000},
          ],
        }),
      )
      ..apply(
        ev('ColonisationContribution', 4, {
          'MarketID': 1,
          'Contributions': [
            {'Name': r'$Titanium_name;', 'Amount': 75},
            {
              'Name': r'$LiquidOxygen_name;',
              'Name_Localised': 'Liquid oxygen',
              'Amount': 194,
            },
            {
              'Name': r'$InsulatingMembrane_name;',
              'Name_Localised': 'Insulating Membrane',
              'Amount': 122,
            },
          ],
        }),
      );
    final earnings = EarningsState.tryFromJson(tracker.state.toJson());
    await tester.pumpWidget(host(EarningsView(earnings: earnings)));

    expect(find.text('Bought · 1,033 Aluminium'), findsOneWidget);
    expect(find.text('Sold · 20 Steel'), findsOneWidget);
    expect(
      find.text(
        'Contributed · 75 Titanium, 194 Liquid Oxygen, 122 Insulating Membrane',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the expenses are part of the session, largest first', (
    tester,
  ) async {
    await tester.pumpWidget(host(EarningsView(earnings: played().state)));
    Finder row(EarningKind kind) => find.descendant(
      of: find.byKey(const ValueKey('earnings-summary')),
      matching: find.byKey(ValueKey('earnings-${kind.name}')),
    );
    double y(EarningKind kind) => tester.getTopLeft(row(kind)).dy;
    for (final kind in EarningKind.values.where((k) => k.cost)) {
      expect(row(kind), findsOneWidget, reason: 'a slice for ${kind.name}');
    }
    expect(y(EarningKind.rebuy), lessThan(y(EarningKind.repairs)));
    // 20,000 of 115,900.
    expect(
      find.descendant(of: row(EarningKind.rebuy), matching: find.text('17%')),
      findsOneWidget,
    );

    final earned = EarningsTracker()
      ..apply(ev('RedeemVoucher', 1, {'Type': 'bounty', 'Amount': 1}));
    await tester.pumpWidget(host(EarningsView(earnings: earned.state)));
    expect(find.byKey(const ValueKey('earnings-costs')), findsNothing);
  });

  testWidgets('an empty session says how to fill it', (tester) async {
    await tester.pumpWidget(
      host(const EarningsView(earnings: EarningsState())),
    );
    expect(find.byKey(const ValueKey('earnings-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('earnings-summary')), findsNothing);
    expect(find.text('THIS SESSION'), findsOneWidget);
    await tester.pumpWidget(
      host(const EarningsView(earnings: EarningsState(), ended: true)),
    );
    expect(find.text('LAST SESSION'), findsOneWidget);
    expect(find.text('Nothing earned in the last session.'), findsOneWidget);
  });

  testWidgets('unsold data worth more than the rebuy is warned of', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const EarningsView(
          earnings: EarningsState(),
          unsoldExploration: 5000000,
          rebuy: 1000000,
        ),
      ),
    );
    expect(find.byKey(const ValueKey('earnings-risk')), findsOneWidget);
    await tester.pumpWidget(
      host(
        const EarningsView(
          earnings: EarningsState(),
          unsoldExploration: 500000,
          rebuy: 1000000,
        ),
      ),
    );
    expect(find.byKey(const ValueKey('earnings-risk')), findsNothing);
  });

  testWidgets('the panels speak German', (tester) async {
    TrLocale.language = 'de';
    await tester.pumpWidget(host(EarningsView(earnings: played().state)));
    expect(find.text('DIESE SITZUNG'), findsOneWidget);
    expect(find.text('Erkundungsdaten'), findsWidgets);
    // Further down the page.
    await tester.scrollUntilVisible(find.text('AUSGABEN'), 200);
    expect(find.text('AUSGABEN'), findsOneWidget);
  });
}
