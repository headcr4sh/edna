import 'dart:convert';

import 'package:edna/missions/mission_model.dart';
import 'package:edna/missions/mission_tracker.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/missions_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> accepted(
  final int id, {
  final String expiry = '2026-12-09T12:00:00Z',
  final String system = 'Shinrarta Dezhra',
}) => {
  'timestamp': '2026-12-08T12:00:00Z',
  'event': 'MissionAccepted',
  'Faction': 'Pilots Federation',
  'Name': 'Mission_Delivery_name',
  'LocalisedName': 'Deliver 12 units of Gold',
  'Commodity': r'$Gold_Name;',
  'Commodity_Localised': 'Gold',
  'Count': 12,
  'DestinationSystem': system,
  'DestinationStation': 'Jameson Memorial',
  'Expiry': expiry,
  'Wing': false,
  'Reward': 250000,
  'MissionID': id,
};

void main() {
  group('MissionTracker', () {
    late MissionTracker tracker;
    setUp(() {
      tracker = MissionTracker()
        ..apply({
          'timestamp': '2026-12-08T11:00:00Z',
          'event': 'Docked',
          'StarSystem': 'Sol',
          'StationName': 'Abraham Lincoln',
        });
    });

    test('accepting adds a mission with where it was taken', () {
      expect(tracker.apply(accepted(1)), isTrue);
      final m = tracker.missions.single;
      expect(m.title, 'Deliver 12 units of Gold');
      expect(m.originSystem, 'Sol');
      expect(m.originStation, 'Abraham Lincoln');
      expect(m.commodity, 'Gold');
      expect(m.count, 12);
      expect(m.reward, 250000);
      expect(m.expiry, DateTime.utc(2026, 12, 9, 12));
    });

    test('sorted by expiry', () {
      tracker
        ..apply(accepted(1, expiry: '2026-12-10T00:00:00Z'))
        ..apply(accepted(2, expiry: '2026-12-09T00:00:00Z'));
      expect(tracker.missions.map((m) => m.id), [2, 1]);
    });

    test('redirect, cargo depot, fail, complete, abandon', () {
      tracker
        ..apply(accepted(1))
        ..apply(accepted(2))
        ..apply(accepted(3));
      tracker.apply({
        'event': 'MissionRedirected',
        'MissionID': 1,
        'NewDestinationSystem': 'Sol',
        'NewDestinationStation': 'Abraham Lincoln',
      });
      tracker.apply({
        'event': 'CargoDepot',
        'MissionID': 1,
        'ItemsDelivered': 5,
        'TotalItemsToDeliver': 12,
      });
      var m = tracker.missions.firstWhere((m) => m.id == 1);
      expect(m.redirected, isTrue);
      expect(m.destinationSystem, 'Sol');
      expect(m.delivered, 5);

      tracker.apply({'event': 'MissionFailed', 'MissionID': 2});
      m = tracker.missions.firstWhere((m) => m.id == 2);
      expect(m.state, MissionState.failed);

      expect(
        tracker.apply({'event': 'MissionCompleted', 'MissionID': 1}),
        isTrue,
      );
      expect(
        tracker.apply({'event': 'MissionAbandoned', 'MissionID': 3}),
        isTrue,
      );
      expect(tracker.missions.map((m) => m.id), [2]);
      expect(
        tracker.apply({'event': 'MissionAbandoned', 'MissionID': 9}),
        isFalse,
      );
    });

    test('Missions at login prunes stale ones and adds unknown ones', () {
      tracker
        ..apply(accepted(1))
        ..apply(accepted(2));
      tracker.apply({
        'timestamp': '2026-12-08T13:00:00Z',
        'event': 'Missions',
        'Active': [
          {'MissionID': 1, 'Name': 'Mission_Delivery_name', 'Expires': 3600},
          {
            'MissionID': 7,
            'Name': 'Mission_Massacre_Conflict_name',
            'Expires': 7200,
          },
        ],
        'Failed': [],
        'Complete': [],
      });
      final ids = tracker.missions.map((m) => m.id).toList();
      expect(ids, [1, 7]);
      expect(tracker.missions.first.expiry, DateTime.utc(2026, 12, 8, 14));
      expect(tracker.missions.last.title, 'Massacre Conflict');
      // What was known stays known.
      expect(tracker.missions.first.reward, 250000);
    });

    test('JSON round trip', () {
      tracker
        ..apply(accepted(1))
        ..apply({'event': 'MissionFailed', 'MissionID': 1});
      final json = jsonDecode(
        jsonEncode([for (final m in tracker.missions) m.toJson()]),
      );
      final back = Mission.listFromJson(json);
      expect(back.single.toJson(), tracker.missions.single.toJson());
      expect(back.single.state, MissionState.failed);
    });
  });

  test('formatRemaining', () {
    expect(
      formatRemaining(const Duration(days: 2, hours: 4, minutes: 3)),
      '2d 4h',
    );
    expect(formatRemaining(const Duration(hours: 3, minutes: 12)), '3h 12m');
    expect(formatRemaining(const Duration(minutes: 12, seconds: 5)), '12m 05s');
    expect(formatRemaining(Duration.zero), isNull);
    expect(formatRemaining(const Duration(seconds: -5)), isNull);
  });

  group('StateSections', () {
    GameStateMessage state(final Map<String, Object?> sections) =>
        GameStateMessage(
          loading: false,
          running: true,
          status: Status.fromServer(
            online: true,
            flags: 0,
            flags2: 0,
            guiFocus: 0,
          ),
          journal: const {},
          sections: sections,
        );

    test('round trip through the game state', () {
      Object? got = 'untouched';
      final sections = StateSections()
        ..register(
          StateSection(
            name: 'missions',
            produce: () => [
              {'id': 1},
            ],
            apply: (json) => got = json,
          ),
        )
        ..register(
          StateSection(name: 'empty', produce: () => null, apply: (_) {}),
        );
      final produced = sections.produceAll();
      expect(produced.keys, ['missions']);
      final decoded = GameStateMessage.tryDecode(state(produced).encode())!;
      sections.applyAll(decoded.sections);
      expect(got, [
        {'id': 1},
      ]);
    });

    test('an old server without sections still decodes; blocks get null', () {
      final old = jsonDecode(state(const {}).encode()) as Map<String, Object?>;
      expect(old.containsKey('sections'), isFalse);
      final decoded = GameStateMessage.tryDecode(jsonEncode(old))!;
      expect(decoded.sections, isEmpty);
      Object? got = 'untouched';
      StateSections()
        ..register(
          StateSection(name: 'x', produce: () => 1, apply: (j) => got = j),
        )
        ..applyAll(decoded.sections);
      expect(got, isNull);
    });
  });

  testWidgets('MissionsView groups by destination and counts down', (
    tester,
  ) async {
    final shown = <String>[];
    final tracker = MissionTracker()
      ..apply(accepted(1, expiry: '2026-12-08T12:30:00Z'))
      ..apply(accepted(2, system: 'Sol'))
      ..apply({'event': 'MissionFailed', 'MissionID': 2});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MissionsView(
            missions: tracker.missions,
            now: () => DateTime.utc(2026, 12, 8, 12),
            onShowSystem: shown.add,
          ),
        ),
      ),
    );
    expect(find.text('Shinrarta Dezhra'), findsOneWidget);
    expect(find.text('Sol'), findsOneWidget);
    expect(find.text('30m 00s'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.text('250,000 CR'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('show-Sol')));
    expect(shown, ['Sol']);
    // The ticker.
    await tester.pumpWidget(const SizedBox());
  });
}
