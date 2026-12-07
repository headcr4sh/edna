import 'dart:io';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;
import 'package:edna/network/websocket_server.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show PlayerJournalEventRecordSource;
import 'package:edna/player_journal/event_record/player_journal_event_record.dart'
    show PlayerJournalEventRecord;

void main() {
  test('a client instance reaches a server over HTTPS', () async {
    // The server answers with HTTPS and the certificate shipped with E.D.N.A.,
    // the client has to accept it to get anything at all, so this is the whole
    // path in one: bind, upgrade, connect.
    //
    // Deliberately no TestWidgetsFlutterBinding: it replaces HttpClient with a
    // mock that answers every request with 400, which would break the WebSocket
    // handshake the client performs. The dummy source is replaced by a local
    // journal file for the same reason: the dummy source reads its lines through
    // rootBundle, which needs the binding.
    final dir = Directory.systemTemp.createTempSync('edna_ws_test');
    final journal = File(path.join(dir.path, 'Journal.210430110100.01.log'));
    journal.writeAsStringSync(
      '{"timestamp": "2104-30T11:01:00Z", "event": "Fileheader", '
      '"part": 1, "language": "en", "gameversion": "17.00", "build": "test"}\n',
    );

    final server = WebsocketServer();
    await server.start(PlayerJournalEventRecordSource.local(path: dir));
    final port = server.port;
    expect(port, isNotNull);

    final client = PlayerJournalEventRecordSource.websocket('127.0.0.1', port!);
    final events = <PlayerJournalEventRecord>[];
    final sub = client.stream().listen(events.add);

    // The server reads the journal from the start as soon as it listens, so the
    // client has to be connected before a line is appended to receive it.
    await Future<void>.delayed(const Duration(seconds: 2));
    journal.writeAsStringSync(
      '{"timestamp": "2104-30T11:02:00Z", "event": "Commander", '
      '"FID": "abc123", "Name": "Test Commander"}\n',
      mode: FileMode.append,
    );

    await Future<void>.delayed(const Duration(seconds: 3));
    await sub.cancel();

    expect(events, isNotEmpty);
    expect(events.first.rawJson, isNotNull);

    await server.stop();
    dir.deleteSync(recursive: true);
  });
}
