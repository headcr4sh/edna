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
        final decoded = KeyPressMessage.tryDecode(
          KeyPressMessage(action).encode(),
        );
        expect(decoded, isNotNull);
        expect(decoded!.action, action);
      }
    });

    test('is accepted whatever order the fields have', () {
      final decoded = KeyPressMessage.tryDecode(
        '{"action":"DeployHardpointToggle","type":"keyPress"}',
      );

      expect(decoded?.action, GameAction.hardpoints);
    });

    test('ignores what is not an action request', () {
      // Events of the player journal share the connection with the requests of
      // the clients.
      expect(
        KeyPressMessage.tryDecode(
          '{"timestamp":"2026-07-28T12:00:00Z","event":"FDevJump","StarSystem":"Shinrarta"}',
        ),
        isNull,
      );
      expect(KeyPressMessage.tryDecode(''), isNull);
      expect(KeyPressMessage.tryDecode('not JSON'), isNull);
      expect(KeyPressMessage.tryDecode('[1,2,3]'), isNull);
      expect(KeyPressMessage.tryDecode('"keyPress"'), isNull);
      // Unknown message types and actions are left to whoever introduced them.
      expect(KeyPressMessage.tryDecode('{"type":"statusUpdate"}'), isNull);
      expect(
        KeyPressMessage.tryDecode(
          '{"type":"keyPress","action":"DockingComputerNominal"}',
        ),
        isNull,
      );
      expect(KeyPressMessage.tryDecode('{"type":"keyPress"}'), isNull);
      expect(
        KeyPressMessage.tryDecode('{"type":"keyPress","action":42}'),
        isNull,
      );
    });

    test('is usable as map key and in collections', () {
      expect({const KeyPressMessage(GameAction.hardpoints)}.length, 1);
      expect(
        const KeyPressMessage(GameAction.hardpoints),
        isNot(const KeyPressMessage(GameAction.shipLights)),
      );
      expect(
        const KeyPressMessage(GameAction.hardpoints).toString(),
        contains('DeployHardpointToggle'),
      );
    });
  });

  group('AuthRequestMessage', () {
    test('is sent as JSON naming what the server should do', () {
      expect(jsonDecode(const AuthRequestMessage(AuthRequest.login).encode()), {
        'type': 'frontierAuth',
        'request': 'login',
      });
      expect(
        jsonDecode(const AuthRequestMessage(AuthRequest.logout).encode()),
        {'type': 'frontierAuth', 'request': 'logout'},
      );
    });

    test('survives a round trip', () {
      for (final request in AuthRequest.values) {
        final decoded = AuthRequestMessage.tryDecode(
          AuthRequestMessage(request).encode(),
        );
        expect(decoded?.request, request);
      }
    });

    test('ignores what is not a login request', () {
      // Requests for actions and events of the player journal share the
      // connection with these requests.
      expect(
        AuthRequestMessage.tryDecode(
          '{"type":"keyPress","action":"LandingGearToggle"}',
        ),
        isNull,
      );
      expect(
        AuthRequestMessage.tryDecode(
          '{"type":"frontierAuthState","status":"loggedIn"}',
        ),
        isNull,
      );
      expect(AuthRequestMessage.tryDecode('{"type":"frontierAuth"}'), isNull);
      expect(
        AuthRequestMessage.tryDecode('{"type":"frontierAuth","request":""}'),
        isNull,
      );
      // Requests of later versions are left to whoever introduced them.
      expect(
        AuthRequestMessage.tryDecode(
          '{"type":"frontierAuth","request":"revoke"}',
        ),
        isNull,
      );
    });
  });

  group('AuthStateMessage', () {
    test('carries the address a player has to open', () {
      final message = const AuthStateMessage(
        FrontierAuthStatus.awaitingLogin,
        loginUrl: 'https://auth.frontierstore.net/auth?state=abc',
      );

      expect(jsonDecode(message.encode()), {
        'type': 'frontierAuthState',
        'status': 'awaitingLogin',
        'loginUrl': 'https://auth.frontierstore.net/auth?state=abc',
      });
      expect(AuthStateMessage.tryDecode(message.encode()), message);
    });

    test('carries the name of the logged in player', () {
      const message = AuthStateMessage(
        FrontierAuthStatus.loggedIn,
        user: 'Hull Serena',
      );

      expect(jsonDecode(message.encode()), {
        'type': 'frontierAuthState',
        'status': 'loggedIn',
        'user': 'Hull Serena',
      });
      expect(AuthStateMessage.tryDecode(message.encode()), message);
    });

    test('carries why the last attempt failed', () {
      const message = AuthStateMessage(
        FrontierAuthStatus.failed,
        message: 'Frontier does not know this client id.',
      );

      expect(
        AuthStateMessage.tryDecode(message.encode())?.message,
        'Frontier does not know this client id.',
      );
    });

    test('sends nothing but the status when there is nothing to show', () {
      const message = AuthStateMessage(FrontierAuthStatus.loggedOut);

      // The name of a player and the tokens of Frontier have no business in a
      // state which says that nobody is logged in.
      expect(jsonDecode(message.encode()), {
        'type': 'frontierAuthState',
        'status': 'loggedOut',
      });
      expect(AuthStateMessage.tryDecode(message.encode()), message);
    });

    test('ignores journal events and half states', () {
      expect(
        AuthStateMessage.tryDecode(
          '{"timestamp":"2026-07-28T12:00:00Z","event":"LoadGame"}',
        ),
        isNull,
      );
      expect(AuthStateMessage.tryDecode('{"type":"frontierAuth"}'), isNull);
      expect(
        AuthStateMessage.tryDecode('{"type":"frontierAuthState"}'),
        isNull,
      );
      expect(
        AuthStateMessage.tryDecode(
          '{"type":"frontierAuthState","status":"expired"}',
        ),
        isNull,
      );
    });

    test('is usable as map key and in collections', () {
      const loggedOut = AuthStateMessage(FrontierAuthStatus.loggedOut);
      final states = <AuthStateMessage>{loggedOut};

      states.add(const AuthStateMessage(FrontierAuthStatus.loggedOut));
      expect(states.length, 1);
      expect(
        loggedOut,
        isNot(const AuthStateMessage(FrontierAuthStatus.awaitingLogin)),
      );
    });
  });
}
