import 'package:edna/chat/commander_info.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/navigation.dart' show commsFilter, pageRequest;
import 'package:edna/network/protocol.dart';
import 'package:edna/status/wing_page.dart';
import 'package:edna/wing/wing_model.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:material_ui/material_ui.dart';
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

  test('wing symbols follow the order of joining', () {
    final joined = WingTracker()
      ..apply(
        ev('WingJoin', {
          'Others': ['A', 'B'],
        }),
      )
      ..apply(ev('WingAdd', {'Name': 'C'}));
    final w = Wing.tryFromJson(joined.wing!.toJson())!;
    expect(
      [w.symbolOf('A'), w.symbolOf('B'), w.symbolOf(), w.symbolOf('C')],
      [0, 1, 2, 3],
    );
    // The player started the wing: they came first.
    final started = WingTracker()..apply(ev('WingAdd', {'Name': 'X'}));
    expect([started.wing!.symbolOf(), started.wing!.symbolOf('X')], [0, 1]);
    // Joined before the log began: the order is not known.
    final unknown = WingTracker()..applyStatus(inWing: true);
    unknown.apply(ev('WingAdd', {'Name': 'Y'}));
    expect(unknown.wing!.symbolOf('Y'), isNull);
  });

  testWidgets('wing view shows the symbols, saying how they were chosen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WingView(wing: Wing(members: ['Alice', 'Bob'], ownPlace: 1)),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('wing-symbol-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('wing-symbol-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('wing-symbol-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('wing-symbols-note')), findsOneWidget);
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

  test('Status.json corrects the wing; not right after a wing event', () {
    final t = WingTracker();
    // Joined before the journal began: only the flag knows.
    expect(t.applyStatus(inWing: true), isTrue);
    expect(t.wing!.membersKnown, isFalse);
    expect(Wing.tryFromJson(t.wing!.toJson())!.membersKnown, isFalse);
    // The wing ended without WingLeave.
    expect(t.applyStatus(inWing: false), isTrue);
    expect(t.wing, isNull);

    final joined = DateTime.utc(2026, 12, 7, 10);
    t.apply(
      ev('WingJoin', {
        'Others': ['A'],
      }),
    );
    expect(t.wing!.membersKnown, isTrue);
    // The flag lags behind the journal.
    expect(
      t.applyStatus(inWing: false, now: joined.add(const Duration(seconds: 2))),
      isFalse,
    );
    expect(t.wing!.members, ['A']);
    expect(
      t.applyStatus(inWing: false, now: joined.add(const Duration(minutes: 1))),
      isTrue,
    );
  });

  test('decorated names in the wing channel are cleaned', () {
    final t = WingTracker()
      ..apply(
        ev('WingJoin', {
          'Others': ['Alice'],
        }),
      );
    t.apply(
      ev('ReceiveText', {
        'Channel': 'wing',
        'From': r'$cmdr_decorate:#name=Alice;',
        'From_Localised': 'CMDR Alice',
        'Message': 'o7',
      }),
    );
    expect(t.wing!.activity.last.name, 'Alice');
    expect(t.wing!.lastHeard('Alice'), DateTime.utc(2026, 12, 7, 10));
  });

  testWidgets('wing mates are linked to what EDSM knows about them', (
    tester,
  ) async {
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async => switch (kind) {
        DataKind.edsmCommanderPosition => {'system': 'Sol'},
        _ => {
          'ranksVerbose': {'Combat': 'Elite', 'Explore': 'Pioneer'},
        },
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WingView(
            directory: CommanderDirectory(data: data),
            wing: const Wing(members: ['Alice']),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Combat: Elite · Explore: Pioneer'), findsOneWidget);
    expect(find.byKey(const ValueKey('position-Alice')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('member-Alice')));
    await tester.pumpAndSettle();
    expect(find.text('Pioneer'), findsOneWidget);
    // Back on the wing page.
    await tester.tap(find.byKey(const ValueKey('commander-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-Alice')), findsOneWidget);
    expect(pageRequest.value, isNull);
    expect(commsFilter.value, isNull);
  });
}
