import 'package:edna/input/game_action.dart';
import 'package:edna/input/x52_display.dart' show X52Mode;
import 'package:edna/input/x52_mode.dart';
import 'package:edna/input/x52_mode_actions.dart';
import 'package:edna/player_journal/status.dart' show GuiFocus, Status;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_test/flutter_test.dart';

const _ship = 0x01000000;
const _srv = 0x04000000;
const _analysis = 0x08000000;

Status _status(
  final int flags, {
  final GuiFocus focus = GuiFocus.noFocus,
  final int flags2 = 0,
}) => Status.fromServer(
  online: true,
  flags: flags,
  flags2: flags2,
  guiFocus: focus.index,
);

class _Selector extends X52ModeSelector {
  X52Mode? _now;

  @override
  X52Mode? get mode => _now;

  void turn(final X52Mode? mode) {
    _now = mode;
    notifyListeners();
  }
}

/// The game: a key press changes the status as it would.
class _Game extends ChangeNotifier {
  _Game(this.status);

  Status status;
  final List<GameAction> pressed = [];

  /// Keys the game ignores.
  Set<GameAction> ignored = {};

  Future<void> press(final GameAction action) async {
    pressed.add(action);
    if (ignored.contains(action)) return;
    final analysis = status.hudInAnalysisMode;
    final base = status.flags & ~_analysis;
    status = switch (action) {
      GameAction.cockpitMode || GameAction.srvCockpitMode => _status(
        analysis ? base : base | _analysis,
        focus: status.guiFocus,
      ),
      GameAction.fssEnter => _status(status.flags, focus: GuiFocus.fssMode),
      GameAction.fssQuit => _status(status.flags),
      _ => status,
    };
    notifyListeners();
  }
}

void main() {
  group('x52NextPress', () {
    test('presses the toggles only while the state differs', () {
      expect(
        x52NextPress(X52ModeAction.combat, _status(_ship | _analysis)),
        GameAction.cockpitMode,
      );
      expect(x52NextPress(X52ModeAction.combat, _status(_ship)), isNull);
      expect(
        x52NextPress(X52ModeAction.analysis, _status(_ship)),
        GameAction.cockpitMode,
      );
      expect(
        x52NextPress(X52ModeAction.analysis, _status(_ship | _analysis)),
        isNull,
      );
      expect(x52NextPress(X52ModeAction.none, _status(_ship)), isNull);
    });

    test('opens the FSS from analysis mode and closes it first', () {
      expect(
        x52NextPress(X52ModeAction.fss, _status(_ship)),
        GameAction.cockpitMode,
      );
      expect(
        x52NextPress(X52ModeAction.fss, _status(_ship | _analysis)),
        GameAction.fssEnter,
      );
      final fss = _status(_ship | _analysis, focus: GuiFocus.fssMode);
      expect(x52NextPress(X52ModeAction.fss, fss), isNull);
      expect(x52NextPress(X52ModeAction.combat, fss), GameAction.fssQuit);
      expect(x52NextPress(X52ModeAction.analysis, fss), GameAction.fssQuit);
    });

    test('uses the key of the SRV there, which has no FSS', () {
      expect(
        x52NextPress(X52ModeAction.analysis, _status(_srv)),
        GameAction.srvCockpitMode,
      );
      expect(x52NextPress(X52ModeAction.fss, _status(_srv)), isNull);
    });

    test('does nothing on foot, in panels and maps, or without a game', () {
      expect(
        x52NextPress(X52ModeAction.analysis, _status(0, flags2: 1)),
        isNull,
      );
      expect(
        x52NextPress(
          X52ModeAction.analysis,
          _status(_ship, focus: GuiFocus.galaxyMap),
        ),
        isNull,
      );
      expect(x52NextPress(X52ModeAction.analysis, _status(0)), isNull);
    });
  });

  group('X52ModeActions', () {
    late _Selector selector;
    late _Game game;

    X52ModeActions actions(final Map<X52Mode, X52ModeAction> chosen) =>
        X52ModeActions(
          selector: selector,
          status: () => game.status,
          statusChanges: game,
          press: game.press,
          actionOf: (final mode) => chosen[mode] ?? X52ModeAction.none,
        )..configure(enabled: true);

    setUp(() {
      selector = _Selector().._now = X52Mode.three;
      game = _Game(_status(_ship | _analysis));
    });

    test('passing mode 2 on the way to mode 1 sets only mode 1', () {
      fakeAsync((final async) {
        actions({
          X52Mode.one: X52ModeAction.combat,
          X52Mode.two: X52ModeAction.fss,
        });
        selector.turn(X52Mode.two);
        async.elapse(const Duration(milliseconds: 100));
        selector.turn(X52Mode.one);
        async.elapse(const Duration(seconds: 5));
        expect(game.pressed, [GameAction.cockpitMode]);
        expect(game.status.hudInCombatMode, isTrue);
      });
    });

    test('mode 2 is set once the wheel rests there', () {
      fakeAsync((final async) {
        actions({X52Mode.two: X52ModeAction.fss});
        selector.turn(X52Mode.two);
        async.elapse(const Duration(milliseconds: 250));
        expect(game.pressed, isEmpty);
        async.elapse(const Duration(milliseconds: 100));
        expect(game.pressed, [GameAction.fssEnter]);
      });
    });

    test('closes the FSS, then switches to combat mode', () {
      fakeAsync((final async) {
        game.status = _status(_ship | _analysis, focus: GuiFocus.fssMode);
        actions({X52Mode.one: X52ModeAction.combat});
        selector.turn(X52Mode.one);
        async.flushMicrotasks();
        expect(game.pressed, [GameAction.fssQuit, GameAction.cockpitMode]);
        expect(game.status.hudInCombatMode, isTrue);
      });
    });

    test('a key the game ignores is pressed once', () {
      fakeAsync((final async) {
        game.ignored = {GameAction.cockpitMode};
        actions({X52Mode.one: X52ModeAction.combat});
        selector.turn(X52Mode.one);
        async.elapse(const Duration(seconds: 10));
        expect(game.pressed, [GameAction.cockpitMode]);
      });
    });

    test('waits for the answer through news which change nothing', () {
      fakeAsync((final async) {
        game.status = _status(_ship);
        actions({X52Mode.one: X52ModeAction.fss});
        game.ignored = {GameAction.cockpitMode};
        selector.turn(X52Mode.one);
        // A journal event, say: the status is as it was.
        game.notifyListeners();
        expect(game.pressed, [GameAction.cockpitMode]);
        // The game answers late, but in time.
        async.elapse(const Duration(seconds: 1));
        game.status = _status(_ship | _analysis);
        game.notifyListeners();
        expect(game.pressed, [GameAction.cockpitMode, GameAction.fssEnter]);
      });
    });

    test('plugging the stick in sets nothing', () {
      fakeAsync((final async) {
        selector._now = null;
        actions({X52Mode.one: X52ModeAction.combat});
        selector.turn(X52Mode.one);
        async.elapse(const Duration(seconds: 1));
        expect(game.pressed, isEmpty);
      });
    });
  });
}
