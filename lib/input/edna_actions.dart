import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show ChangeNotifier, Listenable, visibleForTesting, debugPrint;

import '../app_mode.dart' show EdnaAppMode;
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
      'No action emitter has been configured for this E.D.N.A. instance.');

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

  /// Triggers [action], throwing an [ActionException] if that is not possible.
  Future<void> trigger(final GameAction action) => _emitter.emit(action);

  /// Uses the emitter matching [mode], releasing the resources of the previous
  /// one.
  ///
  /// [transport] is required in client mode: the connection to the server which
  /// emits the key presses. Without it - and in dummy mode - no actions are
  /// emitted at all.
  void configure(final EdnaAppMode mode, {final ActionTransport? transport}) {
    final emitter = selectEmitter(mode, transport: transport);
    _mode = mode;

    final previous = _emitter;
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
  static ActionEmitter selectEmitter(final EdnaAppMode mode,
      {final ActionTransport? transport,
      final ActionEmitter Function()? server}) {
    return switch ((mode, transport)) {
      (EdnaAppMode.server, _) => (server ?? _localEmitter)(),
      (EdnaAppMode.client, final ActionTransport transport) =>
        RemoteActionEmitter(transport),
      (EdnaAppMode.client, null) => const DisabledActionEmitter(
          'This E.D.N.A. instance is in client mode but has no connection to '
          'a server, which would emit the key presses.'),
      (EdnaAppMode.dummy, _) => const DisabledActionEmitter(
          'E.D.N.A. is running in dummy mode, key presses are not emitted.'),
    };
  }

  /// The emitter of a server instance: key presses on the local machine, using
  /// the key bindings of the local Elite Dangerous installation.
  static ActionEmitter _localEmitter() {
    try {
      return LocalActionEmitter.custom();
    } on Exception catch (error) {
      debugPrint('E.D.N.A. actions: cannot determine the key bindings file '
          'of Elite Dangerous: $error');
      return DisabledActionEmitter(
          'E.D.N.A. does not know where Elite Dangerous keeps its key '
          'bindings on this platform.');
    }
  }

  @override
  String toString() => 'EdnaActions($_emitter)';
}
