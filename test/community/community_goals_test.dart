import 'package:edna/community/community_goals.dart';
import 'package:edna/community/community_goals_panel.dart';
import 'package:edna/frontier/capi_model.dart' show CapiGoal;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final journal = {
  'timestamp': '2030-01-01T10:00:00Z',
  'event': 'CommunityGoal',
  'CurrentGoals': [
    {
      'CGID': 726,
      'Title': 'Alliance Research Initiative - Trade',
      'SystemName': 'Kaushpoos',
      'MarketName': 'Neville Horizons',
      'Expiry': '2030-01-03T16:00:00Z',
      'IsComplete': false,
      'CurrentTotal': 10062,
      'PlayerContribution': 562,
      'NumContributors': 101,
      'TopRankSize': 10,
      'PlayerInTopRank': false,
      'TierReached': 'Tier 3',
      'PlayerPercentileBand': 50,
      'Bonus': 200000,
      'TopTier': {'Name': 'Tier 8', 'Bonus': ''},
    },
    {'CGID': 'no number', 'Title': 'Broken'},
  ],
};

void main() {
  test('reads the goals of the journal and ends them', () {
    final t = CommunityGoalTracker();
    expect(t.apply(journal), isTrue);
    final g = t.goals.single;
    expect(g.id, 726);
    expect(g.system, 'Kaushpoos');
    expect(g.market, 'Neville Horizons');
    expect(g.tier, 3);
    expect(tierNumber(g.topTier), 8);
    expect(g.contribution, 562);
    expect(g.percentile, 50);
    expect(g.bonus, 200000);
    expect(g.remaining(DateTime.utc(2030, 1, 2, 16)), const Duration(days: 1));
    expect(g.remaining(DateTime.utc(2031)), Duration.zero);
    expect(
      CommunityGoal.listFromJson([g.toJson()]).single.toJson(),
      g.toJson(),
    );
    // Its reward may be waiting, but not forever.
    expect(t.goalsAt(DateTime.utc(2030, 1, 20)), hasLength(1));
    expect(t.goalsAt(DateTime.utc(2030, 3)), isEmpty);
    expect(t.apply({'event': 'CommunityGoalReward', 'CGID': 1}), isFalse);
    expect(t.apply({'event': 'CommunityGoalDiscard', 'CGID': 726}), isTrue);
    expect(t.goals, isEmpty);
  });

  test('Frontier adds the goals the journal does not know', () {
    final journalGoals = (CommunityGoalTracker()..apply(journal)).goals;
    final goals = joinedGoals(journalGoals, [
      CapiGoal(title: journalGoals.single.title.toUpperCase(), tier: 1),
      const CapiGoal(title: 'Another goal', system: 'Sol', station: 'Li Qing'),
    ]);
    expect(goals.map((g) => g.title), [
      journalGoals.single.title,
      'Another goal',
    ]);
    expect(goals.first.tier, 3);
    expect((goals.last.system, goals.last.market), ('Sol', 'Li Qing'));
  });

  testWidgets('the panel shows tier and time left', (tester) async {
    final t = CommunityGoalTracker()..apply(journal);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommunityGoalsPanel(
            goals: t.goals,
            now: () => DateTime.utc(2030, 1, 2, 16),
          ),
        ),
      ),
    );
    expect(find.text('Alliance Research Initiative - Trade'), findsOneWidget);
    expect(find.textContaining('tier 3 of 8'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      find.byKey(const ValueKey('community-goal-left-726')),
      findsOneWidget,
    );
  });
}
