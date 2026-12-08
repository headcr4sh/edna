import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter_test/flutter_test.dart';

import 'package:edna/app_mode.dart';
import 'package:edna/input/action_emitter.dart' show ActionTransport;
import 'package:edna/input/edna_actions.dart';
import 'package:edna/input/game_action.dart';
import 'package:edna/player_journal/status.dart';

class _CountingTransport implements ActionTransport {
  final sent = <GameAction>[];

  @override
  bool get isConnected => true;

  @override
  Listenable? get changes => null;

  @override
  Future<void> send(final GameAction action) async => sent.add(action);
}

Status _status({required int flags}) =>
    Status.fromServer(online: true, flags: flags, flags2: 0, guiFocus: 0);

void main() {
  group('EdnaActions in client mode', () {
    test(
      'a sent action is busy until the status of the ship changes',
      () async {
        final transport = _CountingTransport();
        final actions = EdnaActions();
        actions.configure(EdnaAppMode.client, transport: transport);
        actions.observeStatus(_status(flags: 0));

        await actions.trigger(GameAction.landingGear);
        expect(actions.isBusy(GameAction.landingGear), isTrue);

        // Pressing again before the ship reacted sends nothing.
        await actions.trigger(GameAction.landingGear);
        expect(transport.sent, [GameAction.landingGear]);

        // A status update which does not show the change keeps it busy.
        actions.observeStatus(_status(flags: 0));
        expect(actions.isBusy(GameAction.landingGear), isTrue);

        // The status update showing the landing gear down acknowledges it.
        actions.observeStatus(_status(flags: 0x4));
        expect(actions.isBusy(GameAction.landingGear), isFalse);

        await actions.trigger(GameAction.landingGear);
        expect(transport.sent, [
          GameAction.landingGear,
          GameAction.landingGear,
        ]);
        actions.clearPending();
      },
    );

    test('busy is per action', () async {
      final transport = _CountingTransport();
      final actions = EdnaActions();
      actions.configure(EdnaAppMode.client, transport: transport);
      actions.observeStatus(_status(flags: 0));

      await actions.trigger(GameAction.landingGear);
      await actions.trigger(GameAction.cargoScoop);
      expect(transport.sent, [GameAction.landingGear, GameAction.cargoScoop]);
      actions.clearPending();
    });
  });

  group('Status.location', () {
    test('tells on foot, SRV and ship apart', () {
      expect(
        Status.fromServer(
          online: true,
          flags: 0x01000000,
          flags2: 0,
          guiFocus: 0,
        ).location,
        PlayerLocation.ship,
      );
      expect(
        Status.fromServer(
          online: true,
          flags: 0x04000000,
          flags2: 0,
          guiFocus: 0,
        ).location,
        PlayerLocation.srv,
      );
      expect(
        Status.fromServer(
          online: true,
          flags: 0,
          flags2: 0x1,
          guiFocus: 0,
        ).location,
        PlayerLocation.onFoot,
      );
      expect(
        Status.fromServer(
          online: true,
          flags: 0,
          flags2: 0,
          guiFocus: 0,
        ).location,
        PlayerLocation.unknown,
      );
    });
  });
}
