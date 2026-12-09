import 'package:edna/commander/commander.dart' show PowerplayPledge;
import 'package:edna/powerplay/powerplay_tracker.dart';
import 'package:edna/status/powerplay_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(final Widget view) => MaterialApp(home: Scaffold(body: view));

final _at = DateTime.utc(2026, 2, 12, 10);

final _fortified = SystemPolitics(
  system: 'Ross 23',
  at: _at,
  controllingPower: 'Jerome Archer',
  powers: const ['Li Yong-Rui', 'Aisling Duval', 'Jerome Archer'],
  powerplayState: 'Fortified',
  controlProgress: 0.12,
  reinforcement: 1200,
  undermining: 300,
  controllingFaction: 'Ross 23 Incorporated',
  factions: const [
    SystemFaction(
      name: 'Ross 23 Incorporated',
      influence: 0.41,
      active: ['CivilWar'],
    ),
    SystemFaction(name: 'Ross 23 Free', influence: 0.12, happiness: 'Happy'),
  ],
  conflicts: const [
    SystemConflict(
      type: 'civilwar',
      status: 'active',
      first: (name: 'Ross 23 Incorporated', stake: 'Rashid Relay', wonDays: 1),
      second: (name: 'Ross 23 Defence Force', stake: null, wonDays: 0),
    ),
  ],
);

void main() {
  testWidgets('pledge, system, merits and factions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        PowerplayView(
          pledge: const PowerplayPledge(
            power: 'Aisling Duval',
            rank: 12,
            merits: 4500,
          ),
          state: PowerplayState(
            system: _fortified,
            sessionMerits: 42,
            recent: [MeritsGain(at: _at, merits: 42, system: 'Ross 23')],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Aisling Duval'), findsWidgets);
    expect(find.text('42 merits this session'), findsOneWidget);
    expect(find.text('Fortified'), findsOneWidget);
    expect(find.text('Held by Jerome Archer'), findsOneWidget);
    // Not the commander's power: undermine.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('powerplay-advice'))).data,
      contains('undermining'),
    );
    expect(find.byKey(const ValueKey('powerplay-progress')), findsOneWidget);
    expect(find.text('Reinforced: 1,200'), findsOneWidget);
    expect(find.text('Undermined: 300'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('powerplay-power-Aisling Duval')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('powerplay-recent')), findsOneWidget);
    expect(find.text('Ross 23 Incorporated'), findsWidgets);
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.textContaining('Civil war'), findsWidgets);
    expect(find.textContaining('CivilWar'), findsNothing);
    expect(find.text('41.0 %'), findsOneWidget);
    expect(find.textContaining('Civil war:'), findsOneWidget);
    expect(find.text('At stake: Rashid Relay'), findsOneWidget);
  });

  testWidgets('an unoccupied system shows how far each power got', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        PowerplayView(
          pledge: const PowerplayPledge(power: 'Edmund Mahon'),
          state: PowerplayState(
            system: SystemPolitics(
              system: 'Nowhere',
              at: _at,
              powerplayState: 'Unoccupied',
              conflictProgress: const {
                'Aisling Duval': 0.42,
                'Edmund Mahon': 0.1,
              },
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Not held by any power'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('powerplay-conflict-Edmund Mahon')),
      findsOneWidget,
    );
    expect(find.text('42.0 %'), findsOneWidget);
    expect(find.byKey(const ValueKey('powerplay-advice')), findsNothing);
  });

  testWidgets('unpledged, and nowhere yet', (tester) async {
    await tester.pumpWidget(
      _host(const PowerplayView(state: PowerplayState())),
    );
    expect(find.byKey(const ValueKey('powerplay-unpledged')), findsOneWidget);
    expect(find.byKey(const ValueKey('powerplay-no-system')), findsOneWidget);
  });

  testWidgets('a system without any power says so', (tester) async {
    await tester.pumpWidget(
      _host(
        PowerplayView(
          state: PowerplayState(
            system: SystemPolitics(system: 'Quiet', at: _at),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('powerplay-none')), findsOneWidget);
  });
}
