import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:edna/network/self_signed_certificate.dart';
import 'package:edna/network/websocket_server.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show PlayerJournalEventRecordSource;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('debug the upgrade', () async {
    final server = WebsocketServer();
    await server.start(PlayerJournalEventRecordSource.empty());
    final port = server.port!;
    stderr.writeln('bound port $port');

    try {
      final socket = await WebSocket.connect(
        'wss://127.0.0.1:$port',
        customClient: ednaClientTrustingSelfSignedServers(),
      ).timeout(const Duration(seconds: 5));
      stderr.writeln('ws via helper: OK');
      await socket.close();
    } on Object catch (error) {
      stderr.writeln('ws via helper FAILED: $error');
    }

    final client = ednaClientTrustingSelfSignedServers();
    final request = await client.openUrl(
      'GET',
      Uri.parse('https://127.0.0.1:$port/probe'),
    );
    final response = await request.close().timeout(const Duration(seconds: 5));
    stderr.writeln('plain probe: ${response.statusCode}');
    client.close(force: true);

    await server.stop();
  });
}
