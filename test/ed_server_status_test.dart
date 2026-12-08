import 'package:edna/ed_server_status/ed_server_status.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart' show Status;
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => ExternalAccess.allowed = true);

  test('the status of the game servers travels in the game state', () {
    final status = ServerStatus(
      status: 'Good',
      message: 'Normal',
      code: 2,
      product: 'elite',
    );
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      edServer: status.toJson(),
    );
    final decoded = GameStateMessage.tryDecode(message.encode())!;
    final client = ServerStatus()..applyFromServer(decoded.edServer);
    expect(client.isGood, isTrue);
    expect(client.product, 'elite');
    client.applyFromServer(null);
    expect(client.isUnknown, isTrue);
  });

  test('a client never asks Frontier itself', () {
    ExternalAccess.allowed = false;
    final status = ServerStatus()..refresh(url: 'https://invalid.invalid/');
    expect(status.isRefreshing, isFalse);
    expect(status.isUnknown, isTrue);
    expect(
      () => ExternalAccess.require('EDSM'),
      throwsA(isA<ExternalAccessDenied>()),
    );
  });
}
