import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/status.dart' show Status;

void main() {
  group('GameStateMessage', () {
    test('survives a round trip', () {
      final message = GameStateMessage(
        loading: false,
        running: true,
        status: Status.fromServer(
          online: true,
          flags: 0,
          flags2: 0,
          guiFocus: 0,
        ),
        journal: const {
          'Commander': {'event': 'Commander', 'Name': 'Test'},
        },
      );
      final decoded = GameStateMessage.tryDecode(message.encode());
      expect(decoded, isNotNull);
      expect(decoded!.loading, isFalse);
      expect(decoded.running, isTrue);
      expect(decoded.journal['Commander']!['Name'], 'Test');
    });

    test('carries the ship status the server judged', () {
      final decoded = GameStateMessage.tryDecode(
        jsonEncode({
          'type': 'gameState',
          'loading': false,
          'running': true,
          'status': {'online': false, 'flags': 0x4, 'flags2': 0, 'guiFocus': 2},
          'journal': <String, Object?>{},
        }),
      );
      expect(decoded, isNotNull);
      expect(decoded!.status.online, isFalse);
      expect(decoded.status.landingGearDown, isTrue);
      expect(decoded.status.guiFocusValue, 2);
    });

    test('is not made of journal events', () {
      // Journal events - as an older server sent them - are not game states.
      expect(
        GameStateMessage.tryDecode(
          '{"timestamp": "2104-30T11:01:00Z", "event": "Commander"}',
        ),
        isNull,
      );
    });

    test('incomplete states are ignored', () {
      expect(
        GameStateMessage.tryDecode(
          '{"type": "gameState", "loading": false, "running": true}',
        ),
        isNull,
      );
    });
  });
}
