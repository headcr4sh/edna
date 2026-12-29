import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('orbital and surface slots open the correct dialogs', (
    tester,
  ) async {
    final remote = RemoteData.instance;
    final previous = remote.remote;
    addTearDown(() => remote.remote = previous);
    remote.remote = (kind, _) async {
      expect(kind, DataKind.colonyPlan);
      return {
        'slots': [
          {'bodyId': 0, 'orbit': 1, 'surface': 0},
          {'bodyId': 1, 'orbit': 2, 'surface': 3},
          {'bodyId': 2, 'orbit': 1, 'surface': 1},
          {'bodyId': 3, 'orbit': 1, 'surface': 1},
        ],
        'facilities': [],
      };
    };
    final map = SystemMap(
      name: 'Test',
      address: 42,
      bodies: const [
        SystemBody(id: 0, name: 'Test A', kind: BodyKind.star, solarRadii: 1),
        SystemBody(
          id: 1,
          name: 'Test A 1',
          kind: BodyKind.planet,
          radiusKm: 2000,
          landable: true,
          parents: [BodyParent('Star', 0)],
        ),
        SystemBody(
          id: 2,
          name: 'Test A 1 a',
          kind: BodyKind.planet,
          radiusKm: 120,
          landable: true,
          parents: [BodyParent('Planet', 1)],
        ),
        SystemBody(
          id: 3,
          name: 'Test A 1 b',
          kind: BodyKind.planet,
          radiusKm: 320,
          landable: true,
          parents: [BodyParent('Planet', 1)],
        ),
      ],
      stations: [
        SystemStation.fromJson({
          'name': 'Bravo',
          'market_id': 51,
          'parent_body_id': 2,
          'station_type': 'OnFootSettlement',
        }),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: ColonyPlanner(
            map: map,
            fid: 'F1',
            sites: const [],
            builder: (planner) => Column(
              children: [
                planner!.button(),
                Expanded(
                  child: SystemOrbits(
                    system: 'Test',
                    bodies: map.bodies,
                    surfaceFacilities: const {2: []},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plus = find.bySemanticsLabel('Plan orbital facility');
    expect(plus, findsNWidgets(5));
    expect(find.text('0/1'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('A 1')).dy,
      lessThan(tester.getTopLeft(find.text('0/3')).dy),
    );

    for (final (target, title, body) in [
      (find.text('0/3'), 'Plan surface facility', 'Test A 1'),
      (find.text('1/1'), 'Edit build slots', 'Test A 1 a'),
      (plus.first, 'Plan orbital facility', 'Test A'),
    ]) {
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }

    await tester.tap(
      plus.first,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit build slots'), findsOneWidget);
  });
}
