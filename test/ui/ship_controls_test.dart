import 'package:edna/app_mode.dart';
import 'package:edna/input/action_emitter.dart';
import 'package:edna/input/edna_actions.dart';
import 'package:edna/input/game_action.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/ship_controls_page.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Transport implements ActionTransport {
  @override
  bool isConnected = true;
  @override
  Listenable? get changes => ChangeNotifier();
  final List<GameAction> sent = [];
  @override
  Future<void> send(final GameAction action) async => sent.add(action);
}

const _inMainShip = 0x01000000;
const _docked = 0x1;
const _lightsOn = 0x100;

void serverSays(final int flags) {
  final state = GameStateMessage(
    loading: false,
    running: true,
    status: Status.fromServer(
      online: true,
      flags: flags,
      flags2: 0,
      guiFocus: 0,
    ),
    journal: const {},
  );
  PlayerJournal().followServer(state);
  SessionStorage().applyServerState(state);
  EdnaActions().observeStatus(state.status);
}

void main() {
  late _Transport transport;

  // The singleton starts a timer; not inside the fake async of a widget test.
  setUpAll(() => PlayerJournal());

  setUp(() {
    transport = _Transport();
    EdnaActions().configure(EdnaAppMode.client, transport: transport);
  });

  Future<void> pump(final WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ShipControlsPage())),
    );
    await tester.pump();
  }

  Finder switchOf(final String title) => find.descendant(
    of: find.byKey(ValueKey('control-$title')),
    matching: find.byType(Switch),
  );

  testWidgets('docked: the controls which do nothing there are disabled', (
    tester,
  ) async {
    serverSays(_inMainShip | _docked);
    await pump(tester);
    for (final title in ['LANDING GEAR', 'NIGHT VISION', 'SUPERCRUISE']) {
      final sw = tester.widget<Switch>(switchOf(title));
      expect(sw.onChanged, isNull, reason: '$title is disabled while docked');
    }
    // The lights work in a station.
    final lights = tester.widget<Switch>(switchOf('SHIP LIGHTS'));
    expect(lights.onChanged, isNotNull);
  });

  testWidgets('in flight everything can be toggled', (tester) async {
    serverSays(_inMainShip);
    await pump(tester);
    for (final title in ['NIGHT VISION', 'SUPERCRUISE', 'LANDING GEAR']) {
      expect(tester.widget<Switch>(switchOf(title)).onChanged, isNotNull);
    }
  });

  testWidgets('toggling does not move the page', (tester) async {
    serverSays(_inMainShip);
    await pump(tester);
    final scrollable = find.byType(SingleChildScrollView);
    await tester.drag(scrollable, const Offset(0, -300));
    await tester.pump();
    final controller = tester
        .state<ScrollableState>(
          find
              .descendant(of: scrollable, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    final before = controller.pixels;
    expect(before, greaterThan(0));

    await tester.ensureVisible(switchOf('SHIP LIGHTS'));
    await tester.pump();
    final offset = controller.pixels;
    await tester.tap(switchOf('SHIP LIGHTS'));
    await tester.pump();
    expect(transport.sent, [GameAction.shipLights]);
    expect(controller.pixels, offset, reason: 'busy state keeps the scroll');
    // The server confirms.
    serverSays(_inMainShip | _lightsOn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.pixels, offset, reason: 'the confirmation keeps it too');
  });
}
