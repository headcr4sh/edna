import 'dart:async' show Timer, unawaited;

import 'package:edna/l10n/tr.dart';
import 'package:flutter/foundation.dart' show Listenable, debugPrint;

import '../app_settings.dart' show EdnaAppSettings;
import '../player_journal/player_journal.dart' show PlayerJournal;
import '../player_journal/status.dart' show GuiFocus, PlayerLocation, Status;
import 'edna_actions.dart' show EdnaActions;
import 'game_action.dart';
import 'x52_display.dart' show X52Mode;
import 'x52_mode.dart' show X52ModeSelector;

/// What turning the mode selector of the X52 to a mode sets in the game.
/// The game only knows toggles: E.D.N.A. presses them only while the
/// status of the ship differs from what is set, see [x52NextPress].
enum X52ModeAction {
  none,

  /// Combat mode of the cockpit, the FSS closed.
  combat,

  /// Analysis mode of the cockpit, the FSS closed.
  analysis,

  /// The Full Spectrum System Scanner, opened from analysis mode.
  fss;

  String get label => switch (this) {
    none => tr('Nothing'),
    combat => tr('Combat mode'),
    analysis => tr('Analysis mode'),
    fss => tr('FSS scanner'),
  };
}

/// The key to press next to get from [status] to [target]; `null` if there
/// is none: the target is reached, or cannot be: the player is on foot, in
/// a panel or map, where the keys would do something else, or in an SRV,
/// which has a cockpit mode (with a key of its own) but no FSS.
GameAction? x52NextPress(final X52ModeAction target, final Status status) {
  final srv = switch (status.location) {
    PlayerLocation.ship => false,
    PlayerLocation.srv => true,
    PlayerLocation.onFoot || PlayerLocation.unknown => null,
  };
  if (srv == null) return null;
  final fss = !srv && status.guiFocus == GuiFocus.fssMode;
  if (!fss && status.guiFocus != GuiFocus.noFocus) return null;
  final cockpitMode = srv ? GameAction.srvCockpitMode : GameAction.cockpitMode;
  return switch (target) {
    X52ModeAction.none => null,
    X52ModeAction.combat ||
    X52ModeAction.analysis when fss => GameAction.fssQuit,
    X52ModeAction.combat when status.hudInAnalysisMode => cockpitMode,
    X52ModeAction.analysis when status.hudInCombatMode => cockpitMode,
    X52ModeAction.combat || X52ModeAction.analysis => null,
    X52ModeAction.fss when srv || fss => null,
    X52ModeAction.fss when status.hudInCombatMode => cockpitMode,
    X52ModeAction.fss => GameAction.fssEnter,
  };
}

/// Sets what the player chose for a mode of the X52 (see
/// `EdnaAppSettings.x52ModeAction`) when the mode selector is turned to it.
///
/// The selector is a wheel: on the way from mode 1 to mode 3 it passes
/// mode 2. The modes at the ends are set at once, mode 2 only once the
/// wheel rested there for [settle]. Each key is pressed at most once for a
/// turn of the wheel, and only after the status answered the previous one,
/// within [answer]: a key the game ignores is not pressed again and again.
class X52ModeActions {
  X52ModeActions({
    final X52ModeSelector? selector,
    final Status Function()? status,
    final Listenable? statusChanges,
    final Future<void> Function(GameAction action)? press,
    final X52ModeAction Function(X52Mode mode)? actionOf,
    this.settle = const Duration(milliseconds: 300),
    this.answer = const Duration(seconds: 2),
  }) : _selector = selector ?? X52ModeSelector.instance,
       _status = status ?? (() => PlayerJournal().status),
       _statusChanges = statusChanges ?? PlayerJournal(),
       _press = press ?? EdnaActions().trigger,
       _actionOf = actionOf ?? EdnaAppSettings().x52ModeAction;

  /// The one which follows the stick.
  static final X52ModeActions instance = X52ModeActions();

  final X52ModeSelector _selector;
  final Status Function() _status;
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

  /// What is set now, `null` once reached or given up.
  X52ModeAction? _target;

  /// The keys pressed for [_target]: each at most once.
  final Set<GameAction> _pressed = {};

  /// Gives up on [_target] if the status does not answer the last key.
  Timer? _giveUp;

  /// Follows the selector if [enabled].
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      _mode = _selector.mode;
      _selector.addListener(_onMode);
      _statusChanges.addListener(_step);
    } else {
      _selector.removeListener(_onMode);
      _statusChanges.removeListener(_step);
      _stop();
    }
  }

  void _stop() {
    _settling?.cancel();
    _settling = null;
    _giveUp?.cancel();
    _giveUp = null;
    _target = null;
  }

  void _onMode() {
    final previous = _mode;
    final mode = _mode = _selector.mode;
    // Plugged in or lost: nothing was turned.
    if (mode == previous || previous == null || mode == null) return;
    _stop();
    if (mode == X52Mode.values.first || mode == X52Mode.values.last) {
      _start(mode);
    } else {
      _settling = Timer(settle, () => _start(mode));
    }
  }

  void _start(final X52Mode mode) {
    _settling = null;
    final target = _actionOf(mode);
    if (target == X52ModeAction.none) return;
    _target = target;
    _pressed.clear();
    _step();
  }

  /// Presses the next key towards [_target], on every change of the status.
  /// A key already pressed is waited for: its answer is still to come.
  void _step() {
    final target = _target;
    if (target == null) return;
    final next = x52NextPress(target, _status());
    if (next == null) return _stop();
    if (!_pressed.add(next)) return;
    _giveUp?.cancel();
    _giveUp = Timer(answer, _stop);
    unawaited(
      _press(next).catchError((final Object error) {
        debugPrint('X52 mode selector: $error');
        _stop();
      }),
    );
  }
}
