import 'package:edna/l10n/tr.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart'
    show ChangeNotifier, Listenable, visibleForTesting, debugPrint;

import '../app_mode.dart' show EdnaAppMode;
import '../player_journal/status.dart' show Status;
import './action_emitter.dart';
import './game_action.dart';
import './input_bindings.dart' show InputBinding;

/// The actions of the running E.D.N.A. instance.
///
/// User interface code asks this singleton to [trigger] a [GameAction] and
/// never cares about where the key press happens:
///  * in server mode the key press is emitted on this machine, which is the
///    machine Elite Dangerous runs on, using the key bindings of the player,
///    see [LocalActionEmitter] and `EdnaAppMode.server`.
///  * in client mode the action is sent to the server instance over the
///    connection which is used for the player journal anyway, see
///    [RemoteActionEmitter] and `EdnaAppMode.client`.
///  * in dummy mode nothing is emitted, see `EdnaAppMode.dummy`.
///
/// The app switches the underlying [ActionEmitter] by calling [configure]
/// whenever the mode changes; widgets only need to listen for changes of
/// [isReady] and [isActionAvailable]:
///
/// ```dart
/// final actions = EdnaActions();
/// ...
/// if (actions.isActionAvailable(GameAction.landingGear)) {
///   await actions.trigger(GameAction.landingGear);
/// }
/// ```
class EdnaActions with ChangeNotifier {
  static final EdnaActions _instance = EdnaActions._internal();

  factory EdnaActions() => _instance;

  /// Used until the app configures an emitter matching its mode.
  static const ActionEmitter _unconfigured = DisabledActionEmitter(
    'No action emitter has been configured for this E.D.N.A. instance.',
  );

  ActionEmitter _emitter = _unconfigured;
  Listenable? _changes;

  /// The mode this instance was configured for, `null` until that happened.
  EdnaAppMode? _mode;

  EdnaActions._internal();

  /// The [ActionEmitter] currently in use, see [configure].
  ActionEmitter get emitter => _emitter;

  /// Whether the user interface of this instance may trigger actions.
  ///
  /// Only a client controls the sending of key events. A server instance shows
  /// the state of the ship on its own screen and executes the requests of the
  /// clients: pressing keys on the machine the game runs on does not work
  /// reliably enough to be handed out to users there - see KeyEventEmitter
  /// and the `input_*` implementations - and would bypass the order in which
  /// the server forwards the requests of the players. Dummy mode has no game to
  /// control at all.
  bool get canTriggerFromUserInterface => _mode == EdnaAppMode.client;

  /// Whether [trigger] can currently succeed at all.
  bool get isReady => _emitter.isReady;

  /// Why no action can be triggered, `null` if [isReady] is `true`. Phrased
  /// for users of the app.
  String? get unavailableReason => _emitter.unavailableReason;

  /// Whether [action] can be triggered right now.
  bool isActionAvailable(final GameAction action) =>
      _emitter.isActionAvailable(action);

  /// The device input [action] is bound to, `null` if this instance does not
  /// know the key bindings of Elite Dangerous (client mode) or the action is
  /// not bound to an input E.D.N.A. can press.
  InputBinding? bindingOf(final GameAction action) =>
      _emitter.bindingOf(action);

  /// How long a sent action keeps [isBusy] without a status update answering
  /// it, for actions which change no status at all.
  static const Duration pendingTimeout = Duration(seconds: 5);

  /// The actions sent to the server which no status update has answered yet.
  final Map<GameAction, _PendingAction> _pending = {};

  /// The status of the ship last seen, see [observeStatus].
  Status? _lastStatus;

  /// Whether [action] was sent to the server and the ship has not reacted yet.
  /// Controls of [action] must not be used meanwhile, see [trigger].
  bool isBusy(final GameAction action) => _pending.containsKey(action);

  /// Triggers [action], throwing an [ActionException] if that is not possible.
  ///
  /// Client instances send an action only once the previous press of it was
  /// acknowledged: the status update the server sends after the key press
  /// changed the status of the ship, see [observeStatus]. Presses while
  /// [isBusy] do nothing.
  Future<void> trigger(final GameAction action) async {
    if (!canTriggerFromUserInterface) {
      return _emitter.emit(action);
    }
    if (isBusy(action)) {
      return;
    }
    final pending = _PendingAction(_lastStatus);
    _pending[action] = pending;
    pending.timer = Timer(pendingTimeout, () => _release(action, pending));
    notifyListeners();
    try {
      await _emitter.emit(action);
    } catch (_) {
      _release(action, pending);
      rethrow;
    }
  }

  /// Tells that the server reports [status]. Actions sent before are
  /// acknowledged once the flags or the GUI focus of the ship differ from what
  /// they were when the action was sent.
  void observeStatus(final Status status) {
    _lastStatus = status;
    for (final entry in _pending.entries.toList()) {
      final before = entry.value.statusWhenSent;
      if (before == null ||
          before.flags != status.flags ||
          before.guiFocusValue != status.guiFocusValue) {
        _release(entry.key, entry.value);
      }
    }
  }

  /// Forgets about all sent actions, e.g. because the server cannot be reached
  /// any more and will not acknowledge them.
  void clearPending() {
    for (final entry in _pending.entries.toList()) {
      _release(entry.key, entry.value);
    }
  }

  void _release(final GameAction action, final _PendingAction pending) {
    pending.timer?.cancel();
    if (_pending[action] != pending) {
      return;
    }
    _pending.remove(action);
    notifyListeners();
  }

  /// Uses the emitter matching [mode], releasing the resources of the previous
  /// one.
  ///
  /// [transport] is required in client mode: the connection to the server which
  /// emits the key presses. Without it - and in dummy mode - no actions are
  /// emitted at all.
  void configure(final EdnaAppMode mode, {final ActionTransport? transport}) {
    final emitter = selectEmitter(mode, transport: transport);
    // Clients talk to their server alone, see `ExternalAccess`.
    ExternalAccess.allowed = mode != EdnaAppMode.client;
    _mode = mode;

    final previous = _emitter;
    clearPending();
    _lastStatus = null;
    _changes?.removeListener(notifyListeners);
    _emitter = emitter;
    // Emitters which can change while running - the watched key bindings of the
    // player, the connection to a server - notify us, so that widgets know what
    // is available without asking again.
    _changes = emitter.changes;
    _changes?.addListener(notifyListeners);

    debugPrint('E.D.N.A. actions: $emitter');
    unawaited(previous.dispose());
    notifyListeners();
  }

  /// Chooses the emitter of an instance in [mode]: a server emits key presses,
  /// a client sends actions to its [transport], and where there is no way to
  /// reach the game there are no actions at all.
  ///
  /// [server] builds the emitter of server mode and can be replaced for
  /// testing.
  @visibleForTesting
  static ActionEmitter selectEmitter(
    final EdnaAppMode mode, {
    final ActionTransport? transport,
    final ActionEmitter Function()? server,
  }) {
    return switch ((mode, transport)) {
      (EdnaAppMode.server, _) => (server ?? _localEmitter)(),
      (EdnaAppMode.client, final ActionTransport transport) =>
        RemoteActionEmitter(transport),
      (EdnaAppMode.client, null) => DisabledActionEmitter(
        tr(
          'This E.D.N.A. instance is in client mode but has no connection to '
          'a server, which would emit the key presses.',
        ),
      ),
      (EdnaAppMode.dummy, _) => DisabledActionEmitter(
        tr('E.D.N.A. is running in dummy mode, key presses are not emitted.'),
      ),
    };
  }

  /// The emitter of a server instance: key presses on the local machine, using
  /// the key bindings of the local Elite Dangerous installation.
  static ActionEmitter _localEmitter() {
    try {
      return LocalActionEmitter.custom();
    } on Exception catch (error) {
      debugPrint(
        'E.D.N.A. actions: cannot determine the key bindings file '
        'of Elite Dangerous: $error',
      );
      return DisabledActionEmitter(
        tr(
          'E.D.N.A. does not know where Elite Dangerous keeps its key '
          'bindings on this platform.',
        ),
      );
    }
  }

  @override
  String toString() => 'EdnaActions($_emitter)';
}

/// An action sent to the server, waiting for the ship to react.
class _PendingAction {
  _PendingAction(this.statusWhenSent);

  /// The status of the ship when the action was sent, `null` if none was known.
  final Status? statusWhenSent;

  Timer? timer;
}
