import 'dart:async';

import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/hyperspace_tracker.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:edna/status/frameshift_route.dart';
import 'package:edna/status/frameshift_view.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/body_glyph.dart';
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
            'FuelCapacity': {'Main': 32},
            'Modules': [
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
      source.controller.add(_start(time.add(const Duration(seconds: 1))));
      await tester.pump();
      expect(find.byType(FrameshiftView), findsOneWidget);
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
                'Fuel': {'FuelMain': fuel},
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
      expect(inShip('95%'), findsOneWidget);
      expect(inShip('Last reported FSD integrity'), findsOneWidget);
      expect(inShip('91%'), findsOneWidget);
      expect(inShip('32 ly'), findsOneWidget);
      expect(inShip('1 supercharge since last report'), findsOneWidget);
      mirror(sections, fuel: 10);
      await tester.pump();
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
      expect(find.text('Honk!'), findsOneWidget);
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
    final shipPanel = find.byKey(const ValueKey('frameshift-ship'));
    expect(
      tester.getRect(shipPanel).right,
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
      tester.getRect(shipPanel).bottom,
      lessThanOrEqualTo(tester.getRect(rail).top),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Explore animates the tunnel with HUD effects switched off', (
    tester,
  ) async {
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
    final state = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(
        online: true,
        flags: 1 << 30,
        flags2: 0,
        guiFocus: 0,
      ),
      journal: const {},
      sections: {'hyperspace': leg.toJson()},
    );
    final session = SessionStorage()..applyServerState(state);
    final journal = PlayerJournal()..followServer(state);
    addTearDown(() {
      journal.followLocal();
      session.applyServerState(null);
    });

    Future<void> show({required final bool reduceMotion}) => tester.pumpWidget(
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
    expect(await frame(), isNot(orderedEquals(first)));

    await show(reduceMotion: true);
    final still = await frame();
    await tester.pump(const Duration(milliseconds: 520));
    expect(await frame(), orderedEquals(still));
  });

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
}
