import 'dart:async';

import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/hyperspace_tracker.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/frameshift_view.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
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
  'StarPos': [0, 0, 0],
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
          _event('NavRoute', time, {
            'Route': [_departure, _arrival],
          }),
        )
        ..add(
          _event('Loadout', time, {
            'Ship': 'SideWinder',
            'FuelCapacity': {'Main': 32},
            'Modules': [
              {
                'Slot': 'Slot01_Size1',
                'Item': 'int_fuelscoop_size1_class5',
                'On': true,
              },
            ],
          }),
        )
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
      expect(find.text('Sol'), findsOneWidget);
      expect(find.text('Alpha Test'), findsOneWidget);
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
      expect(find.text('Alpha Test'), findsOneWidget);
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

      mirror(sections);
      await tester.pump();
      expect(find.text('Alpha Test'), findsOneWidget);
      expect(find.text('5 ly'), findsOneWidget);
      expect(find.text('Scoop fuel on arrival'), findsOneWidget);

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
