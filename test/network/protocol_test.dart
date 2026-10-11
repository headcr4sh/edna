import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:edna/input/game_action.dart';
import 'package:edna/network/protocol.dart';

void main() {
  group('KeyPressMessage', () {
    test('is sent as JSON naming the action', () {
      final message = KeyPressMessage(GameAction.landingGear).encode();

      expect(jsonDecode(message), {
        'type': 'keyPress',
        'action': 'LandingGearToggle',
      });
    });

    test('survives a round trip', () {
      for (final action in GameAction.values) {
        final decoded =
            KeyPressMessage.tryDecode(KeyPressMessage(action).encode());
        expect(decoded, isNotNull);
        expect(decoded!.action, action);
      }
    });

    test('is accepted whatever order the fields have', () {
      final decoded = KeyPressMessage.tryDecode(
          '{"action":"DeployHardpointToggle","type":"keyPress"}');

      expect(decoded?.action, GameAction.hardpoints);
    });

    test('ignores what is not an action request', () {
      // Events of the player journal share the connection with the requests of
      // the clients.
      expect(
          KeyPressMessage.tryDecode(
              '{"timestamp":"2026-07-28T12:00:00Z","event":"FDevJump","StarSystem":"Shinrarta"}'),
          isNull);
      expect(KeyPressMessage.tryDecode(''), isNull);
      expect(KeyPressMessage.tryDecode('not JSON'), isNull);
      expect(KeyPressMessage.tryDecode('[1,2,3]'), isNull);
      expect(KeyPressMessage.tryDecode('"keyPress"'), isNull);
      // Unknown message types and actions are left to whoever introduced them.
      expect(KeyPressMessage.tryDecode('{"type":"statusUpdate"}'), isNull);
      expect(
          KeyPressMessage.tryDecode(
              '{"type":"keyPress","action":"DockingComputerNominal"}'),
          isNull);
      expect(KeyPressMessage.tryDecode('{"type":"keyPress"}'), isNull);
      expect(
          KeyPressMessage.tryDecode('{"type":"keyPress","action":42}'), isNull);
    });

    test('is usable as map key and in collections', () {
      expect({const KeyPressMessage(GameAction.hardpoints)}.length, 1);
      expect(const KeyPressMessage(GameAction.hardpoints),
          isNot(const KeyPressMessage(GameAction.shipLights)));
      expect(const KeyPressMessage(GameAction.hardpoints).toString(),
          contains('DeployHardpointToggle'));
    });
  });
}
