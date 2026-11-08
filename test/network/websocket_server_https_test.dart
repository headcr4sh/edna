import 'package:flutter_test/flutter_test.dart';

import 'package:edna/network/websocket_server.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show PlayerJournalEventRecordSource;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a client instance reaches a server over HTTPS', () async {
    // The server answers with HTTPS and the certificate shipped with E.D.N.A.,
    // the client has to accept it to get anything at all, so this is the whole
    // path in one: bind, upgrade, connect.
    final server = WebsocketServer();
    await server.start(PlayerJournalEventRecordSource.dummy());
    final port = server.port;
    expect(port, isNotNull);

    final client = PlayerJournalEventRecordSource.websocket('127.0.0.1', port!);

    final event = await client
        .stream()
        .first
        .timeout(const Duration(seconds: 15));

    expect(event.rawJson, isNotNull);

    await server.stop();
  });
}
