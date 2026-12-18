import 'package:edna/input/game_action.dart';
import 'package:edna/input/x52_display.dart' show X52Mode;
import 'package:edna/input/x52_mode.dart';
import 'package:edna/input/x52_mode_actions.dart';
import 'package:edna/player_journal/status.dart' show GuiFocus, Status;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_test/flutter_test.dart';

const _supercruise = 0x00000010;
const _ship = 0x01000000;
const _srv = 0x04000000;
const _analysis = 0x08000000;
const _jump = 0x40000000;
const _onFoot = 0x00000001;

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
  bool running = true;
  final List<GameAction> pressed = [];

  /// Keys the game ignores.
  Set<GameAction> ignored = {};

  /// The player is somewhere else now, or pressed a key of the game.
  void become(final Status status) {
    this.status = status;
    notifyListeners();
  }

  Future<void> press(final GameAction action) async {
    pressed.add(action);
    if (ignored.contains(action)) return;
    final analysis = status.hudInAnalysisMode;
    final base = status.flags & ~_analysis;
    become(switch (action) {
      GameAction.cockpitMode || GameAction.srvCockpitMode => _status(
        analysis ? base : base | _analysis,
        focus: status.guiFocus,
      ),
      GameAction.fssEnter => _status(status.flags, focus: GuiFocus.fssMode),
      GameAction.fssQuit => _status(status.flags),
      _ => status,
    });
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

    test('opens the FSS in supercruise, from analysis mode', () {
      expect(
        x52NextPress(X52ModeAction.fss, _status(_ship | _supercruise)),
        GameAction.cockpitMode,
      );
      expect(
        x52NextPress(
          X52ModeAction.fss,
          _status(_ship | _supercruise | _analysis),
        ),
        GameAction.fssEnter,
      );
      // Outside supercruise: analysis mode, as near as it gets.
      expect(
        x52NextPress(X52ModeAction.fss, _status(_ship)),
        GameAction.cockpitMode,
      );
      expect(
        x52NextPress(X52ModeAction.fss, _status(_ship | _analysis)),
        isNull,
      );
    });

    test('closes the FSS first', () {
      final fss = _status(
        _ship | _supercruise | _analysis,
        focus: GuiFocus.fssMode,
      );
      expect(x52NextPress(X52ModeAction.fss, fss), isNull);
      expect(x52NextPress(X52ModeAction.combat, fss), GameAction.fssQuit);
      expect(x52NextPress(X52ModeAction.analysis, fss), GameAction.fssQuit);
    });

    test('uses the key of the SRV there, which has no FSS', () {
      expect(
        x52NextPress(X52ModeAction.analysis, _status(_srv)),
        GameAction.srvCockpitMode,
      );
      expect(
        x52NextPress(X52ModeAction.fss, _status(_srv)),
        GameAction.srvCockpitMode,
      );
      expect(
        x52NextPress(X52ModeAction.fss, _status(_srv | _analysis)),
        isNull,
      );
    });

    test('presses nothing on foot, in panels and maps, in a jump', () {
      for (final status in [
        _status(0, flags2: _onFoot),
        _status(_ship, focus: GuiFocus.galaxyMap),
        _status(_ship | _jump),
        _status(0),
      ]) {
        expect(x52CanPress(status), isFalse);
        expect(x52NextPress(X52ModeAction.analysis, status), isNull);
      }
    });
  });

  group('X52ModeActions', () {
    late _Selector selector;
    late _Game game;

    X52ModeActions actions(final Map<X52Mode, X52ModeAction> chosen) =>
        X52ModeActions(
          selector: selector,
          status: () => game.status,
          running: () => game.running,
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
          X52Mode.two: X52ModeAction.analysis,
        });
        async.elapse(const Duration(seconds: 1));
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
        game.status = _status(_ship | _supercruise | _analysis);
        actions({X52Mode.two: X52ModeAction.fss});
        async.elapse(const Duration(seconds: 1));
        selector.turn(X52Mode.two);
        async.elapse(const Duration(milliseconds: 250));
        expect(game.pressed, isEmpty);
        async.elapse(const Duration(milliseconds: 100));
        expect(game.pressed, [GameAction.fssEnter]);
      });
    });

    test('the mode selected at the start is set', () {
      fakeAsync((final async) {
        actions({X52Mode.three: X52ModeAction.combat});
        async.elapse(const Duration(milliseconds: 300));
        expect(game.pressed, [GameAction.cockpitMode]);
      });
    });

    test('closes the FSS, then switches to combat mode', () {
      fakeAsync((final async) {
        game.status = _status(
          _ship | _supercruise | _analysis,
          focus: GuiFocus.fssMode,
        );
        actions({X52Mode.one: X52ModeAction.combat});
        async.elapse(const Duration(seconds: 1));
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
        async.elapse(const Duration(seconds: 1));
        selector.turn(X52Mode.one);
        async.elapse(const Duration(seconds: 10));
        expect(game.pressed, [GameAction.cockpitMode]);
      });
    });

    test('waits for the answer through news which change nothing', () {
      fakeAsync((final async) {
        game.status = _status(_ship | _supercruise);
        actions({X52Mode.one: X52ModeAction.fss});
        async.elapse(const Duration(seconds: 1));
        game.ignored = {GameAction.cockpitMode};
        selector.turn(X52Mode.one);
        // A journal event, say: the status is as it was.
        game.notifyListeners();
        expect(game.pressed, [GameAction.cockpitMode]);
        // The game answers late, but in time.
        async.elapse(const Duration(seconds: 1));
        game.become(_status(_ship | _supercruise | _analysis));
        expect(game.pressed, [GameAction.cockpitMode, GameAction.fssEnter]);
      });
    });

    test('sets the mode on boarding the ship, not on foot', () {
      fakeAsync((final async) {
        game.status = _status(0, flags2: _onFoot);
        actions({X52Mode.one: X52ModeAction.analysis});
        async.elapse(const Duration(seconds: 1));
        selector.turn(X52Mode.one);
        async.elapse(const Duration(seconds: 5));
        expect(game.pressed, isEmpty);
        game.become(_status(_ship));
        expect(game.pressed, [GameAction.cockpitMode]);
        expect(game.status.hudInAnalysisMode, isTrue);
      });
    });

    test('opens the FSS on entering supercruise, after each jump', () {
      fakeAsync((final async) {
        game.status = _status(_ship);
        actions({X52Mode.one: X52ModeAction.fss});
        async.elapse(const Duration(seconds: 1));
        selector.turn(X52Mode.one);
        expect(game.pressed, [GameAction.cockpitMode], reason: 'analysis');
        game.become(_status(_ship | _analysis | _supercruise));
        expect(game.pressed.last, GameAction.fssEnter);
        // A jump: the FSS closes; it opens again on arrival.
        game.become(_status(_ship | _analysis | _supercruise | _jump));
        game.become(_status(_ship | _analysis | _supercruise));
        expect(game.pressed, [
          GameAction.cockpitMode,
          GameAction.fssEnter,
          GameAction.fssEnter,
        ]);
      });
    });

    test('what the player sets with the keys of the game stands', () {
      fakeAsync((final async) {
        game.status = _status(_ship | _supercruise | _analysis);
        actions({X52Mode.one: X52ModeAction.fss});
        async.elapse(const Duration(seconds: 1));
        selector.turn(X52Mode.one);
        expect(game.pressed, [GameAction.fssEnter]);
        // The player closes the FSS and switches to combat mode.
        game.become(_status(_ship | _supercruise | _analysis));
        game.become(_status(_ship | _supercruise));
        async.elapse(const Duration(seconds: 5));
        expect(game.pressed, [GameAction.fssEnter]);
      });
    });

    test('presses nothing while the game does not run', () {
      fakeAsync((final async) {
        game.running = false;
        actions({X52Mode.one: X52ModeAction.combat});
        async.elapse(const Duration(seconds: 1));
        selector.turn(X52Mode.one);
        expect(game.pressed, isEmpty);
        game
          ..running = true
          ..notifyListeners();
        expect(game.pressed, [GameAction.cockpitMode]);
      });
    });
  });
}
