import 'package:edna/app_settings.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/colony_stats.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/colonisation/construction_points.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/facility_preview.dart';
import 'package:edna/commander/commander.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_info.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ConstructionMaterials.load);
  const star = SystemBody(
    name: 'Test A',
    id: 0,
    kind: BodyKind.star,
    solarRadii: 1,
  );
  const moon = SystemBody(
    name: 'Test A 1',
    id: 1,
    kind: BodyKind.planet,
    landable: true,
    radiusKm: 1600,
  );
  final port = SystemStation.fromJson({
    'market_id': 1,
    'station_type': 'Dodec',
    'name': 'Atlas',
    'parent_body_id': 0,
  });
  final map = SystemMap(
    name: 'Test',
    address: 12,
    bodies: const [star, moon],
    stations: [port],
  );
  final relay = ConstructionDepot(
    marketId: 55,
    updated: DateTime.utc(2026),
    station: 'Orbital Construction Site: Relay One',
    plan: const FacilityData(
      type: 'Installation',
      subtype: 'Relay',
      parentId: 0,
    ),
    resources: const [
      ConstructionResource(
        symbol: 'water',
        name: 'Water',
        required: 100,
        provided: 25,
      ),
    ],
  );
  const proposal = PlannedFacility(
    id: 1,
    name: 'Bar One',
    type: 'Installation',
    subtype: 'Space Bar',
    layout: 'Bacchus',
    parentId: 0,
  );
  const plan = ColonyPlan(
    slots: {0: (orbit: 4, surface: 0), 1: (orbit: 1, surface: 2)},
    facilities: [proposal],
  );
  testWidgets(
    'preview replaces the draft and respects simulation for other facilities',
    (tester) async {
      Future<void> preview(
        SystemStation draft,
        bool simulate, {
        Set<int> demolitions = const {},
      }) async {
        final projection = ColonyProjection(
          map,
          [relay],
          ColonyPlan(facilities: plan.facilities, demolitions: demolitions),
          simulateCompletion: simulate,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: SingleChildScrollView(
                child: FacilityPreview(
                  projection: projection,
                  fallback: map,
                  draft: draft,
                ),
              ),
            ),
          ),
        );
      }

      await preview(port, false);
      expect(find.text('None'), findsOneWidget);
      await preview(port, true);
      expect(find.text('Bar One (Tourism)'), findsOneWidget);
      expect(find.text('Relay One (High Tech)'), findsOneWidget);
      expect(find.text('INCOMING STRONG LINKS'), findsOneWidget);
      expect(find.text('+80%'), findsOneWidget);
      expect(find.text('+40%'), findsOneWidget);
      await preview(port, true, demolitions: {relay.marketId});
      expect(find.text('Bar One (Tourism)'), findsOneWidget);
      expect(find.text('Relay One (High Tech)'), findsNothing);
      await preview(port, true, demolitions: {port.marketId});
      expect(find.text('Bar One (Tourism)'), findsNothing);
      expect(find.text('INCOMING STRONG LINKS'), findsNothing);
      final moved = SystemStation.fromJson(
        {
          'name': proposal.name,
          'station_type': proposal.type,
          'subtype': proposal.subtype,
          'parent_body_id': 1,
        },
        planId: proposal.id,
        projected: true,
      );
      for (final simulate in [false, true]) {
        await preview(moved, simulate);
        expect(find.text('Atlas (Tourism)'), findsOneWidget);
        expect(find.text('+5%'), findsOneWidget);
        expect(find.textContaining('STRONG LINKS'), findsNothing);
      }
    },
  );

  test('port costs interleave sites and stations by MarketID', () {
    final last = SystemStation.fromJson({
      'market_id': 3,
      'name': 'Third',
      'station_type': 'Coriolis',
      'first_seen': '2025-01-01',
    });
    final site = ConstructionDepot(
      marketId: 2,
      updated: DateTime.utc(2026),
      plan: const FacilityData(type: 'Orbis'),
    );
    final view = ColonyProjection(
      map.withStations([last, port]),
      [site],
      const ColonyPlan(),
      simulateCompletion: false,
    );
    expect(view.points.facilities[2]?.cost, 6);
    expect(view.points.facilities[3]?.cost, 5);
  });

  testWidgets('point change shows signed construction points and omits zeros', (
    tester,
  ) async {
    Future<void> show(int cost, int earned) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FacilityPointChange((
            tier: 2,
            cost: cost,
            yieldPoints: earned,
            surcharge: false,
          )),
        ),
      ),
    );
    await show(3, 1);
    expect(
      tester.getCenter(find.text('-3')).dx,
      lessThan(tester.getCenter(find.text('+1')).dx),
    );
    expect(find.byTooltip('Build cost · Tier 2'), findsOneWidget);
    expect(find.byTooltip('Yield · Tier 3'), findsOneWidget);
    await show(0, 1);
    expect(find.text('-3'), findsNothing);
    expect(find.text('+1'), findsOneWidget);
    await show(3, 0);
    expect(find.text('-3'), findsOneWidget);
    expect(find.text('+1'), findsNothing);
    await show(0, 0);
    expect(
      find.descendant(
        of: find.byType(FacilityPointChange),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
  });

  test('primary port is free and both port tiers share the surcharge', () {
    final ports = ['Dodec', 'Orbis', 'Coriolis', 'AsteroidBase', 'CraterPort'];
    final view = ColonyProjection(
      SystemMap(
        name: 'Test',
        address: 12,
        bodies: const [star],
        stations: [
          for (final (id, type) in ports.indexed)
            SystemStation.fromJson({
              'market_id': id + 1,
              'name': 'Port $id',
              'station_type': type,
              'primary_port': id == 0 ? 1 : 0,
            }),
        ],
      ),
      const [],
      const ColonyPlan(),
      simulateCompletion: false,
    );
    expect(view.points.facilities.values.map((p) => p.cost), [0, 6, 3, 5, 18]);
    expect(view.points.yellow, -8);
    expect(view.points.green, -22);
  });

  test(
    'large settlement pays on start and earns two green points on completion',
    () {
      for (final complete in [false, true]) {
        final site = ConstructionDepot(
          marketId: 7,
          updated: DateTime.utc(2026),
          complete: complete,
          plan: const FacilityData(
            type: 'OnFootSettlement',
            subtype: 'Mining • Large',
          ),
        );
        final view = ColonyProjection(
          map,
          [site],
          const ColonyPlan(),
          simulateCompletion: false,
        );
        expect(view.points.yellow, -1);
        expect(view.points.green, complete ? -4 : -6);
      }
    },
  );

  test('only simulation counts both kinds of unfinished facilities', () {
    for (final simulation in [false, true]) {
      final view = ColonyProjection(
        map,
        [relay],
        plan,
        simulateCompletion: simulation,
      );
      expect(view.display.stations.length, 2);
      expect(view.points.facilities[-1]?.cost, 1);
      expect(view.points.yellow, 0);
      expect(view.points.green, simulation ? -5 : -6);
      expect(view.occupied[0], (orbit: 3, surface: 0));
      expect(view.free[0]?.orbit, 1);
      expect(
        ColonyStats(view.calculated.stations).total(ColonyStat.score),
        simulation ? 22 : 15,
      );
      final links = EconomyWeights.connections(view.calculated, const []);
      expect(
        links.map((l) => l.source.name),
        simulation ? unorderedEquals(['Bar One', 'Relay One']) : isEmpty,
      );
      expect(links.every((l) => l.target == port && l.strong), isTrue);
      if (simulation) {
        expect(
          EconomyWeights.forSite(view.calculated, relay).outgoing,
          hasLength(1),
        );
        expect(view.calculated.stations.map((s) => s.marketId).toSet(), {
          1,
          -1,
          55,
        });
      }
    }
    expect(map.stations, [port]);
    expect(relay.complete, isFalse);
    expect(relay.resources.single.provided, 25);
  });

  test('a vacated slot can be reused once even with a low slot estimate', () {
    for (final replace in [false, true]) {
      final view = ColonyProjection(
        map,
        [relay],
        ColonyPlan(
          slots: const {0: (orbit: 1, surface: 0)},
          facilities: [if (replace) proposal],
          demolitions: {relay.marketId},
        ),
        simulateCompletion: false,
      );
      expect(view.free[0]?.orbit, replace ? 0 : 1);
    }
  });

  test(
    'demolition frees slots immediately but only changes simulated totals',
    () {
      final settlement = SystemStation.fromJson({
        'market_id': 2,
        'name': 'Surface',
        'station_type': 'OnFootSettlement',
        'parent_body_id': 1,
        'subtype': 'Mining • Large',
      });
      final actual = map.withStations([port, settlement]);
      final changes = ColonyPlan(slots: plan.slots, demolitions: {2, 55});
      for (final simulate in [false, true]) {
        final view = ColonyProjection(
          actual,
          [relay],
          changes,
          simulateCompletion: simulate,
        );
        expect(view.display.stations, [port, settlement]);
        expect(view.pending.single.marketId, relay.marketId);
        expect(view.takenNames, containsAll(['surface', 'relay one']));
        expect(view.free[0]?.orbit, 3);
        expect(view.free[1]?.surface, 2);
        expect(
          view.calculated.stations,
          simulate ? [port] : [port, settlement],
        );
        expect(view.points.facilities.keys, simulate ? [1] : [1, 2, 55]);
        expect(view.points.green, simulate ? -6 : -4);
        expect(EconomyWeights(view.calculated, port).simulating, simulate);
        expect(
          EconomyWeights.connections(view.calculated, const []),
          simulate ? isEmpty : hasLength(1),
        );
      }
      expect(relay.missing.single.required, 100);
    },
  );

  test(
    'occupancy reconciles real and planned names while a refresh is pending',
    () {
      const duplicate = ColonyPlan(
        facilities: [
          PlannedFacility(id: 2, parentId: 0, name: ' ATLAS ', type: 'Orbis'),
          PlannedFacility(
            id: 3,
            parentId: 0,
            name: 'RELAY ONE',
            type: 'Installation',
          ),
          PlannedFacility(
            id: 4,
            parentId: 1,
            name: 'Mountain',
            type: 'CraterPort',
          ),
        ],
      );
      final view = ColonyProjection(
        map,
        [relay],
        duplicate,
        simulateCompletion: true,
      );
      expect(view.display.stations.map((s) => s.name), ['Atlas', 'Mountain']);
      expect(view.occupied, {
        0: (orbit: 2, surface: 0),
        1: (orbit: 0, surface: 1),
      });
      expect(view.missing[1], (orbit: 1, surface: 2));
      expect(view.calculated.stations, hasLength(3));
    },
  );

  testWidgets(
    'plan is local to owned colonies, toggles, edits and deletes through the map',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      mockPreferences();
      final settings = await EdnaAppSettings().initialize();
      final session = SessionStorage();
      final oldCommander = session.cmdr;
      final data = RemoteData.instance;
      final previous = data.remote;
      addTearDown(() {
        settings.simulateCompletion = false;
        data.remote = previous;
        session.cmdr = oldCommander;
      });
      session.cmdr = const Commander(fid: 'F1');
      var current = plan;
      var requests = 0;
      data.remote = (kind, params) async {
        expect(kind, DataKind.colonyPlan);
        expect(params['address'], '12');
        requests++;
        if (params['demolition'] case final int id) {
          final ids = {...current.demolitions};
          if (params['planned'] == true) {
            ids.add(id);
          } else {
            ids.remove(id);
          }
          current = ColonyPlan(
            slots: current.slots,
            facilities: current.facilities,
            demolitions: ids,
          );
        }
        if (params['facility'] case final Map<String, Object?> f) {
          current = ColonyPlan(
            slots: plan.slots,
            facilities: [PlannedFacility.fromJson(f)],
          );
        }
        if (params['pause'] case final int id) {
          expect(id, proposal.id);
          current = ColonyPlan(
            slots: plan.slots,
            facilities: [
              PlannedFacility.fromJson({
                ...proposal.toJson(),
                'paused': params['paused'],
              }),
            ],
          );
        }
        if (params['delete'] case final int id) {
          expect(id, proposal.id);
          current = const ColonyPlan(
            slots: {0: (orbit: 4, surface: 0), 1: (orbit: 1, surface: 2)},
          );
        }
        return current.toJson();
      };
      Future<void> show(bool owned, {bool primary = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: EdnaTheme.darkTheme,
            home: Scaffold(
              body: SurveyView(
                systemMap: primary
                    ? map.withStations([
                        SystemStation.fromJson({
                          ...port.toJson(),
                          'primary_port': 1,
                        }),
                      ])
                    : map,
                exploration: false,
                colonising: true,
                colonyOwned: owned,
                sites: [relay],
                survey: const SystemSurvey(system: 'Test', address: 12),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder item) async {
        await tester.tap(item);
        // Link animations continue while the facility is selected.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }

      final mode = find.byKey(const ValueKey('colony-planning'));
      final details = find.byKey(const ValueKey('orbit-body-details'));
      void checkPoints() {
        Finder row(Finder item) => find.descendant(of: details, matching: item);
        final label = row(find.text('Construction points'));
        expect(
          tester.getTopLeft(label).dy,
          greaterThan(tester.getTopLeft(row(find.text('Tier'))).dy),
        );
        final pointsRow = find.widgetWithText(DetailRow, 'Construction points');
        expect(
          find.descendant(
            of: pointsRow,
            matching: find.byType(FacilityPointChange),
          ),
          findsOneWidget,
        );
      }

      final panel = find.byType(ColonyStatsPanel);
      SystemOrbits diagram() =>
          tester.widget<SystemOrbits>(find.byType(SystemOrbits));
      await show(false);
      expect(mode, findsNothing);
      expect(requests, 0);
      await show(true);
      expect(requests, 1);
      expect(settings.simulateCompletion, isFalse);
      expect(find.text('Bar One'), findsOneWidget);
      expect(diagram().tradeLinks, isEmpty);
      await tap(mode);
      expect(settings.simulateCompletion, isTrue);
      expect(diagram().tradeLinks, hasLength(2));
      Future<void> openMenu(Finder target) async {
        await tester.tap(
          target,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await tester.pumpAndSettle();
      }

      Future<void> demolition(Finder target, bool planned) async {
        await openMenu(target);
        await tap(find.text(planned ? 'Plan demolition' : 'Cancel demolition'));
        expect(
          tester
              .widgetList<StationGlyph>(find.byType(StationGlyph))
              .where((g) => g.demolition),
          hasLength(planned ? 2 : 0),
        );
      }

      await openMenu(find.text('Bar One'));
      await tap(find.text('Pause'));
      expect(current.facilities.single.paused, isTrue);
      expect(diagram().tradeLinks, hasLength(2));
      await demolition(find.text('Relay One'), true);
      expect(current.demolitions, {relay.marketId});
      expect(diagram().tradeLinks, hasLength(1));
      await demolition(find.text('Relay One'), false);
      await demolition(find.byKey(const ValueKey('orbit-station-1')), true);
      expect(current.demolitions, {port.marketId});
      expect(diagram().tradeLinks, isEmpty);
      await openMenu(find.text('Atlas'));
      await tap(find.text('Edit'));
      final primary = find.widgetWithText(CheckboxListTile, 'Primary port');
      expect(tester.widget<CheckboxListTile>(primary).onChanged, isNull);
      await tap(find.text('Cancel'));
      await demolition(find.text('Atlas'), false);
      expect(diagram().tradeLinks, hasLength(2));
      await tap(find.byKey(const ValueKey('system-info')));
      expect(tester.widget<ColonyStatsPanel>(panel).map.stations, hasLength(3));
      await tap(find.text('System score'));
      await tap(find.descendant(of: panel, matching: find.text('Relay One')));
      expect(
        find.descendant(of: details, matching: find.text('Relay One')),
        findsOneWidget,
      );
      checkPoints();
      await tap(find.descendant(of: panel, matching: find.text('Bar One')));
      expect(
        find.descendant(of: details, matching: find.text('Bar One')),
        findsOneWidget,
      );
      checkPoints();
      expect(find.byKey(const ValueKey('body-bookmark')), findsNothing);
      await tap(find.byKey(const ValueKey('system-info')));
      expect(
        find.descendant(of: details, matching: find.text('Steel')),
        findsOneWidget,
      );
      await tap(find.byTooltip('Resume'));
      expect(current.facilities.single.paused, isFalse);
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.ensureVisible(find.text('Edit'));
      await tester.pump();
      await tap(find.text('Edit'));
      await tester.enterText(find.byType(TextFormField), 'Another Bar');
      await tester.pump();
      await tap(find.text('Save'));
      expect(current.facilities.single.name, 'Another Bar');
      await tap(mode);
      expect(settings.simulateCompletion, isFalse);
      expect(diagram().tradeLinks, isEmpty);
      expect(find.text('Another Bar'), findsWidgets);
      await tap(find.text('Another Bar').first);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete'));
      await tester.pump();
      await tap(find.text('Delete'));
      await tap(find.text('Remove'));
      expect(current.facilities, isEmpty);
      expect(find.text('Another Bar'), findsNothing);
      expect(requests, 9);
      await show(true, primary: true);
      await openMenu(find.text('Atlas'));
      expect(find.text('Plan demolition'), findsNothing);
      await tap(find.text('Edit').last);
      expect(tester.widget<CheckboxListTile>(primary).onChanged, isNotNull);
      await tap(find.text('Cancel'));
    },
  );
}
