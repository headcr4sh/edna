import 'dart:io';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/websocket_server.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show PlayerJournalEventRecordSource;
import 'package:edna/status/session_storage.dart';

void main() {
  test('a client instance receives the state of the game over HTTPS', () async {
    // The server answers with HTTPS and the certificate shipped with E.D.N.A.,
    // the client has to accept it to get anything at all, so this is the whole
    // path in one: bind, upgrade, connect.
    //
    // Deliberately no TestWidgetsFlutterBinding: it replaces HttpClient with a
    // mock that answers every request with 400, which would break the WebSocket
    // handshake the client performs.
    final dir = Directory.systemTemp.createTempSync('edna_ws_test');
    final journal = File(path.join(dir.path, 'Journal.210430110100.01.log'));
    journal.writeAsStringSync(
      '{"timestamp": "2104-04-30T11:01:00Z", "event": "Fileheader", '
      '"part": 1, "language": "en", "gameversion": "17.00", "build": "test"}\n',
    );

    // The server's state is folded from its journal by SessionStorage.
    SessionStorage().listenTo(PlayerJournalEventRecordSource.local(path: dir));
    final server = WebsocketServer();
    await server.start();
    final port = server.port;
    expect(port, isNotNull);

    final states = <GameStateMessage>[];
    final client = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      port!,
      onGameState: (final state) {
        if (state != null) {
          states.add(state);
        }
      },
    );

    // The server reads the journal from the start as soon as it listens, so the
    // client has to be connected before a line is appended to see the change.
    await Future<void>.delayed(const Duration(seconds: 2));
    journal.writeAsStringSync(
      '{"timestamp": "2104-04-30T11:02:00Z", "event": "Commander", '
      '"FID": "abc123", "Name": "Test Commander"}\n',
      mode: FileMode.append,
    );

    await Future<void>.delayed(const Duration(seconds: 3));

    // The client got the state on connecting and the change afterwards, as
    // documents of the state - never as the event stream, which is empty here.
    expect(states, isNotEmpty);
    expect(states.last.journal.containsKey('Commander'), isTrue);
    expect(states.last.journal['Commander']!['Name'], 'Test Commander');
    expect(client.stream().isEmpty, completion(isTrue));

    client.close();
    await server.stop();
    SessionStorage().clear();
    dir.deleteSync(recursive: true);
  });
}
