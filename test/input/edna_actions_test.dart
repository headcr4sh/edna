import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;
import 'package:flutter_test/flutter_test.dart';

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/input/action_emitter.dart';
import 'package:edna/input/edna_actions.dart';
import 'package:edna/input/game_action.dart';
import 'package:edna/input/input_bindings.dart';

/// Notifies about changes of a connection, like a websocket would.
class _Notifier extends ChangeNotifier {
  void changed() => notifyListeners();
}

class _FakeTransport implements ActionTransport {
  @override
  bool isConnected = true;

  final _Notifier _connection = _Notifier();

  @override
  Listenable? get changes => _connection;

  final List<GameAction> sent = [];

  @override
  Future<void> send(final GameAction action) async => sent.add(action);
}

Future<InputBindings> _fixtureBindings() async {
  final bindings = InputBindings(
    file: File('test/input/testdata/Custom.4.2.binds'),
  );
  addTearDown(bindings.dispose);
  await bindings.reload();
  return bindings;
}

void main() {
  group('EdnaActions.selectEmitter', () {
    test(
      'a server emits key presses using the key bindings of the player',
      () async {
        final bindings = await _fixtureBindings();
        final presses = <String>[];
        final emitter = EdnaActions.selectEmitter(
          EdnaAppMode.server,
          server: () => LocalActionEmitter(
            bindings,
            pressKey: (key) async => presses.add(key),
          ),
        );

        expect(emitter, isA<LocalActionEmitter>());
        expect(emitter.isActionAvailable(GameAction.landingGear), isTrue);
        expect(emitter.bindingOf(GameAction.landingGear)?.key, 'Key_T');
      },
    );

    test('a client sends actions to its transport', () {
      final transport = _FakeTransport();

      final emitter = EdnaActions.selectEmitter(
        EdnaAppMode.client,
        transport: transport,
      );

      expect(emitter, isA<RemoteActionEmitter>());
      expect(emitter.isReady, isTrue);
    });

    test('a client without a server has no actions', () {
      final emitter = EdnaActions.selectEmitter(EdnaAppMode.client);

      expect(emitter, isA<DisabledActionEmitter>());
      expect(emitter.unavailableReason, contains('client mode'));
    });

    test('in dummy mode there is no game to control', () {
      final emitter = EdnaActions.selectEmitter(EdnaAppMode.dummy);

      expect(emitter, isA<DisabledActionEmitter>());
      expect(emitter.unavailableReason, contains('dummy mode'));
    });

    test('a transport is preferred over the mode alone', () async {
      // An instance which reads the journal locally but is asked by a client is
      // configured as server and emits key presses itself.
      final bindings = await _fixtureBindings();
      final presses = <String>[];
      final emitter = EdnaActions.selectEmitter(
        EdnaAppMode.server,
        transport: _FakeTransport(),
        server: () => LocalActionEmitter(
          bindings,
          pressKey: (key) async => presses.add(key),
        ),
      );

      await emitter.emit(GameAction.shipLights);

      expect(presses, ['Key_L']);
    });
  });

  group('EdnaActions', () {
    test('triggers actions on the server of a client instance', () async {
      final transport = _FakeTransport();
      final actions = EdnaActions();

      actions.configure(EdnaAppMode.client, transport: transport);

      expect(actions.isReady, isTrue);
      expect(actions.isActionAvailable(GameAction.hardpoints), isTrue);
      // Which key that is, only the server knows.
      expect(actions.bindingOf(GameAction.hardpoints), isNull);

      await actions.trigger(GameAction.hardpoints);

      expect(transport.sent, [GameAction.hardpoints]);
    });

    test('explains that a client instance is not connected', () async {
      final actions = EdnaActions();

      actions.configure(EdnaAppMode.client);

      expect(actions.isReady, isFalse);
      expect(actions.isActionAvailable(GameAction.landingGear), isFalse);
      expect(actions.unavailableReason, contains('client mode'));
      expect(
        () => actions.trigger(GameAction.landingGear),
        throwsA(isA<ActionException>()),
      );
    });

    test('explains that the running instance is a dummy', () async {
      final actions = EdnaActions();

      actions.configure(EdnaAppMode.dummy);

      expect(actions.isReady, isFalse);
      expect(actions.unavailableReason, contains('dummy mode'));
      expect(
        () => actions.trigger(GameAction.supercruise),
        throwsA(isA<ActionException>()),
      );
    });

    test('only a client instance offers controls to its own users', () {
      final actions = EdnaActions();

      actions.configure(EdnaAppMode.client, transport: _FakeTransport());
      expect(actions.canTriggerFromUserInterface, isTrue);

      actions.configure(EdnaAppMode.dummy);
      expect(actions.canTriggerFromUserInterface, isFalse);

      // A server executes what its clients ask for; its own screen stays a
      // display.
      actions.configure(EdnaAppMode.server);
      expect(actions.canTriggerFromUserInterface, isFalse);

      // Gives the resources of the server instance away again.
      actions.configure(EdnaAppMode.dummy);
    });

    test('notifies about changes of the connection it uses', () {
      final transport = _FakeTransport();
      final actions = EdnaActions();
      var notifications = 0;
      void listener() => notifications++;

      actions.addListener(listener);
      actions.configure(EdnaAppMode.client, transport: transport);
      final afterConfiguration = notifications;
      expect(afterConfiguration, greaterThan(0));

      transport._connection.changed();
      expect(notifications, afterConfiguration + 1);

      // What happens on the transport of an old configuration is of no
      // interest anymore.
      actions.configure(EdnaAppMode.dummy);
      final afterReconfiguration = notifications;
      transport._connection.changed();
      expect(notifications, afterReconfiguration);

      actions.removeListener(listener);
    });
  });
}
