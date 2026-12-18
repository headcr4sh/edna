import 'dart:async' show Timer, unawaited;

import 'package:edna/l10n/tr.dart';
import 'package:flutter/foundation.dart' show Listenable, debugPrint;

import '../app_settings.dart' show EdnaAppSettings;
import '../player_journal/player_journal.dart' show PlayerJournal;
import '../player_journal/status.dart' show GuiFocus, PlayerLocation, Status;
import '../status/session_storage.dart' show SessionStorage;
import 'edna_actions.dart' show EdnaActions;
import 'game_action.dart';
import 'x52_display.dart' show X52Mode;
import 'x52_mode.dart' show X52ModeSelector;

/// What the mode selector of the X52 sets in the game in a mode. The game
/// only knows toggles: E.D.N.A. presses them only while the status of the
/// ship or SRV differs from what is set, see [x52NextPress].
enum X52ModeAction {
  none,

  /// Combat mode of the cockpit, the FSS closed.
  combat,

  /// Analysis mode of the cockpit, the FSS closed.
  analysis,

  /// The Full Spectrum System Scanner: analysis mode, and the FSS open in
  /// supercruise, the only place it opens.
  fss;

  String get label => switch (this) {
    none => tr('Nothing'),
    combat => tr('Combat mode'),
    analysis => tr('Analysis mode'),
    fss => tr('FSS scanner'),
  };
}

/// Whether the cockpit keys can be pressed in [status]: at the controls of
/// a ship or SRV, with no panel or map open and not in a hyperspace jump.
/// Elsewhere they would do something else, or nothing.
bool x52CanPress(final Status status) =>
    (status.location == PlayerLocation.ship ||
        status.location == PlayerLocation.srv) &&
    !status.inHyperspace &&
    (status.guiFocus == GuiFocus.noFocus ||
        status.guiFocus == GuiFocus.fssMode);

/// The key to press next to get from [status] towards [target]; `null` if
/// there is none: as near as it gets here, or the keys cannot be pressed,
/// see [x52CanPress]. The SRV has a cockpit mode, with a key of its own,
/// but no FSS.
GameAction? x52NextPress(final X52ModeAction target, final Status status) {
  if (target == X52ModeAction.none || !x52CanPress(status)) return null;
  final srv = status.location == PlayerLocation.srv;
  final fss = status.guiFocus == GuiFocus.fssMode;
  final cockpitMode = srv ? GameAction.srvCockpitMode : GameAction.cockpitMode;
  return switch (target) {
    X52ModeAction.none => null,
    X52ModeAction.combat ||
    X52ModeAction.analysis when fss => GameAction.fssQuit,
    X52ModeAction.combat when status.hudInAnalysisMode => cockpitMode,
    X52ModeAction.analysis ||
    X52ModeAction.fss when status.hudInCombatMode => cockpitMode,
    X52ModeAction.fss when !srv && !fss && status.supercruise =>
      GameAction.fssEnter,
    _ => null,
  };
}

/// Where the player is, as far as it decides what can be set: E.D.N.A. sets
/// what the selector says again whenever this changes, e.g. on boarding
/// the ship or entering supercruise.
typedef _Situation = ({
  bool running,
  PlayerLocation location,
  bool supercruise,
  bool hyperspace,
  bool docked,
});

/// Sets what the player chose for the mode selected on the X52 (see
/// `EdnaAppSettings.x52ModeAction`): when the selector is turned to it, and
/// again whenever the situation of the player changes - and as soon as the
/// keys can be pressed, if they cannot at that moment. In between, what the
/// player sets with the keys of the game stands.
///
/// The selector is a wheel: on the way from mode 1 to mode 3 it passes
/// mode 2. The modes at the ends are set at once, mode 2 only once the
/// wheel rested there for [settle]. Each key is pressed at most once for a
/// turn or change, and only after the status answered the previous one,
/// within [answer]: a key the game ignores is not pressed again and again.
class X52ModeActions {
  X52ModeActions({
    final X52ModeSelector? selector,
    final Status Function()? status,
    final bool Function()? running,
    final Listenable? statusChanges,
    final Future<void> Function(GameAction action)? press,
    final X52ModeAction Function(X52Mode mode)? actionOf,
    this.settle = const Duration(milliseconds: 300),
    this.answer = const Duration(seconds: 2),
  }) : _selector = selector ?? X52ModeSelector.instance,
       _status = status ?? (() => PlayerJournal().status),
       _running = running ?? (() => SessionStorage().isGameRunning),
       _statusChanges =
           statusChanges ??
           Listenable.merge([PlayerJournal(), SessionStorage()]),
       _press = press ?? EdnaActions().trigger,
       _actionOf = actionOf ?? EdnaAppSettings().x52ModeAction;

  /// The one which follows the stick.
  static final X52ModeActions instance = X52ModeActions();

  final X52ModeSelector _selector;
  final Status Function() _status;
  final bool Function() _running;
  final Listenable _statusChanges;
  final Future<void> Function(GameAction action) _press;
  final X52ModeAction Function(X52Mode mode) _actionOf;

  /// How long the wheel must rest on a mode between others.
  final Duration settle;

  /// How long to wait for the status to answer a key press.
  final Duration answer;

  bool _enabled = false;
  X52Mode? _mode;
  Timer? _settling;
  _Situation? _situation;

  /// What the selected mode sets; [X52ModeAction.none] while the wheel
  /// moves.
  X52ModeAction _target = X52ModeAction.none;

  /// Whether [_target] is still to be set.
  bool _pending = false;

  /// The keys pressed since [_pending] was set: each at most once.
  final Set<GameAction> _pressed = {};

  /// Gives up if the status does not answer the last key.
  Timer? _giveUp;

  /// Follows the selector if [enabled].
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      _mode = null;
      _situation = _situationNow();
      _selector.addListener(_onMode);
      _statusChanges.addListener(_onStatus);
      _onMode();
    } else {
      _selector.removeListener(_onMode);
      _statusChanges.removeListener(_onStatus);
      _settling?.cancel();
      _settling = null;
      _target = X52ModeAction.none;
      _done();
    }
  }

  void _onMode() {
    final previous = _mode;
    final mode = _mode = _selector.mode;
    if (mode == previous) return;
    _settling?.cancel();
    _settling = null;
    _target = X52ModeAction.none;
    _done();
    if (mode == null) return;
    // From mode 2 the wheel goes to an end: the end is meant. Mode 2 is
    // meant once it rests there.
    if (previous != null &&
        (mode == X52Mode.values.first || mode == X52Mode.values.last)) {
      _set(mode);
    } else {
      _settling = Timer(settle, () => _set(mode));
    }
  }

  void _set(final X52Mode mode) {
    _settling = null;
    _target = _actionOf(mode);
    _again();
  }

  /// Sets [_target] again, from the start.
  void _again() {
    _done();
    _pending = _target != X52ModeAction.none;
    _step();
  }

  void _done() {
    _giveUp?.cancel();
    _giveUp = null;
    _pending = false;
    _pressed.clear();
  }

  _Situation _situationNow() {
    final status = _status();
    return (
      running: _running(),
      location: status.location,
      supercruise: status.supercruise,
      hyperspace: status.inHyperspace,
      docked: status.docked,
    );
  }

  void _onStatus() {
    final situation = _situationNow();
    if (situation != _situation) {
      _situation = situation;
      return _again();
    }
    _step();
  }

  /// Presses the next key towards [_target]. Waits while the keys cannot be
  /// pressed, and for the answer to a key already pressed.
  void _step() {
    if (!_pending || !_running()) return;
    final status = _status();
    if (!x52CanPress(status)) return;
    final next = x52NextPress(_target, status);
    if (next == null) return _done();
    if (!_pressed.add(next)) return;
    _giveUp?.cancel();
    _giveUp = Timer(answer, _done);
    unawaited(
      _press(next).catchError((final Object error) {
        debugPrint('X52 mode selector: $error');
        _done();
      }),
    );
  }
}
