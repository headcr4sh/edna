import 'dart:async';

import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/hyperspace_tracker.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:edna/status/frameshift_route.dart';
import 'package:edna/status/frameshift_view.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _arrival = <String, dynamic>{
  'StarSystem': 'Alpha Test',
  'SystemAddress': 42,
  'StarClass': 'K',
  'StarPos': [3, 0, 4],
};
const _departure = <String, dynamic>{
  'StarSystem': 'Sol',
  'SystemAddress': 1,
  'StarClass': 'G',
  'StarPos': [0, 0, 0],
};
const _following = <String, dynamic>{
  'StarSystem': 'Beta Test',
  'SystemAddress': 43,
  'StarClass': 'N',
  'StarPos': [33, 0, 4],
};

PlayerJournalEventRecord _event(
  final String type,
  final DateTime at, [
  final Map<String, dynamic> data = const {},
]) => PlayerJournalEventRecord.fromJson({
  'event': type,
  'timestamp': at.toIso8601String(),
  ...data,
});

PlayerJournalStartJumpEventRecord _start(final DateTime time) =>
    _event('StartJump', time, {
          'StarSystem': _arrival['StarSystem'],
          'SystemAddress': _arrival['SystemAddress'],
          'StarClass': _arrival['StarClass'],
          'JumpType': 'Hyperspace',
        })
        as PlayerJournalStartJumpEventRecord;

class _LiveJournal extends PlayerJournalEventRecordSource {
  final controller = StreamController<PlayerJournalEventRecord>();

  @override
  Stream<PlayerJournalEventRecord> stream() => controller.stream;
}

void main() {
  setUpAll(PlayerJournal.new);

  test(
    'EDSM can suggest mapping targets but cannot complete a personal scan',
    () {
      const catalogue = SystemMap(
        name: 'Home',
        edsm: EdsmStatus.ok,
        bodyCount: 1,
        bodies: [
          SystemBody(
            id: 1,
            name: 'Home 1',
            kind: BodyKind.planet,
            subType: 'Water world',
            earthMasses: 1,
            knownToEdsm: true,
          ),
        ],
      );
      final first = JumpExploration.summarize(
        catalogue,
        local: const SystemSurvey(system: 'Home'),
      );
      expect(first.historyAvailable, isTrue);
      expect(first.lastVisit, isNull);
      expect(first.total, isNull);
      expect(first.scanned, 0);
      expect(first.fssDone, isFalse);
      expect(first.mappingLeft, 1);
      expect(first.bioLeft, isNull);
      final different = JumpExploration.summarize(
        catalogue,
        local: const SystemSurvey(
          system: 'Home',
          bodies: [SurveyBody(id: 2, name: 'Home 2', scanned: true)],
        ),
      );
      expect(different.known, 2);
      expect(different.fssDone, isFalse);
      expect(different.value, first.value);
    },
  );

  testWidgets(
    'jump shows only available facts and compares EDSM to a local honk',
    (tester) async {
      final leg = HyperspaceLeg(
        startedAt: DateTime.utc(2026, 12, 14),
        destination: 'Home',
        starClass: 'Unknown',
        itinerary: const [
          RouteStop(system: 'Home'),
          RouteStop(system: 'Next'),
        ],
      );
      Future<void> show(JumpExploration info) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: EdnaTheme.darkTheme,
            home: Scaffold(
              body: FrameshiftView(
                leg: leg,
                status: Status.fromServer(
                  online: true,
                  flags: 1 << 30,
                  flags2: 0,
                  guiFocus: 0,
                ),
                exploration: info,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          find.textContaining(RegExp('unknown', caseSensitive: false)),
          findsNothing,
        );
      }

      await show(
        const JumpExploration(
          edsm: EdsmStatus.ok,
          listed: 2,
          known: 3,
          historyAvailable: false,
        ),
      );
      expect(find.text('EDSM bodies loaded: 2'), findsOneWidget);
      for (final label in [
        'SHIP CONDITION',
        'JUMP RANGE',
        'Departure',
        'Jump distance',
        'Arrival star',
        'Fuel scoop',
        'Estimated value',
        'This is your first visit.',
        'FSS scan',
        'Still to map',
        'Bio signals left',
      ]) {
        expect(find.text(label), findsNothing);
      }

      await show(
        const JumpExploration(
          edsm: EdsmStatus.stale,
          listed: 2,
          known: 2,
          historyAvailable: true,
          mappingLeft: 1,
        ),
      );
      final firstVisit = find.text('This is your first visit.');
      for (final label in ['Cached EDSM data', 'Still to map']) {
        expect(
          tester.getTopLeft(firstVisit).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.text(label)).dy + EdnaTheme.ruleSpace,
          ),
        );
      }
      expect(find.text('Bio signals left'), findsNothing);
      expect(find.text('Bodies scanned'), findsNothing);

      const visitedBefore = 'You have visited this system before.';
      await show(
        const JumpExploration(historyAvailable: true, frontierVisit: true),
      );
      expect(find.text(visitedBefore), findsOneWidget);
      expect(firstVisit, findsNothing);

      final visitAt = DateTime.utc(2026, 12, 10);
      await show(
        JumpExploration(
          edsm: EdsmStatus.ok,
          listed: 2,
          known: 2,
          total: 2,
          historyAvailable: true,
          lastVisit: visitAt,
          frontierVisit: true,
          scanned: 1,
        ),
      );
      expect(
        find.text('EDSM lists 2 of 2 bodies for this system.'),
        findsOneWidget,
      );
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('Fully scanned'), findsNothing);
      expect(find.text(visitedBefore), findsNothing);
      expect(
        find.text(
          'You last visited on ${formatDate(visitAt)} at ${formatClock(visitAt)}.',
        ),
        findsOneWidget,
      );
      await show(const JumpExploration(edsm: EdsmStatus.notKnown));
      expect(find.text('This system is not listed in EDSM.'), findsOneWidget);
      expect(find.text('This is your first visit.'), findsNothing);
    },
  );

  test('a completed FSS scan alone cannot rule out remaining tasks', () {
    const map = SystemMap(name: 'Home', edsm: EdsmStatus.notKnown);
    final missing = JumpExploration.summarize(
      map,
      local: const SystemSurvey(system: 'Home', allFound: true, bodyCount: 1),
    );
    expect(missing.fssDone, isTrue);
    expect(missing.mappingLeft, isNull);
    expect(missing.bioLeft, isNull);
    final mapped = JumpExploration.summarize(
      map,
      local: const SystemSurvey(
        system: 'Home',
        bodyCount: 1,
        bodies: [
          SurveyBody(
            id: 1,
            name: 'Home 1',
            mapped: true,
            bio: 2,
            genuses: [
              SurveyGenus(id: 'a', name: 'a', samples: 3),
              SurveyGenus(id: 'b', name: 'b', codexScanned: true),
            ],
          ),
        ],
      ),
    );
    expect(mapped.fssDone, isTrue);
    expect(mapped.mappingLeft, 0);
    expect(mapped.bioLeft, 2);
    expect(mapped.value, isNull);
  });

  test(
    'an unplotted jump uses known coordinates and leaves missing data open',
    () {
      final start = _start(DateTime.now().toUtc());
      final leg = HyperspaceLeg.fromJournal(
        start,
        route: const NavRoute(),
        galaxy: const GalaxyMap(
          current: GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
          nearby: [GalaxySystem(name: 'Alpha Test', x: 3, y: 0, z: 4)],
        ),
      )!;
      expect(leg.origin, 'Sol');
      expect(leg.destination, 'Alpha Test');
      expect(leg.destinationAddress, 42);
      expect(HyperspaceLeg.tryFromJson(leg.toJson())!.destinationAddress, 42);
      expect(leg.distanceLy, 5);
      expect(leg.scoopable, isTrue);
      expect(
        HyperspaceLeg.fromJournal(start, route: const NavRoute())?.distanceLy,
        isNull,
      );
    },
  );

  test(
    'a fresh idle status cancels a jump while earlier telemetry leaves it active',
    () {
      final time = DateTime.now().toUtc().subtract(const Duration(seconds: 10));
      final tracker = HyperspaceTracker();
      HyperspaceLeg? resolve(final PlayerJournalStartJumpEventRecord start) =>
          HyperspaceLeg.fromJournal(start, route: const NavRoute());
      expect(tracker.apply(_start(time), resolve), isTrue);
      tracker.exploration = const JumpExploration(edsm: EdsmStatus.ok);
      Status status(final int seconds, {final int flags = 0}) => Status(
        timestamp: time.add(Duration(seconds: seconds)),
        event: 'Status',
        flags: flags,
      );
      expect(tracker.applyStatus(status(-1)), isFalse);
      expect(tracker.applyStatus(status(2, flags: 1 << 17)), isFalse);
      expect(tracker.applyStatus(status(3, flags: 1 << 30)), isFalse);
      expect(tracker.applyStatus(status(6)), isTrue);
      expect(tracker.jump, isNull);
      expect(tracker.exploration, isNull);
      expect(
        tracker.apply(
          _event('StartJump', time, {'JumpType': 'Supercruise'}),
          resolve,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'Explore shows a live carrier ride without Frontier until arrival',
    (tester) async {
      final session = SessionStorage();
      final source = _LiveJournal();
      final oldCheck = SessionStorage.gameProcessCheck;
      SessionStorage.gameProcessCheck = () async => true;
      addTearDown(() async {
        session.clear();
        await source.controller.close();
        SessionStorage.gameProcessCheck = oldCheck;
      });
      final time = DateTime.now().toUtc();
      final at = time.add(const Duration(minutes: 16));
      session.listenTo(source);
      source.controller
        ..add(
          _event('Location', time, {
            ..._departure,
            'Docked': true,
            'StationType': 'FleetCarrier',
            'MarketID': 34,
          }),
        )
        ..add(
          _event('CarrierStats', time, {
            'CarrierID': 34,
            'FuelLevel': 126,
            'Name': 'Test carrier',
            'Callsign': 'ABC-123',
            'SpaceUsage': {
              'Cargo': 48,
              'TotalCapacity': 25000,
              'FreeSpace': 18581,
            },
          }),
        )
        ..add(
          _event('Cargo', time, {'Vessel': 'Ship', 'Count': 1203})
            ..companion = {
              'Inventory': [
                {'Name': 'tritium', 'Count': 1203},
              ],
            },
        )
        ..add(
          _event('CarrierJumpRequest', time, {
            'CarrierID': 34,
            'SystemName': 'Alpha Test',
            'SystemAddress': 42,
            'DepartureTime': at.toIso8601String(),
          })..endsReplay = true,
        );
      await tester.pumpWidget(
        MaterialApp(theme: EdnaTheme.darkTheme, home: const SurveyPage()),
      );
      expect(find.byType(FrameshiftView), findsNothing);
      source.controller.add(
        _event('CarrierLocation', at, {
          'CarrierID': 34,
          'StarSystem': 'Alpha Test',
          'SystemAddress': 42,
        }),
      );
      await tester.pump();
      expect(find.textContaining('Test carrier · ABC-123'), findsOneWidget);
      expect(find.text('Sol'), findsOneWidget);
      expect(find.text('Alpha Test'), findsOneWidget);
      expect(find.text('SHIP CONDITION'), findsNothing);
      expect(find.text('JUMP RANGE'), findsNothing);
      expect(find.text('Assumed jump distance'), findsOneWidget);
      expect(find.text('Refill the Tritium depot on arrival'), findsOneWidget);
      expect(find.text('Current ship'), findsOneWidget);
      expect(find.text('Range with reserves'), findsOneWidget);
      session.setJumpExploration(
        session.hyperspaceJump!,
        const JumpExploration(
          catalogueDistanceLy: 473.58,
          edsm: EdsmStatus.notKnown,
        ),
      );
      await tester.pump(const Duration(seconds: 60));
      expect(find.text('473.58 ly'), findsOneWidget);
      expect(find.text('This system is not listed in EDSM.'), findsOneWidget);
      final data = StateSections.instance.produceAll()['hyperspace'] as Map;
      expect(HyperspaceLeg.tryFromJson(data)!.carrier!.ship, 1203);
      expect(
        JumpExploration.tryFromJson(data['exploration'])!.catalogueDistanceLy,
        473.58,
      );
      source.controller.add(
        _event('CarrierJump', at.add(const Duration(seconds: 61)), {
          ..._arrival,
          'MarketID': 34,
          'Docked': true,
        }),
      );
      await tester.pump();
      expect(find.byType(FrameshiftView), findsNothing);
      expect(session.jumpExploration, isNull);
      session.clear();
    },
  );

  testWidgets(
    'a docked ship keeps the jump visible but a lost arrival times out',
    (tester) async {
      final tracker = HyperspaceTracker();
      final time = DateTime.now().toUtc();
      var expired = false;
      tracker.startCarrierJump(
        HyperspaceLeg(
          startedAt: time,
          destination: 'Home',
          carrier: const CarrierTransit(label: 'Carrier'),
        ),
        () => expired = true,
      );
      expect(
        tracker.applyStatus(
          Status(
            timestamp: time.add(const Duration(seconds: 30)),
            event: 'Status',
            flags: 1,
          ),
        ),
        isFalse,
      );
      await tester.pump(const Duration(minutes: 3));
      expect(expired, isTrue);
      expect(tracker.jump, isNull);
    },
  );

  testWidgets(
    'Explore shows the live hyperspace jump and relays it with fuel advice',
    (tester) async {
      final time = DateTime.now().toUtc().subtract(const Duration(seconds: 10));
      final journal = PlayerJournal();
      final session = SessionStorage();
      final source = _LiveJournal();
      final previousProcessCheck = SessionStorage.gameProcessCheck;
      SessionStorage.gameProcessCheck = () async => true;
      addTearDown(() async {
        journal.followLocal();
        session.applyServerState(null);
        await source.controller.close();
        SessionStorage.gameProcessCheck = previousProcessCheck;
      });
      session.listenTo(source);
      source.controller
        ..add(_event('Location', time, _departure))
        ..add(
          _event('NavRoute', time)
            ..companion = {
              'Route': [_departure, _arrival, _following],
            },
        )
        ..add(
          _event('Loadout', time, {
            'Ship': 'krait_mkii',
            'UnladenMass': 200,
            'MaxJumpRange': 32,
            'HullHealth': 0.95,
            'FuelCapacity': {'Main': 32, 'Reserve': 1},
            'CargoCapacity': 16,
            'Modules': [
              {'Slot': 'Armour', 'Item': 'krait_mkii_armour_grade1'},
              {
                'Slot': 'FrameShiftDrive',
                'Item': 'int_hyperdrive_overcharge_size5_class5',
                'On': true,
                'Health': 0.91,
                'Engineering': {
                  'Modifiers': [
                    {'Label': 'MaxFuelPerJump', 'Value': 5.8},
                  ],
                },
              },
              {
                'Slot': 'Slot01_Size1',
                'Item': 'int_fuelscoop_size1_class5',
                'On': true,
              },
            ],
          }),
        )
        ..add(_event('JetConeBoost', time, {'BoostValue': 4}))
        ..add(
          _event('Music', time, {'MusicTrack': 'Supercruise'})
            ..endsReplay = true,
        );
      await tester.pumpWidget(
        MaterialApp(theme: EdnaTheme.darkTheme, home: const SurveyPage()),
      );
      expect(find.byType(FrameshiftView), findsNothing);
      // 3.96 points repair 1% of the Krait's 220 * 1.8 hull.
      source.controller
        ..add(_event('RepairDrone', time, {'HullRepaired': 3.96}))
        ..add(_start(time.add(const Duration(seconds: 1))));
      await tester.pump();
      expect(find.byType(FrameshiftView), findsOneWidget);
      expect(find.text('≈ 96%'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('frameshift-exploration')),
        findsNothing,
      );
      final visit = DateTime.utc(2025, 6, 14, 17, 43);
      session.setJumpExploration(
        session.hyperspaceJump!,
        JumpExploration(
          edsm: EdsmStatus.ok,
          listed: 8,
          known: 10,
          total: 10,
          value: 1234567,
          historyAvailable: true,
          lastVisit: visit,
          scanned: 10,
          fssDone: true,
          mappingLeft: 2,
          bioLeft: 3,
        ),
      );
      await tester.pump();
      expect(
        tester.getRect(find.byKey(const ValueKey('frameshift-background'))),
        tester.getRect(find.byType(SurveyPage)),
      );
      expect(find.text('Sol'), findsNWidgets(2));
      expect(find.text('Alpha Test'), findsNWidgets(2));
      expect(find.text('Beta Test'), findsOneWidget);
      expect(find.text('2 jumps left'), findsOneWidget);
      expect(find.text('5 ly'), findsOneWidget);
      expect(find.text('K (Yellow-Orange) Star'), findsOneWidget);
      expect(find.text('Scoopable'), findsOneWidget);

      source.controller
        ..add(
          _event('FSDTarget', time.add(const Duration(seconds: 2)), {
            'Name': 'Next system',
            'SystemAddress': 43,
            'StarClass': 'N',
          }),
        )
        ..add(_event('NavRouteClear', time.add(const Duration(seconds: 3))));
      await tester.pump();
      expect(find.text('Alpha Test'), findsNWidgets(2));
      expect(find.text('Beta Test'), findsOneWidget);
      expect(find.text('5 ly'), findsOneWidget);
      expect(find.text('Scoop fuel on arrival'), findsNothing);

      final sections = StateSections.instance.produceAll();
      void mirror(
        final Map<String, Object?> sections, {
        final double fuel = 4,
      }) {
        final state = GameStateMessage.tryDecode(
          GameStateMessage(
            loading: false,
            running: true,
            status: Status.fromServer(
              online: true,
              flags: 1 << 30,
              flags2: 0,
              guiFocus: 0,
              extra: {
                'Fuel': {'FuelMain': fuel, 'FuelReservoir': 0.8},
                'Cargo': 4,
              },
            ),
            journal: const {},
            sections: sections,
          ).encode(),
        );
        journal.followServer(state);
        session.applyServerState(state);
      }

      const forecast = 'Scoop fuel before the next jump';
      mirror(sections, fuel: 20);
      await tester.pump();
      expect(find.text(forecast), findsNothing);
      final ship = find.byKey(const ValueKey('frameshift-ship'));
      Finder inShip(final String label) =>
          find.descendant(of: ship, matching: find.text(label));
      expect(inShip('62.5%'), findsOneWidget);
      expect(inShip('≈ 96%'), findsOneWidget);
      expect(inShip('FSD Integrity'), findsOneWidget);
      expect(inShip('91%'), findsOneWidget);
      expect(find.textContaining('since last report'), findsNothing);
      final range = find.byKey(const ValueKey('frameshift-range'));
      Finder inRange(final String label) =>
          find.descendant(of: range, matching: find.text(label));
      expect(inRange('JUMP RANGE'), findsOneWidget);
      expect(
        tester.getTopLeft(range).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(ship).dy),
      );
      for (final label in ['Laden', 'Unladen', 'Maximum']) {
        expect(
          tester.getTopLeft(inRange(label)).dy,
          lessThan(tester.getTopLeft(inRange('Current')).dy),
        );
      }
      expect(inRange('≈ 26.55 ly'), findsOneWidget);
      expect(inRange('≈ 28.39 ly'), findsOneWidget);
      expect(inRange('32 ly'), findsOneWidget);
      expect(inRange('≈ 29.4 ly'), findsOneWidget);
      expect(
        tester.widget<Text>(inRange('≈ 29.4 ly')).style!.fontWeight,
        FontWeight.w800,
      );
      final panel = find.byKey(const ValueKey('frameshift-exploration'));
      expect(
        tester.getTopLeft(panel).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(range).dy),
      );
      final edsm = find.text('EDSM only lists 8 of 10 bodies for this system.');
      final visited = find.text(
        'You last visited on ${formatDate(visit)} at ${formatClock(visit)}.',
      );
      expect(find.text('Last visit'), findsNothing);
      expect(find.text('This is your first visit.'), findsNothing);
      expect(tester.getTopLeft(visited).dx, tester.getTopLeft(edsm).dx);
      for (final label in [
        'Estimated value',
        'FSS scan',
        'Still to map',
        'Bio signals left',
      ]) {
        expect(
          tester.getTopLeft(visited).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.text(label)).dy + EdnaTheme.ruleSpace,
          ),
        );
      }
      expect(find.text('≈ ${formatCredits(1234567)}'), findsOneWidget);
      expect(find.text('Fully scanned'), findsOneWidget);
      for (final n in ['2', '3']) {
        expect(
          find.descendant(of: panel, matching: find.text(n)),
          findsOneWidget,
        );
      }
      mirror(sections, fuel: 10);
      await tester.pump();
      expect(inRange('≈ 30.77 ly'), findsOneWidget);
      expect(find.text('Alpha Test'), findsNWidgets(2));
      expect(find.text('5 ly'), findsOneWidget);
      expect(find.text(forecast), findsOneWidget);
      expect(
        find.textContaining('Its arrival star cannot be scooped.'),
        findsOneWidget,
      );

      mirror({
        ...sections,
        'hyperspace': {
          ...(sections['hyperspace']! as Map<String, Object?>),
          'nextScoopable': true,
        },
      });
      await tester.pump();
      expect(find.text(forecast), findsNothing);
      expect(find.text('Scoop fuel on arrival'), findsOneWidget);

      mirror({
        ...sections,
        'hyperspace': {
          ...(sections['hyperspace']! as Map<String, Object?>),
          'nextScoopable': null,
        },
      }, fuel: 10);
      await tester.pump();
      expect(find.text(forecast), findsNothing);

      mirror({
        ...sections,
        'hyperspace': {
          ...(sections['hyperspace']! as Map<String, Object?>),
          'starClass': 'N',
        },
      });
      await tester.pump();
      expect(find.text('Neutron Star'), findsOneWidget);
      expect(find.text('Not scoopable'), findsOneWidget);
      expect(find.text('Refuel as soon as possible'), findsOneWidget);

      mirror({...sections}..remove('hyperspace'), fuel: 20);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(FrameshiftView), findsNothing);
      expect(find.text('Discovery scan pending'), findsOneWidget);
    },
  );

  testWidgets('a long route keeps the active jump and its final stop visible', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 760);
    addTearDown(tester.view.reset);
    final leg = HyperspaceLeg(
      startedAt: DateTime.utc(2026, 12, 12),
      origin: 'Departure System',
      destination: 'Arrival System',
      originStarClass: 'G',
      distanceLy: 20,
      itinerary: [
        const RouteStop(
          system: 'Arrival System',
          starClass: 'K',
          x: 20,
          y: 0,
          z: 0,
        ),
        const RouteStop(
          system: 'Waypoint 1',
          starClass: 'N',
          x: 70,
          y: 0,
          z: 0,
        ),
        const RouteStop(
          system: 'Waypoint 2',
          starClass: 'H',
          x: 71,
          y: 0,
          z: 0,
        ),
        for (var i = 3; i <= 50; i++)
          RouteStop(system: 'Waypoint $i', x: 69 + i.toDouble(), y: 0, z: 0),
        const RouteStop(
          system: 'Final System',
          starClass: 'M',
          x: 120,
          y: 0,
          z: 0,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: FrameshiftView(
            leg: HyperspaceLeg.tryFromJson(leg.toJson())!,
            ship: const ShipLoadout(ship: 'krait_mkii', maxJumpRange: 40),
            status: Status.fromServer(
              online: true,
              flags: (1 << 30) | (1 << 19),
              flags2: 0,
              guiFocus: 0,
            ),
          ),
        ),
      ),
    );
    final rail = find.byType(FrameshiftRoute);
    Finder inRail(final Finder matching) =>
        find.descendant(of: rail, matching: matching);
    final summary = find.descendant(
      of: rail,
      matching: find.textContaining('more jumps'),
    );
    expect(tester.getTopLeft(rail).dx, greaterThan(400));
    expect(find.byKey(const ValueKey('frameshift-ship')), findsNothing);
    final rangePanel = find.byKey(const ValueKey('frameshift-range'));
    expect(find.text('Maximum'), findsOneWidget);
    expect(find.text('Current'), findsNothing);
    expect(find.text('Unknown'), findsNothing);
    expect(
      tester.getRect(rangePanel).right,
      lessThan(tester.getRect(rail).left),
    );
    final arrivalHeading = tester.getRect(find.text('Arrival'));
    final fuelDetail = tester.getRect(find.text('Fuel scoop'));
    final routeBounds = tester.getRect(rail);
    expect(arrivalHeading.right, closeTo(routeBounds.right, 1));
    expect(fuelDetail.right, closeTo(routeBounds.right, 1));
    expect(routeBounds.top, greaterThan(arrivalHeading.bottom));
    expect(
      routeBounds.bottom,
      lessThan(tester.getTopLeft(find.text('Refuel as soon as possible')).dy),
    );
    expect(inRail(find.text('52 jumps left')), findsOneWidget);
    final departure = inRail(find.text('Departure System'));
    final arrival = inRail(find.text('Arrival System'));
    final arrow = inRail(find.byIcon(Icons.arrow_downward));
    expect(
      tester.getCenter(arrow).dy,
      greaterThan(tester.getCenter(departure).dy),
    );
    expect(tester.getCenter(arrow).dy, lessThan(tester.getCenter(arrival).dy));
    expect(inRail(find.byIcon(Icons.flag_outlined)), findsNothing);
    final glyphs = tester.widgetList<BodyGlyph>(inRail(find.byType(BodyGlyph)));
    expect(
      glyphs.map((g) => g.subType),
      containsAll(['Neutron Star', 'Black Hole', 'M (Red dwarf) Star']),
    );
    final boost = inRail(find.byTooltip('Supercharge needed'));
    expect(boost, findsOneWidget);
    expect(tester.getCenter(boost).dy, tester.getCenter(arrival).dy);
    expect(
      tester.getCenter(boost).dx,
      greaterThan(tester.getCenter(arrival).dx),
    );
    expect(inRail(find.byTooltip('Scoopable')), findsNWidgets(3));
    expect(
      find.descendant(of: rail, matching: find.text('Departure System')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: rail, matching: find.text('Arrival System')),
      findsOneWidget,
    );
    expect(
      tester.getBottomLeft(summary).dy,
      lessThan(tester.getTopLeft(find.text('Final System')).dy),
    );
    final text = tester.widget<Text>(summary).data!;
    final hidden = int.parse(RegExp(r'\d+').firstMatch(text)!.group(0)!);
    final visible = find
        .descendant(of: rail, matching: find.textContaining('Waypoint '))
        .evaluate()
        .length;
    expect(hidden + visible, 50);

    tester.view.physicalSize = const Size(420, 690);
    await tester.pump();
    expect(
      tester.getRect(rangePanel).bottom,
      lessThanOrEqualTo(tester.getRect(rail).top),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Explore shares the tunnel at double speed in a ship and respects reduced motion',
    (tester) async {
      final oldStill = HudFx.still;
      final oldEnabled = HudFx.enabled.value;
      HudFx.still = false;
      HudFx.enabled.value = false;
      addTearDown(() {
        HudFx.enabled.value = oldEnabled;
        HudFx.still = oldStill;
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);

      final leg = HyperspaceLeg(
        startedAt: DateTime.utc(2026, 12, 12),
        origin: 'Outopps BT-U d2-9',
        destination: 'Outopps LO-K c8-0',
        distanceLy: 38,
        starClass: 'K',
      );
      GameStateMessage stateFor(HyperspaceLeg jump) => GameStateMessage(
        loading: false,
        running: true,
        status: Status.fromServer(
          online: true,
          flags: 1 << 30,
          flags2: 0,
          guiFocus: 0,
        ),
        journal: const {},
        sections: {'hyperspace': jump.toJson()},
      );
      final state = stateFor(leg);
      final session = SessionStorage()..applyServerState(state);
      final journal = PlayerJournal()..followServer(state);
      addTearDown(() {
        journal.followLocal();
        session.applyServerState(null);
      });

      Future<void> show({required final bool reduceMotion}) =>
          tester.pumpWidget(
            MaterialApp(
              theme: EdnaTheme.darkTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduceMotion),
                child: child!,
              ),
              home: const SurveyPage(),
            ),
          );

      Future<List<int>> frame() async => (await tester.runAsync(() async {
        final tunnel = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('frameshift-background')),
        );
        final image = await tunnel.toImage(pixelRatio: 0.25);
        try {
          return (await image.toByteData())!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }))!;

      await show(reduceMotion: false);
      final first = await frame();
      await tester.pump(const Duration(milliseconds: 520));
      final shipFrame = await frame();
      expect(shipFrame, isNot(orderedEquals(first)));

      session.applyServerState(
        stateFor(
          HyperspaceLeg(
            startedAt: leg.startedAt.add(const Duration(minutes: 1)),
            destination: leg.destination,
            carrier: const CarrierTransit(label: 'Carrier'),
          ),
        ),
      );
      await show(reduceMotion: false);
      await tester.pump(const Duration(milliseconds: 1040));
      expect(await frame(), orderedEquals(shipFrame));

      await show(reduceMotion: true);
      final still = await frame();
      await tester.pump(const Duration(milliseconds: 520));
      expect(await frame(), orderedEquals(still));
    },
  );

  test('arrival ends the hyperspace record', () {
    final time = DateTime.now().toUtc();
    final tracker = HyperspaceTracker();
    HyperspaceLeg? resolve(final PlayerJournalStartJumpEventRecord start) =>
        HyperspaceLeg.fromJournal(start, route: const NavRoute());
    tracker.apply(_start(time), resolve);
    expect(
      tracker.apply(
        _event('FSDJump', time.add(const Duration(seconds: 19)), _arrival),
        resolve,
      ),
      isTrue,
    );
    expect(tracker.jump, isNull);
  });

  test('a jump is estimated to arrive 18 seconds after StartJump', () {
    final start = DateTime.utc(2026, 12, 18, 12);
    final leg = HyperspaceLeg(startedAt: start, destination: 'Sol');
    expect(leg.timeLeft(start), hyperspaceJumpDuration);
    expect(
      leg.timeLeft(start.add(const Duration(seconds: 10))),
      const Duration(seconds: 8),
    );
    expect(leg.timeLeft(start.add(const Duration(minutes: 1))), Duration.zero);
  });
}
