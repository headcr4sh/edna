import 'package:edna/l10n/tr.dart';
import 'package:flutter/foundation.dart' show Listenable;

import './game_action.dart';
import './input_bindings.dart';
import './key_event_emitter.dart';

/// Emits a key press (key down and key up again) of the key called [key].
///
/// The name is resolved by the platform implementation, see
/// [KeyEventEmitter.pressKey].
typedef KeyPresser = Future<void> Function(String key);

/// An action could not be triggered for the player.
///
/// The message is phrased for users of the app, as it is shown to them when
/// tapping a control does not work.
final class ActionException implements Exception {
  const ActionException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'ActionException: $message';
}

/// Delivers actions to the machine on which Elite Dangerous runs.
///
/// Implemented by the network layer for E.D.N.A. instances in client mode,
/// which have no way of emitting key presses themselves, see
/// `WebsocketPlayerJournalEventRecordSource`.
abstract interface class ActionTransport {
  /// Whether actions can currently be delivered.
  bool get isConnected;

  /// Notifies about changes of [isConnected], `null` if the connection cannot
  /// be observed.
  Listenable? get changes;

  /// Delivers [action], throwing an [ActionException] if that fails.
  Future<void> send(final GameAction action);
}

/// Triggers actions in Elite Dangerous for the player.
///
/// Which implementation is used depends on the mode of the running E.D.N.A.
/// instance - see [EdnaActions] -, so that calling code never needs to know
/// whether the key press is emitted locally or on another machine:
///  * [LocalActionEmitter] (server mode) emits key presses on the machine this
///    instance runs on, which is the machine the game runs on.
///  * [RemoteActionEmitter] (client mode) asks the server to do it.
///  * [DisabledActionEmitter] triggers nothing.
abstract interface class ActionEmitter {
  /// Whether [emit] can currently succeed at all.
  bool get isReady;

  /// Why no actions can be triggered, `null` if [isReady] is `true`.
  ///
  /// Phrased for users of the app.
  String? get unavailableReason;

  /// Triggers [action] once, throwing an [ActionException] if that is not
  /// possible.
  Future<void> emit(final GameAction action);

  /// Whether [action] can be triggered right now.
  ///
  /// An emitter can be ready while a single action is unavailable, e.g.
  /// because the player did not bind a key to it.
  bool isActionAvailable(final GameAction action);

  /// The device input [action] is bound to, `null` if this emitter does not
  /// know the key bindings, they do not bind the action, or it is bound to an
  /// input which cannot be pressed by E.D.N.A.
  InputBinding? bindingOf(final GameAction action);

  /// Notifies about changes of [isReady] and [isActionAvailable], `null` if
  /// this emitter does not change while the app is running.
  Listenable? get changes;

  /// Releases the resources of this emitter, e.g. file watchers.
  Future<void> dispose();
}

/// Emits key presses on the machine this instance runs on.
///
/// Actions are resolved against the key bindings of the player: the action is
/// looked up in the bindings file and the key it is bound to is pressed. As the
/// bindings file is watched by [bindings], key presses follow changes made in
/// Elite Dangerous without restarting E.D.N.A.
///
/// This is the emitter used in server mode, see `EdnaAppMode.server`.
final class LocalActionEmitter implements ActionEmitter {
  /// Emits key presses using [bindings].
  ///
  /// [pressKey] defaults to a [KeyEventEmitter] of the current platform and can
  /// be replaced for testing. [availability] tells why keys cannot be pressed,
  /// `null` if they can: by default the [KeyEventEmitter] is asked, and a
  /// replaced [pressKey] is taken to be always available, so that tests do not
  /// depend on the machine they run on.
  LocalActionEmitter(
    this.bindings, {
    final KeyPresser? pressKey,
    final String? Function()? availability,
  }) : _pressKey = pressKey ?? const KeyEventEmitter().pressKey,
       _availability =
           availability ??
           (pressKey == null ? _keyEventAvailability : _alwaysAvailable);

  /// Emits key presses using the bindings file of the local Elite Dangerous
  /// installation, see `InputBindings.custom`.
  factory LocalActionEmitter.custom({final KeyPresser? pressKey}) =>
      LocalActionEmitter(InputBindings.custom(), pressKey: pressKey);

  /// The key bindings which map actions to keys.
  final InputBindings bindings;

  final KeyPresser _pressKey;

  final String? Function() _availability;

  static String? _keyEventAvailability() =>
      const KeyEventEmitter().availabilityError;

  static String? _alwaysAvailable() => null;

  /// The names of the devices whose inputs E.D.N.A. can press, without braces.
  static const _emittableDevices = <String>{'keyboard', 'mouse'};

  static final _deviceBraces = RegExp('[{}]');

  /// Whether [binding] is on a device whose input can be pressed: a keyboard or
  /// a mouse, but neither the throttle quadrant of a HOTAS nor the gamepad of a
  /// headset.
  ///
  /// Device names are compared without the braces Elite Dangerous puts around
  /// some of them, as in `{NoDevice}`.
  static bool _isEmittable(final InputBinding binding) => _emittableDevices
      .contains(binding.device.replaceAll(_deviceBraces, '').toLowerCase());

  @override
  bool get isReady => unavailableReason == null;

  @override
  String? get unavailableReason {
    final keyError = _availability();
    if (keyError != null) {
      return keyError;
    }
    final bindingsError = bindings.lastError;
    if (bindingsError != null) {
      return tr('The key bindings in {path} cannot be read: {error}', {
        'path': bindings.file.path,
        'error': bindingsError,
      });
    }
    if (!bindings.isAvailable) {
      return bindings.file.existsSync()
          ? tr('The key bindings in {path} have not been read, yet.', {
              'path': bindings.file.path,
            })
          : tr('The key bindings of Elite Dangerous are not in {path}.', {
              'path': bindings.file.path,
            });
    }
    return null;
  }

  @override
  InputBinding? bindingOf(final GameAction action) {
    final control = bindings.action(action.bindingName);
    if (control == null) {
      return null;
    }
    for (final binding in control.bindings) {
      if (_isEmittable(binding)) {
        return binding;
      }
    }
    return null;
  }

  @override
  bool isActionAvailable(final GameAction action) => bindingOf(action) != null;

  /// Changes of the key bindings change which actions can be triggered.
  @override
  Listenable? get changes => bindings;

  @override
  Future<void> emit(final GameAction action) async {
    final keyError = _availability();
    if (keyError != null) {
      throw ActionException(keyError);
    }
    if (!bindings.isAvailable) {
      // The initial reading of the bindings file may not have finished, yet.
      await bindings.reload();
    }

    final binding = bindingOf(action);
    if (binding == null) {
      throw ActionException(_unboundMessage(action));
    }

    try {
      await _pressKey(binding.key);
    } on Object catch (error) {
      throw ActionException(
        tr('Could not press the key "{key}" of {action}: {error}', {
          'key': binding.key,
          'action': action.label,
          'error': error,
        }),
      );
    }
  }

  /// Why [action] cannot be triggered although the emitter is ready, phrased
  /// for users of the app.
  ///
  /// Only meaningful if [bindingOf] returns `null` for [action].
  String _unboundMessage(final GameAction action) {
    final control = bindings.action(action.bindingName);
    if (control == null) {
      return tr('{action} is not part of the key bindings in {path}.', {
        'action': action.label,
        'path': bindings.file.path,
      });
    }
    if (!control.isBound) {
      return tr(
        '{action} has no key binding. Bind it in Elite Dangerous under '
        'Options - Controls.',
        {'action': action.label},
      );
    }
    final binding = control.bindings.first;
    return tr(
      '{action} is bound to "{key}" on {device}, which E.D.N.A. cannot press.',
      {'action': action.label, 'key': binding.key, 'device': binding.device},
    );
  }

  @override
  Future<void> dispose() async => bindings.dispose();

  @override
  String toString() => 'LocalActionEmitter(${bindings.file.path})';
}

/// Forwards actions to an E.D.N.A. server, which emits the key presses there.
///
/// This is the emitter used in client mode, see `EdnaAppMode.client`. Clients
/// do not know the key bindings of the server, they only name the action to
/// trigger - which is exactly why actions are identified by the names Elite
/// Dangerous uses for them.
final class RemoteActionEmitter implements ActionEmitter {
  const RemoteActionEmitter(
    this.transport, {
    this.serverName = 'E.D.N.A. server',
  });

  /// The connection to the server to send actions to.
  final ActionTransport transport;

  /// How the server is referred to in messages.
  final String serverName;

  @override
  bool get isReady => transport.isConnected;

  @override
  String? get unavailableReason => transport.isConnected
      ? null
      : tr(
          'This E.D.N.A. instance is not connected to {server}, which emits '
          'the key presses.',
          {'server': serverName},
        );

  /// Key bindings are only known to the server, so every action is assumed to
  /// be available as long as the connection works.
  @override
  InputBinding? bindingOf(final GameAction action) => null;

  @override
  bool isActionAvailable(final GameAction action) => transport.isConnected;

  @override
  Listenable? get changes => transport.changes;

  @override
  Future<void> emit(final GameAction action) async {
    final unavailable = unavailableReason;
    if (unavailable != null) {
      throw ActionException(unavailable);
    }
    try {
      await transport.send(action);
    } on ActionException {
      rethrow;
    } on Object catch (error) {
      throw ActionException(
        tr('Could not send {action} to {server}: {error}', {
          'action': action.label,
          'server': serverName,
          'error': error,
        }),
      );
    }
  }

  @override
  Future<void> dispose() async {}

  @override
  String toString() => 'RemoteActionEmitter($serverName)';
}

/// Triggers nothing, because there is nothing to trigger actions on.
///
/// Used in client mode without a server connection and whenever
/// no other emitter makes sense.
final class DisabledActionEmitter implements ActionEmitter {
  const DisabledActionEmitter(this.reason);

  /// Why actions cannot be triggered, phrased for users of the app.
  final String reason;

  @override
  bool get isReady => false;

  @override
  String? get unavailableReason => reason;

  @override
  InputBinding? bindingOf(final GameAction action) => null;

  @override
  bool isActionAvailable(final GameAction action) => false;

  @override
  Listenable? get changes => null;

  @override
  Future<void> emit(final GameAction action) async =>
      throw ActionException(reason);

  @override
  Future<void> dispose() async {}

  @override
  String toString() => 'DisabledActionEmitter($reason)';
}
