import 'package:edna/network/protocol.dart';
import 'package:edna/status/wing_page.dart';
import 'package:edna/wing/wing_model.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

PlayerJournalEventRecord ev(final String name, [Map<String, Object?>? f]) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-07T10:00:00Z',
      'event': name,
      ...?f,
    });

void main() {
  test('wing is tracked from the journal', () {
    final t = WingTracker();
    expect(t.apply(ev('WingAdd', {'Name': 'X'})), isTrue);
    t.clear();
    expect(t.wing, isNull);
    t.apply(
      ev('WingJoin', {
        'Others': ['A', 'B'],
      }),
    );
    t.apply(ev('WingInvite', {'Name': 'C'}));
    t.apply(ev('WingAdd', {'Name': 'C'}));
    t.apply(
      ev('ReceiveText', {'Channel': 'wing', 'From': 'A', 'Message': 'o7'}),
    );
    t.apply(
      ev('ReceiveText', {'Channel': 'local', 'From': 'Z', 'Message': 'hi'}),
    );
    final w = t.wing!;
    expect(w.members, ['A', 'B', 'C']);
    expect(w.invited, isEmpty);
    expect(w.activity.map((e) => e.kind), ['invited', 'joined', 'message']);
    final back = Wing.tryFromJson(w.toJson())!;
    expect(back.members, w.members);
    expect(back.activity.last.text, 'o7');
    t.apply(ev('WingLeave'));
    expect(t.wing, isNull);
  });

  test('wing is carried by the game state message', () {
    final msg = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      wing: const Wing(members: ['A']).toJson(),
    );
    expect(GameStateMessage.tryDecode(msg.encode())!.wing!['members'], ['A']);
  });

  testWidgets('wing view lists members', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WingView(wing: Wing(members: ['Alice'])),
        ),
      ),
    );
    expect(find.text('CMDR Alice'), findsOneWidget);
  });
}
