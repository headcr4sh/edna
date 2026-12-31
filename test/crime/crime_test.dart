import 'dart:convert';

import 'package:edna/crime/crime_tracker.dart';
import 'package:edna/crime/crime_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  final String event, [
  final Map<String, Object?> f = const {},
]) => {'timestamp': '2026-12-08T12:00:00Z', 'event': event, ...f};

void main() {
  test('vouchers are earned per faction and redeemed in part', () {
    final t = CrimeTracker()
      ..apply(
        ev('Bounty', {
          'Rewards': [
            {'Faction': 'Alpha', 'Reward': 1000},
            {'Faction': 'Beta', 'Reward': 500},
          ],
          'TotalReward': 1500,
        }),
      )
      ..apply(ev('Bounty', {'Faction': r'$faction_Federation;', 'Reward': 200}))
      ..apply(
        ev('FactionKillBond', {'AwardingFaction': 'Gamma', 'Reward': 3000}),
      )
      ..apply(
        ev('CapShipBond', {
          'AwardingFaction': r'$faction_Empire;',
          'AwardingFaction_Localised': 'Empire',
          'Reward': 7000,
        }),
      );
    expect(t.sheet.bountyVouchers, {
      'Alpha': 1000,
      'Beta': 500,
      'Federation': 200,
    });
    expect(t.sheet.combatBonds, {'Gamma': 3000, 'Empire': 7000});

    // Partly at one station, the rest elsewhere.
    t.apply(
      ev('RedeemVoucher', {
        'Type': 'bounty',
        'Amount': 400,
        'Factions': [
          {'Faction': 'Alpha', 'Amount': 400},
        ],
      }),
    );
    expect(t.sheet.bountyVouchers['Alpha'], 600);
    t.apply(
      ev('RedeemVoucher', {'Type': 'bounty', 'Faction': 'Beta', 'Amount': 500}),
    );
    expect(t.sheet.bountyVouchers.containsKey('Beta'), isFalse);
    t.apply(ev('RedeemVoucher', {'Type': 'CombatBond', 'Amount': 10000}));
    expect(t.sheet.combatBonds, isEmpty);
    expect(t.sheet.totalVouchers, 800);
  });

  test('a broker keeps a share, but takes the whole voucher', () {
    final t = CrimeTracker()
      ..apply(ev('Bounty', {'Faction': 'Alpha', 'Reward': 1000}))
      ..apply(ev('Bounty', {'Faction': 'Beta', 'Reward': 100}))
      ..apply(
        ev('RedeemVoucher', {
          'Type': 'bounty',
          'Amount': 750,
          'Factions': [
            {'Faction': 'Alpha', 'Amount': 750},
          ],
          'BrokerPercentage': 25.0,
        }),
      );
    expect(t.sheet.bountyVouchers, {'Beta': 100});
  });

  test('says since when it counts, unless the journals tell all', () {
    final first = DateTime.utc(2026, 12, 1);
    final t = CrimeTracker()..apply(ev('Died'));
    expect(t.sheetSince(first).since, first);
    expect(CrimeSheet.tryFromJson(t.sheetSince(first).toJson())!.since, first);
    t.apply(ev('NewCommander'));
    expect(t.sheetSince(first).since, isNull);
  });

  test('death loses the vouchers, not the fines', () {
    final t = CrimeTracker()
      ..apply(ev('Bounty', {'Faction': 'Alpha', 'Reward': 1000}))
      ..apply(
        ev('FactionKillBond', {'AwardingFaction': 'Gamma', 'Reward': 3000}),
      )
      ..apply(
        ev('CommitCrime', {
          'CrimeType': 'assault',
          'Faction': 'Police',
          'Fine': 400,
        }),
      );
    expect(t.apply(ev('Died')), isTrue);
    expect(t.sheet.bountyVouchers, isEmpty);
    expect(t.sheet.combatBonds, isEmpty);
    expect(t.sheet.fines, {'Police': 400});
  });

  test('crimes add fines and bounties; paying settles them', () {
    final t = CrimeTracker()
      ..apply(
        ev('CommitCrime', {
          'CrimeType': 'assault',
          'Faction': 'A',
          'Fine': 400,
        }),
      )
      ..apply(
        ev('CommitCrime', {
          'CrimeType': 'murder',
          'Faction': 'A',
          'Bounty': 5000,
          'Victim': 'Bob',
        }),
      )
      ..apply(
        ev('CommitCrime', {
          'CrimeType': 'assault',
          'Faction': 'B',
          'Fine': 100,
        }),
      );
    expect(t.sheet.fines, {'A': 400, 'B': 100});
    expect(t.sheet.bountiesOnYou, {'A': 5000});
    expect(t.sheet.crimes.map((c) => c.type), ['assault', 'murder', 'assault']);
    t.apply(ev('PayFines', {'Amount': 400, 'Faction': 'A', 'AllFines': false}));
    expect(t.sheet.fines, {'B': 100});
    t.apply(ev('PayBounties', {'Amount': 5000, 'Faction': 'A'}));
    expect(t.sheet.bountiesOnYou, isEmpty);
    t.apply(ev('PayFines', {'Amount': 100, 'AllFines': true}));
    expect(t.sheet.fines, isEmpty);

    final back = CrimeSheet.tryFromJson(
      jsonDecode(jsonEncode(t.sheet.toJson())),
    )!;
    expect(back.crimes.length, 3);
    expect(back.crimes[1].victim, 'Bob');
  });

  testWidgets('the page lists vouchers and debts with totals', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CrimeView(
              sheet: CrimeSheet(
                bountyVouchers: {'Alpha': 1000, 'Beta': 500},
                fines: {'Police': 400},
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('1,500 CR'), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Police'), findsOneWidget);
    expect(find.text('No unredeemed combat bonds.'), findsOneWidget);
    expect(find.text('Nobody has a bounty on you.'), findsOneWidget);

    // Nothing to tell: a single panel says so.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CrimeView(sheet: CrimeSheet())),
      ),
    );
    expect(find.byKey(const ValueKey('crime-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('vouchers')), findsNothing);
    expect(find.byKey(const ValueKey('counted-since')), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CrimeView(sheet: CrimeSheet(since: DateTime.utc(2026, 12, 8))),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('counted-since')), findsOneWidget);
  });
}
