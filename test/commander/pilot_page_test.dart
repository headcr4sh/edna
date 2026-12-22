import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/commander/commander.dart';
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/earnings/earnings_tracker.dart' show EarningsState;
import 'package:edna/earnings/earnings_view.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/pilot_information_page.dart';
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _cmdr = Commander(
  name: 'Jameson',
  fid: 'F1',
  gameMode: 'Group',
  group: 'Mobius',
  credits: 1234567,
  loan: 0,
  wealth: 52000000,
  ship: CommanderShip(
    type: 'PantherMkII',
    name: 'Lucky',
    ident: 'HE-17C',
    fuelLevel: 12.5,
    fuelCapacity: 16,
  ),
  ranks: {
    RankKind.combat: CommanderRank(
      kind: RankKind.combat,
      rank: 3,
      progress: 54,
    ),
    RankKind.trade: CommanderRank(kind: RankKind.trade, rank: 13),
    RankKind.exobiologist: CommanderRank(
      kind: RankKind.exobiologist,
      rank: 1,
      progress: 81,
    ),
    RankKind.federation: CommanderRank(
      kind: RankKind.federation,
      rank: 7,
      progress: 87,
    ),
  },
  reputation: {Superpower.federation: 96.5, Superpower.alliance: -40},
  powerplay: PowerplayPledge(
    power: 'Aisling Duval',
    rank: 3,
    merits: 120,
    timePledged: Duration(days: 2, hours: 3),
  ),
  squadron: Squadron(name: 'Mobius Guard', rank: 2, rankName: 'Officer'),
  engineers: [
    EngineerStanding(
      name: 'Felicity Farseer',
      stage: EngineerStage.unlocked,
      rank: 3,
      rankProgress: 40,
    ),
    EngineerStanding(name: 'Tiana Fortune', stage: EngineerStage.invited),
  ],
);

const _stats = <String, dynamic>{
  'timestamp': '2026-02-12T09:39:20Z',
  'event': 'Statistics',
  'Bank_Account': {'Current_Wealth': 52000000},
  'Combat': {'Bounties_Claimed': 12, 'Bounty_Hunting_Profit': 3400000},
  'Exploration': {'Time_Played': 90061, 'Systems_Visited': 80},
  'Passengers': {'Passengers_Missions_Transport_Bulk_Delivered': 8},
};

Future<void> _pump(
  final WidgetTester tester, {
  final Commander? commander,
  final Map<String, dynamic>? statistics,
  final Widget? earnings,
  final String? frontierSquadron,
  final CommanderDirectory? directory,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: EdnaTheme.darkTheme,
      home: Scaffold(
        body: PilotDossierView(
          commander: commander,
          statistics: statistics,
          earnings: earnings,
          frontierSquadron: frontierSquadron,
          directory: directory,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => TrLocale.language = 'en');
  tearDown(() => TrLocale.language = null);

  testWidgets('the dossier shows who the commander is and where they stand', (
    tester,
  ) async {
    await _pump(tester, commander: _cmdr, statistics: _stats);

    expect(find.text('JAMESON'), findsOneWidget);
    expect(find.text('1,234,567 CR'), findsOneWidget);
    expect(find.text('Private group Mobius'), findsOneWidget);
    expect(find.byKey(const ValueKey('cmdr-loan')), findsNothing);

    // Pilot and naval ranks and their progress.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rank-combat')),
        matching: find.text('Competent'),
      ),
      findsOneWidget,
    );
    expect(find.text('54%'), findsOneWidget);
    expect(find.text('Elite V'), findsOneWidget);
    expect(find.text('Mostly Directionless'), findsOneWidget);
    expect(find.text('Ensign'), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-cqc')), findsNothing);

    // Reputation with the superpowers.
    expect(find.text('Allied'), findsOneWidget);
    expect(find.text('Unfriendly'), findsOneWidget);
    expect(find.text('+96.5%'), findsOneWidget);

    expect(find.text('Aisling Duval'), findsOneWidget);
    expect(find.text('2d 3h 0m'), findsOneWidget);
    expect(find.text('Mobius Guard'), findsOneWidget);
    expect(find.text('Officer'), findsOneWidget);
    expect(find.text('PASSENGERS'), findsOneWidget);
    expect(find.byKey(const ValueKey('passengers-Transport')), findsOneWidget);

    // Engineers: a summary which opens to the list.
    expect(find.text('1 unlocked, 1 invited, 2 known'), findsOneWidget);
    expect(find.text('Felicity Farseer'), findsNothing);
    await tester.tap(find.text('1 unlocked, 1 invited, 2 known'));
    await tester.pumpAndSettle();
    expect(find.text('Felicity Farseer'), findsOneWidget);
    expect(find.text('Unlocked, grade 3'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);

    // Statistics, grouped and readable.
    expect(find.text('Bank account'), findsOneWidget);
    await tester.tap(find.text('Exploration').last);
    await tester.pumpAndSettle();
    expect(find.text('Time played'), findsOneWidget);
    expect(find.text('1d 1h 1m'), findsOneWidget);
    await tester.tap(find.text('Combat').last);
    await tester.pumpAndSettle();
    expect(find.text('3,400,000 CR'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the heading keeps credits, loan and mode in view', (
    tester,
  ) async {
    for (final width in [360.0, 620.0, 900.0]) {
      await _pump(
        tester,
        commander: const Commander(
          name: 'A Commander With A Rather Long Name',
          credits: 123456789012,
          loan: 5000000,
          wealth: 200000000000,
          gameMode: 'Group',
          group: 'A Private Group With A Long Name',
          ship: CommanderShip(type: 'PantherMkII', name: 'Lucky'),
        ),
      );
      tester.view.physicalSize = Size(width, 1200);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$width');
      for (final key in ['cmdr-credits', 'cmdr-loan', 'cmdr-mode']) {
        final fact = tester.getRect(find.byKey(ValueKey(key)));
        expect(fact.right, lessThanOrEqualTo(width), reason: '$key at $width');
      }
      // The ship has pages of its own; the wealth is in the statistics.
      expect(find.textContaining('Lucky'), findsNothing);
      expect(find.text('200,000,000,000 CR'), findsNothing);
    }
    // To the right of the name where there is room.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('cmdr-credits'))).dx,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('cmdr-name'))).dx,
      ),
    );
  });

  testWidgets('sections the journal did not tell about stay away', (
    tester,
  ) async {
    await _pump(tester, commander: const Commander(name: 'Jameson'));
    expect(find.text('NO RANK DATA RECEIVED YET.'), findsOneWidget);
    expect(find.text('NO STATISTICS DATA RECEIVED YET.'), findsOneWidget);
    expect(find.byKey(const ValueKey('powerplay')), findsNothing);
    expect(find.byKey(const ValueKey('squadron')), findsNothing);
    expect(find.byKey(const ValueKey('engineers')), findsNothing);
    expect(find.byKey(const ValueKey('cmdr-credits')), findsNothing);
    expect(find.byKey(const ValueKey('squadron-frontier')), findsNothing);
  });

  testWidgets('the squadron Frontier names, while the journal names none', (
    tester,
  ) async {
    await _pump(
      tester,
      commander: const Commander(name: 'Jameson'),
      frontierSquadron: 'Fuel Rats',
    );
    expect(find.byKey(const ValueKey('squadron-frontier')), findsOneWidget);
    expect(find.text('Fuel Rats'), findsOneWidget);
    expect(find.text('Frontier Companion API'), findsOneWidget);
  });

  testWidgets('the dossier shows the earnings of the session', (tester) async {
    await _pump(
      tester,
      commander: _cmdr,
      earnings: const EarningsView(earnings: EarningsState()),
    );
    expect(find.byKey(const ValueKey('earnings-empty')), findsOneWidget);
  });

  testWidgets('the picture of the commander is the one at Inara', (
    tester,
  ) async {
    final asked = <Object?>[];
    CommanderDirectory directory({required final bool known}) =>
        CommanderDirectory(
          data: RemoteData(
            persist: false,
            direct: (final kind, final params) async {
              asked.add(params['name']);
              return known
                  ? {
                      'name': 'Jameson',
                      'avatar': 'https://inara.cz/data/users/1/1x1.jpg',
                    }
                  : null;
            },
          ),
        );
    final picture = find.descendant(
      of: find.byKey(const ValueKey('cmdr-avatar')),
      matching: find.byType(Image),
    );
    await _pump(tester, commander: _cmdr, directory: directory(known: false));
    await tester.pump();
    expect(picture, findsNothing);
    expect(find.byIcon(Icons.person), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, commander: _cmdr, directory: directory(known: true));
    await tester.pump();
    expect(picture, findsOneWidget);
    // Rebuilt with every change of the session: not asked again.
    await _pump(tester, commander: _cmdr, directory: directory(known: true));
    await tester.pump();
    expect(asked, ['Jameson', 'Jameson']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dossier reads in German', (tester) async {
    TrLocale.language = 'de';
    await _pump(tester, commander: _cmdr, statistics: _stats);
    expect(find.text('Verbündet'), findsOneWidget);
    expect(find.text('1.234.567 CR'), findsOneWidget);
    expect(find.text('Größtenteils orientierungslos'), findsOneWidget);
    expect(find.text('Bankkonto'), findsOneWidget);
  });
}
