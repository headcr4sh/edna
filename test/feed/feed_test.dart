import 'dart:convert';

import 'package:edna/feed/feed_model.dart';
import 'package:edna/feed/feed_text.dart';
import 'package:edna/feed/feed_toasts.dart';
import 'package:edna/feed/feed_tracker.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/missions/mission_model.dart';
import 'package:edna/navigation.dart' show pageRequest;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  final String event, [
  final Map<String, Object?> fields = const {},
  final String at = '2026-12-08T12:00:00Z',
]) => {'timestamp': at, 'event': event, ...fields};

/// The one entry [json] makes, in English.
(FeedEntry, String) one(final Map<String, dynamic> json, {FeedTracker? t}) {
  final tracker = t ?? FeedTracker();
  expect(tracker.apply(json), isTrue, reason: '${json['event']}');
  final e = tracker.entries.last;
  return (e, feedText(e));
}

void main() {
  setUp(() => TrLocale.language = 'en');
  tearDown(() => TrLocale.language = 'en');

  group('catalogue', () {
    test('combat', () {
      var (e, text) = one(
        ev('Interdicted', {
          'Submitted': false,
          'Interdictor': 'Bob',
          'IsPlayer': true,
        }),
      );
      expect(text, 'Interdicted by Bob');
      expect(e.severity, FeedSeverity.danger);
      (e, text) = one(ev('Interdicted', {'Submitted': true}));
      expect(text, 'Submitted to the interdiction');
      (e, text) = one(ev('UnderAttack', {'Target': 'You'}));
      expect(text, 'Under attack');
      (e, text) = one(
        ev('Bounty', {'Target_Localised': 'Python', 'TotalReward': 120000}),
      );
      expect(text, 'Bounty on Python: 120,000 CR');
      expect(e.category, FeedCategory.combat);
    });

    test('a fight is one entry, not fifty', () {
      final t = FeedTracker();
      expect(t.apply(ev('UnderAttack')), isTrue);
      expect(t.apply(ev('UnderAttack', {}, '2026-12-08T12:00:10Z')), isFalse);
      expect(t.apply(ev('UnderAttack', {}, '2026-12-08T12:01:00Z')), isTrue);
      expect(t.apply(ev('HeatWarning')), isTrue);
      expect(t.apply(ev('HeatWarning', {}, '2026-12-08T12:00:05Z')), isFalse);
      expect(t.apply(ev('HeatDamage')), isTrue);
    });

    test('ship', () {
      expect(
        one(ev('HullDamage', {'Health': 0.5, 'PlayerPilot': true})).$2,
        'Hull at 50%',
      );
      expect(
        one(ev('HullDamage', {'Health': 0.2, 'PlayerPilot': true})).$1.severity,
        FeedSeverity.danger,
      );
      expect(
        FeedTracker().apply(ev('HullDamage', {'Health': 0.2, 'Fighter': true})),
        isFalse,
      );
      expect(one(ev('ShieldState', {'ShieldsUp': false})).$2, 'Shields down');
      expect(
        one(ev('ShieldState', {'ShieldsUp': true})).$2,
        'Shields are back up',
      );
      expect(one(ev('HeatWarning')).$2, 'Heat warning');
      expect(one(ev('HeatDamage')).$2, 'Taking heat damage');
      expect(one(ev('CockpitBreached')).$2, 'Cockpit breached');
      expect(
        one(ev('Died', {'KillerName': 'Bob'})).$2,
        'Ship destroyed by Bob',
      );
      expect(
        one(
          ev('Died', {
            'Killers': [
              {'Name': 'Wing A'},
            ],
          }),
        ).$2,
        'Ship destroyed by Wing A',
      );
      expect(one(ev('Died')).$2, 'Ship destroyed');
    });

    test('fuel full needs the size of the tank', () {
      final t = FeedTracker();
      expect(t.apply(ev('FuelScoop', {'Scooped': 5, 'Total': 32})), isFalse);
      t.apply(
        ev('Loadout', {
          'FuelCapacity': {'Main': 32, 'Reserve': 0.5},
        }),
      );
      expect(t.apply(ev('FuelScoop', {'Scooped': 5, 'Total': 20})), isFalse);
      expect(
        one(ev('FuelScoop', {'Scooped': 5, 'Total': 32}), t: t).$2,
        'Fuel tanks full',
      );
    });

    test('docking', () {
      expect(
        one(
          ev('DockingGranted', {
            'StationName': 'Jameson Memorial',
            'LandingPad': 12,
          }),
        ).$2,
        'Docking granted at Jameson Memorial, pad 12',
      );
      // Where the pad is, at a station whose layout EDDI knows.
      expect(
        one(
          ev('DockingGranted', {
            'StationName': 'Jameson Memorial',
            'StationType': 'Orbis',
            'LandingPad': 13,
          }),
        ).$2,
        "Docking granted at Jameson Memorial, pad 13, 9 o'clock mid",
      );
      expect(
        one(
          ev('DockingDenied', {
            'StationName': 'Jameson Memorial',
            'Reason': 'TooLarge',
          }),
        ).$2,
        'Docking denied at Jameson Memorial: ship too large',
      );
      expect(
        one(ev('DockingTimeout', {'StationName': 'Jameson Memorial'})).$2,
        'Docking request at Jameson Memorial timed out',
      );
    });

    test('missions', () {
      expect(
        one(
          ev('MissionAccepted', {
            'LocalisedName': 'Deliver gold',
            'MissionID': 1,
          }),
        ).$2,
        'Mission accepted: Deliver gold',
      );
      expect(
        one(
          ev('MissionCompleted', {
            'LocalisedName': 'Deliver gold',
            'Reward': 1000,
          }),
        ).$2,
        'Mission completed: Deliver gold (1,000 CR)',
      );
      expect(
        one(ev('MissionFailed', {'LocalisedName': 'Deliver gold'})).$2,
        'Mission failed: Deliver gold',
      );
      expect(
        one(
          ev('MissionRedirected', {
            'NewDestinationStation': 'Abraham Lincoln',
            'NewDestinationSystem': 'Sol',
          }),
        ).$2,
        'Mission redirected: hand in at Abraham Lincoln, Sol',
      );
    });

    test('a mission running out is told once', () {
      final t = FeedTracker();
      final now = DateTime.utc(2026, 12, 8, 12);
      final missions = [
        Mission(
          id: 1,
          name: 'm',
          title: 'Soon',
          expiry: now.add(const Duration(minutes: 40)),
        ),
        Mission(
          id: 2,
          name: 'm',
          title: 'Later',
          expiry: now.add(const Duration(hours: 3)),
        ),
        Mission(
          id: 3,
          name: 'm',
          title: 'Done',
          redirected: true,
          expiry: now.add(const Duration(minutes: 5)),
        ),
      ];
      expect(t.checkMissions(missions, now), isTrue);
      expect(t.entries.map(feedText), ['Mission expires in 40 min: Soon']);
      expect(
        t.checkMissions(missions, now.add(const Duration(minutes: 1))),
        isFalse,
      );
    });

    test('crime, commander, exploration, comms, carrier', () {
      expect(
        one(ev('CommitCrime', {'CrimeType': 'assault', 'Fine': 400})).$2,
        'Crime: Assault, fine 400 CR',
      );
      expect(
        one(ev('CommitCrime', {'CrimeType': 'murder', 'Bounty': 5000})).$2,
        'Crime: Murder, bounty 5,000 CR',
      );
      expect(
        one(ev('Promotion', {'Combat': 6})).$2,
        'Promoted: Combat Dangerous',
      );
      expect(
        one(
          ev('EngineerProgress', {
            'Engineer': 'Felicity Farseer',
            'Progress': 'Unlocked',
          }),
        ).$2,
        'Felicity Farseer: unlocked',
      );
      expect(
        one(
          ev('EngineerProgress', {'Engineer': 'Felicity Farseer', 'Rank': 3}),
        ).$2,
        'Felicity Farseer: grade 3',
      );
      expect(
        FeedTracker().apply(ev('EngineerProgress', {'Engineers': []})),
        isFalse,
      );
      expect(
        one(ev('FSSAllBodiesFound', {'SystemName': 'Sol', 'Count': 12})).$2,
        'All 12 bodies found in Sol',
      );
      expect(
        one(
          ev('SAAScanComplete', {
            'BodyName': 'Earth',
            'ProbesUsed': 5,
            'EfficiencyTarget': 7,
          }),
        ).$2,
        'Earth mapped with 5 probes, efficiently',
      );
      expect(
        one(
          ev('ReceiveText', {
            'Channel': 'player',
            'From': r'$cmdr_decorate:#name=Bob;',
            'Message': 'o7',
          }),
        ).$2,
        'CMDR Bob: o7',
      );
      expect(
        FeedTracker().apply(
          ev('ReceiveText', {'Channel': 'local', 'From': 'x', 'Message': 'y'}),
        ),
        isFalse,
      );
      expect(
        one(ev('CarrierJumpRequest', {'SystemName': 'Colonia'})).$2,
        'Carrier jump to Colonia requested',
      );
      final t = FeedTracker();
      final goal = {
        'CurrentGoals': [
          {'CGID': 7, 'Title': 'Build it', 'TierReached': 'Tier 1'},
        ],
      };
      expect(t.apply(ev('CommunityGoal', goal)), isFalse);
      (goal['CurrentGoals']! as List).first['TierReached'] = 'Tier 2';
      expect(
        one(ev('CommunityGoal', goal), t: t).$2,
        'Community goal Build it: tier 2 reached',
      );
    });

    test('announce all bodies once per visit, even across a replay', () {
      final t = FeedTracker();
      const system = 'Qiefoi HR-C d63';
      const address = 2176634029827;
      const scan = {'SystemName': system, 'SystemAddress': address, 'Count': 2};
      final complete = ev('FSSAllBodiesFound', scan);
      expect(t.apply(complete, replayed: true), isTrue);
      t.apply(ev('Scan', {'BodyName': '$system B'}));
      expect(
        t.apply(ev('FSSAllBodiesFound', scan, '2026-12-08T12:00:01Z')),
        isFalse,
      );
      expect(t.apply(complete), isFalse);
      t.apply(ev('Location', {'StarSystem': system, 'SystemAddress': address}));
      expect(
        t.apply(ev('FSSAllBodiesFound', scan, '2026-12-08T12:05:00Z')),
        isFalse,
      );
      expect(t.entries, hasLength(1));

      // No completion event in the intervening system.
      t.apply(
        ev('FSDJump', {'StarSystem': 'Sol', 'SystemAddress': 10477373803}),
      );
      t.apply(ev('FSDJump', {'StarSystem': system, 'SystemAddress': address}));
      expect(t.apply(complete), isTrue);
      expect(t.entries, hasLength(2));
      t.clear();
      expect(t.apply(complete), isTrue);
    });

    test('use the system address for completion and fall back to the name', () {
      final t = FeedTracker();
      const scan = {'SystemName': 'Sol', 'Count': 12};
      expect(
        t.apply(ev('FSSAllBodiesFound', {...scan, 'SystemAddress': 1})),
        isTrue,
      );
      expect(
        t.apply(ev('FSSAllBodiesFound', {...scan, 'SystemAddress': 2})),
        isTrue,
      );
      expect(t.apply(ev('FSSAllBodiesFound', scan)), isFalse);
      t.apply(ev('CarrierJump', {'StarSystem': 'Colonia'}));
      t.apply(ev('CarrierJump', {'StarSystem': 'Sol'}));
      expect(t.apply(ev('FSSAllBodiesFound', scan)), isTrue);
      expect(t.apply(ev('FSSAllBodiesFound', scan)), isFalse);
    });

    test('only live screenshots announce the body or system', () {
      final tracker = FeedTracker();
      final screenshot = ev('Screenshot', {
        'Filename': r'\ED_Pictures\Screenshot_0001.bmp',
        'System': 'Sol',
        'Body': 'Earth',
      });
      expect(tracker.apply(screenshot, replayed: true), isFalse);
      expect(tracker.entries, isEmpty);
      final (entry, text) = one(screenshot, t: tracker);
      expect(entry.category, FeedCategory.camera);
      expect(entry.args, {'location': 'Earth'});
      expect(text, 'Screenshot taken · Earth');
      expect(
        one(ev('Screenshot', {'System': 'Sol', 'Body': ''})).$2,
        'Screenshot taken · Sol',
      );
      expect(one(ev('Screenshot')).$2, 'Screenshot taken');
      TrLocale.language = 'de';
      expect(
        feedText(FeedEntry.tryFromJson(entry.toJson())!),
        'Screenshot aufgenommen · Earth',
      );
    });

    test('status flags make an entry when they come on', () {
      final t = FeedTracker();
      final now = DateTime.utc(2026);
      expect(
        t.applyStatus(
          inDanger: true,
          beingInterdicted: false,
          lowFuel: false,
          now: now,
        ),
        isTrue,
      );
      expect(
        t.applyStatus(
          inDanger: true,
          beingInterdicted: false,
          lowFuel: false,
          now: now,
        ),
        isFalse,
      );
      expect(
        t.applyStatus(
          inDanger: true,
          beingInterdicted: true,
          lowFuel: true,
          now: now,
        ),
        isTrue,
      );
      expect(t.entries.map(feedText), [
        'Danger',
        'Interdiction attempt',
        'Low fuel',
      ]);

      // A restart in the middle of it is no new danger.
      final next = FeedTracker()..restore(jsonDecode(jsonEncode(t.toJson())));
      bool status({required final bool inDanger}) => next.applyStatus(
        inDanger: inDanger,
        beingInterdicted: true,
        lowFuel: true,
        now: now.add(const Duration(hours: 1)),
      );
      expect(status(inDanger: true), isFalse);
      expect(next.entries, hasLength(3));
      status(inDanger: false);
      expect(status(inDanger: true), isTrue);
    });
  });

  test('a ring buffer of the newest entries; ids go on', () {
    final t = FeedTracker(capacity: 3);
    for (var i = 0; i < 5; i++) {
      t.apply(ev('CockpitBreached'));
    }
    expect(t.entries.map((e) => e.id), [3, 4, 5]);
    t.clear();
    t.apply(ev('CockpitBreached'));
    expect(t.entries.single.id, 6);
  });

  test('a German client reads German from the same entry', () {
    final t = FeedTracker()
      ..apply(
        ev('DockingDenied', {
          'StationName': 'Jameson Memorial',
          'Reason': 'NoSpace',
        }),
      );
    final entry = FeedEntry.tryFromJson(
      jsonDecode(jsonEncode(t.entries.single.toJson())),
    )!;
    expect(feedText(entry), 'Docking denied at Jameson Memorial: no free pad');
    TrLocale.language = 'de';
    expect(
      feedText(entry),
      'Andocken an Jameson Memorial verweigert: kein freier Landeplatz',
    );
  });

  testWidgets('toasts stay top center even while only a spinner is shown', (
    tester,
  ) async {
    final feed = ValueNotifier<List<FeedEntry>>(const []);
    final tracker = FeedTracker();
    Future<void> show(double width) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: width,
            child: FeedToasts(
              feed: feed,
              now: () => DateTime.utc(2026, 12, 8, 12),
              noToast: () => {},
              child: const SizedBox.square(dimension: 32),
            ),
          ),
        ),
      ),
    );
    await show(500);
    tracker.apply(ev('Screenshot'));
    feed.value = tracker.entries;
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(InkWell).first).topCenter,
      const Offset(250, 0),
    );
    await show(32);
    expect(tester.takeException(), isNull);
    await show(500);
    expect(find.text('Screenshot taken'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('toasts for news only, not for what was there', (tester) async {
    addTearDown(() => pageRequest.value = null);
    final now = DateTime.utc(2026, 12, 8, 12);
    final feed = ValueNotifier<List<FeedEntry>>(const []);
    final t = FeedTracker()..apply(ev('CockpitBreached'));
    feed.value = t.entries;
    final off = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedToasts(
            feed: feed,
            now: () => now,
            noToast: () => off,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    // Was there before: no news.
    expect(find.text('Cockpit breached'), findsNothing);
    t.apply(ev('ShieldState', {'ShieldsUp': false}));
    feed.value = t.entries;
    await tester.pump();
    expect(find.text('Shields down'), findsOneWidget);
    t.apply(ev('Screenshot'));
    feed.value = t.entries;
    await tester.pump();
    await tester.tap(find.text('Screenshot taken'));
    expect(pageRequest.value, 'gallery');
    off.add('camera');
    t.apply(ev('Screenshot'));
    feed.value = t.entries;
    await tester.pump();
    expect(find.text('Screenshot taken'), findsNothing);
    // Too old to be news.
    t.apply(ev('HeatWarning', {}, '2026-12-08T11:00:00Z'));
    feed.value = t.entries;
    await tester.pump();
    expect(find.text('Heat warning'), findsNothing);
    // These stay in the feed even with all combat and docking toasts enabled.
    t.applyStatus(
      inDanger: true,
      beingInterdicted: false,
      lowFuel: false,
      now: now,
    );
    t.apply(ev('DockingGranted', {'StationName': 'X', 'LandingPad': 1}));
    t.apply(ev('DockingDenied', {'StationName': 'X', 'Reason': 'NoSpace'}));
    t.apply(ev('DockingTimeout', {'StationName': 'X'}));
    feed.value = t.entries;
    await tester.pump();
    expect(find.text('Danger'), findsNothing);
    expect(find.textContaining('Docking'), findsNothing);
    expect(find.text('Shields down'), findsOneWidget);
    // Gone after a while.
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('Shields down'), findsNothing);
  });

  testWidgets('toasts stay for screen readers and are read out', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final feed = ValueNotifier<List<FeedEntry>>(const []);
    final t = FeedTracker();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(accessibleNavigation: true),
          child: FeedToasts(
            feed: feed,
            now: () => DateTime.utc(2026, 12, 8, 12),
            noToast: () => {},
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      t.apply(ev('ShieldState', {'ShieldsUp': i.isOdd}));
    }
    feed.value = t.entries;
    await tester.pump(const Duration(minutes: 1));
    // Not gone after a while, but still no more than the few shown.
    expect(find.text('Shields down'), findsOneWidget);
    expect(find.text('Shields are back up'), findsNWidgets(2));
    expect(
      tester.getSemantics(find.text('Shields down')),
      isSemantics(isLiveRegion: true),
    );
    handle.dispose();
  });

  testWidgets('converting screenshot toasts follow their own completion', (
    tester,
  ) async {
    final feed = ValueNotifier<List<FeedEntry>>(const []);
    final tracker = FeedTracker();
    void publish() {
      feed.value = FeedEntry.listFromJson(
        jsonDecode(jsonEncode(tracker.entries.map((e) => e.toJson()).toList())),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: FeedToasts(
          feed: feed,
          now: () => DateTime.utc(2026, 12, 8, 12),
          child: const SizedBox.expand(),
        ),
      ),
    );
    tracker.apply(
      ev('Screenshot', {'Body': 'Earth'}),
      convertingScreenshot: true,
    );
    tracker.apply(
      ev('Screenshot', {'Body': 'Mars'}),
      convertingScreenshot: true,
    );
    final (first, second) = (tracker.entries.first.id, tracker.entries.last.id);
    for (var i = 0; i < 4; i++) {
      tracker.apply(ev('ShieldState', {'ShieldsUp': true}));
    }
    publish();
    await tester.pump(const Duration(seconds: 12));
    final earth = find.text('Converting screenshot… · Earth');
    final mars = find.text('Converting screenshot… · Mars');
    expect(earth, findsOneWidget);
    expect(mars, findsOneWidget);

    expect(tracker.finishScreenshot(first), isTrue);
    publish();
    await tester.pump();
    expect(earth, findsNothing);
    expect(mars, findsOneWidget);
    expect(find.textContaining('Screenshot taken'), findsNothing);

    expect(tracker.finishScreenshot(second), isTrue);
    publish();
    await tester.pump();
    expect(mars, findsNothing);
    expect(tracker.entries.where((e) => e.kind == 'screenshot').length, 2);
  });
}
