import 'package:edna/community/community_goals.dart';
import 'package:edna/community/community_goals_panel.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/mining/mining_panels.dart';
import 'package:edna/status/route_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The route, mining and community goal views on a small phone, with long
/// names: nothing may overflow.
void main() {
  Future<void> narrow(final WidgetTester tester, final Widget child) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    expect(tester.takeException(), isNull);
  }

  const long = 'Hypuae Euq ZJ-Z d13-4567 Extraordinarily Long Name';

  testWidgets('route', (tester) async {
    await narrow(
      tester,
      RouteView(
        route: NavRoute(
          stops: [
            for (var i = 0; i < 6; i++)
              RouteStop(
                system: '$long $i',
                x: i * 10.0,
                y: 0,
                z: 0,
                starClass: i.isEven ? 'DA' : 'M_RedSuperGiant',
              ),
          ],
          position: 1,
        ),
      ),
    );
  });

  testWidgets('mining', (tester) async {
    final t = MiningTracker()
      ..apply({
        'timestamp': '2030-01-01T10:00:00Z',
        'event': 'ProspectedAsteroid',
        'Materials': [
          {'Name': long, 'Proportion': 33.3},
        ],
        'MotherlodeMaterial': long,
        'Content': r'$AsteroidMaterialContent_Medium;',
        'Remaining': 42.0,
      })
      ..apply({
        'timestamp': '2030-01-01T10:20:00Z',
        'event': 'MiningRefined',
        'Type': long,
      });
    await narrow(
      tester,
      Column(
        children: [
          Expanded(
            child: ProspectorList(
              prospect: t.session.lastProspect!,
              highlights: const {long},
            ),
          ),
          Expanded(child: RefinedList(mining: t.session)),
        ],
      ),
    );
  });

  testWidgets('community goals', (tester) async {
    await narrow(
      tester,
      CommunityGoalsPanel(
        goals: [
          CommunityGoal(
            id: 1,
            title: long,
            system: long,
            market: long,
            expiry: DateTime.utc(2030, 1, 9),
            tier: 3,
            topTier: 'Tier 8',
            contribution: 123456789,
            percentile: 10,
            bonus: 987654321,
          ),
        ],
        now: () => DateTime.utc(2030),
      ),
    );
  });
}
