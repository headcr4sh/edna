import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:io';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/nav_structure.dart' show NavSection;
import 'package:edna/network/client_display.dart';
import 'package:edna/network/device_os.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/pairing.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/trust.dart';
import 'package:edna/network/websocket_server.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show PlayerJournalEventRecordSource;
import 'package:edna/status/session_storage.dart';
import 'package:edna/secrets/secrets.dart' show Secrets;
import '../secrets/memory_secret_store.dart' show MemorySecretStore;
import '../mock_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferencesWithCache, SharedPreferencesWithCacheOptions;

// Deliberately no TestWidgetsFlutterBinding: it replaces HttpClient with a mock
// that answers every request with 400, which would break the TLS handshake.
void main() {
  late EdnaTrust serverTrust;
  late EdnaTrust clientTrust;
  late Directory dir;
  late File journal;
  late WebsocketServer server;

  setUpAll(() async {
    // Test files run side by side: each server takes a free port.
    WebsocketServer.listenPort = 0;
    mockPreferences({});
    serverTrust = await EdnaTrust().initialize();
    clientTrust = EdnaTrust.separate(
      secrets: Secrets(store: MemorySecretStore()),
    );
    await clientTrust.initialize(store: await _emptyPreferences());
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('edna_ws_test');
    journal = File(path.join(dir.path, 'Journal.210430110100.01.log'));
    journal.writeAsStringSync(
      '{"timestamp": "2104-04-30T11:01:00Z", "event": "Fileheader", '
      '"part": 1, "language": "en", "gameversion": "17.00", "build": "test"}\n',
    );
    SessionStorage().listenTo(PlayerJournalEventRecordSource.local(path: dir));
    server = WebsocketServer();
    await server.start();
  });

  tearDown(() async {
    await server.stop();
    SessionStorage().clear();
    dir.deleteSync(recursive: true);
    for (final c in serverTrust.clients) {
      await serverTrust.forgetClient(c.id);
    }
  });

  test('identities are created once and have distinct ids', () {
    expect(serverTrust.identity.id, isNot(clientTrust.identity.id));
    expect(serverTrust.identity.fingerprint, hasLength(64));
  });

  test('the QR code url survives a round trip', () {
    final url = PairingUrl(
      hosts: const ['192.168.1.2', '10.0.0.3'],
      port: 7500,
      code: '012345',
      serverId: 'id',
      serverFingerprint: 'ab' * 32,
      serverName: 'My PC',
    );
    final parsed = PairingUrl.tryParse(url.toString())!;
    expect(parsed.hosts, url.hosts);
    expect(parsed.code, '012345');
    expect(parsed.serverFingerprint, url.serverFingerprint);
    expect(PairingUrl.tryParse('https://example.com'), isNull);
  });

  test('unpaired clients are refused, paired clients get the state', () async {
    final port = server.port!;
    final fp = serverTrust.identity.fingerprint;

    // Not paired: the TLS connection works, the upgrade is refused.
    final stranger = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      port,
      serverFingerprint: fp,
      trust: clientTrust,
      onGameState: (_) {},
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(
      (stranger as dynamic).isConnected,
      isFalse,
      reason: 'a client which is not paired must not get in',
    );
    stranger.close();

    // Pairing needs the pairing mode and the right code.
    await expectLater(
      pairWithServer(
        trust: clientTrust,
        host: '127.0.0.1',
        port: port,
        code: '000000',
      ),
      throwsA(isA<PairingException>()),
    );
    final session = server.startPairing();
    final wrong = session.code == '000000' ? '111111' : '000000';
    await expectLater(
      pairWithServer(
        trust: clientTrust,
        host: '127.0.0.1',
        port: port,
        code: wrong,
      ),
      throwsA(isA<PairingException>()),
    );
    // A server pinned by a QR code which is not the one answering fails.
    await expectLater(
      pairWithServer(
        trust: clientTrust,
        host: '127.0.0.1',
        port: port,
        code: session.code,
        expectedFingerprint: 'ff' * 32,
      ),
      throwsA(isA<PairingException>()),
    );
    expect(clientTrust.servers, isEmpty);

    final peer = await pairWithServer(
      trust: clientTrust,
      host: '127.0.0.1',
      port: port,
      code: session.code,
      expectedFingerprint: fp,
    );
    expect(peer.id, serverTrust.identity.id);
    expect(peer.fingerprint, fp);
    expect(serverTrust.clients.single.id, clientTrust.identity.id);
    // Both sides tell their operating system when pairing.
    expect(peer.os, ednaOperatingSystem());
    expect(clientTrust.servers.single.os, ednaOperatingSystem());
    expect(serverTrust.clients.single.os, ednaOperatingSystem());
    expect(server.pairing.value, isNull, reason: 'the code is single use');
    await expectLater(
      pairWithServer(
        trust: clientTrust,
        host: '127.0.0.1',
        port: port,
        code: session.code,
      ),
      throwsA(isA<PairingException>()),
    );

    final states = <GameStateMessage>[];
    final client = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      port,
      serverFingerprint: peer.fingerprint,
      trust: clientTrust,
      onGameState: (final state) {
        if (state != null) states.add(state);
      },
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    final cells = GalaxyCellChanges.remote.stream.first.timeout(
      const Duration(seconds: 2),
    );
    GalaxyCellChanges.local.publish({10, 0xffffffff});
    expect(await cells, {10, 0xffffffff});
    final visits = GalaxyCellChanges.remote.visits.first.timeout(
      const Duration(seconds: 2),
    );
    GalaxyCellChanges.local.publishVisits();
    await visits;
    journal.writeAsStringSync(
      '{"timestamp": "2104-04-30T11:02:00Z", "event": "Commander", '
      '"FID": "abc123", "Name": "Test Commander"}\n',
      mode: FileMode.append,
    );
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(states, isNotEmpty);
    expect(states.last.journal['Commander']!['Name'], 'Test Commander');
    expect(client.stream().isEmpty, completion(isTrue));

    // Unpairing disconnects.
    await serverTrust.forgetClient(clientTrust.identity.id);
    await Future<void>.delayed(const Duration(seconds: 1));
    expect((client as dynamic).isConnected, isFalse);
    client.close();
    await clientTrust.forgetServer(peer.id);
  });

  test('a server which moved is found where it is announced', () async {
    final port = server.port!;
    final session = server.startPairing();
    final peer = await pairWithServer(
      trust: clientTrust,
      host: '127.0.0.1',
      port: port,
      code: session.code,
    );
    // Where the server was: nothing listens there any more.
    final gone = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = gone.port;
    await gone.close();

    final reached = <String>[];
    final client = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      deadPort,
      serverFingerprint: peer.fingerprint,
      trust: clientTrust,
      onGameState: (_) {},
      alternatives: () => [(host: '127.0.0.1', port: port)],
      onReached: (final host, final port) => reached.add('$host:$port'),
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    expect((client as dynamic).isConnected, isTrue);
    expect(reached, ['127.0.0.1:$port']);

    // The server restarts: the client comes back by itself.
    await server.stop();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect((client as dynamic).isConnected, isFalse);
    WebsocketServer.listenPort = port;
    await server.start();
    WebsocketServer.listenPort = 0;
    await Future<void>.delayed(const Duration(seconds: 7));
    expect((client as dynamic).isConnected, isTrue);
    client.close();
    await serverTrust.forgetClient(clientTrust.identity.id);
    await clientTrust.forgetServer(peer.id);
  });

  test(
    'either side forgetting the other can be repaired by pairing again',
    () async {
      final port = server.port!;
      Future<PairedPeer> pair() async {
        final session = server.startPairing();
        return pairWithServer(
          trust: clientTrust,
          host: '127.0.0.1',
          port: port,
          code: session.code,
        );
      }

      final first = await pair();
      // The server forgets the client: the client is turned away with something
      // it can explain to the player.
      await serverTrust.forgetClient(clientTrust.identity.id);
      final client = PlayerJournalEventRecordSource.websocket(
        '127.0.0.1',
        port,
        serverFingerprint: first.fingerprint,
        trust: clientTrust,
        onGameState: (_) {},
      );
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(serverConnectionIssue.value, contains('Pair again'));
      client.close();
      expect(serverConnectionIssue.value, isNull);

      // Pairing anew works although the client still knows the server...
      await pair();
      expect(serverTrust.clients, hasLength(1));
      // ...and so does it after the client forgot the server while the server
      // still knows the client: no duplicate, the entry is replaced.
      await clientTrust.forgetServer(first.id);
      await pair();
      expect(serverTrust.clients, hasLength(1));
      expect(clientTrust.servers, hasLength(1));
      await clientTrust.forgetServer(first.id);
    },
  );

  test(
    'stopping and starting again right away shuts connections down',
    () async {
      final session = server.startPairing();
      final peer = await pairWithServer(
        trust: clientTrust,
        host: '127.0.0.1',
        port: server.port!,
        code: session.code,
      );
      final client = PlayerJournalEventRecordSource.websocket(
        '127.0.0.1',
        server.port!,
        serverFingerprint: peer.fingerprint,
        trust: clientTrust,
        onGameState: (_) {},
      );
      await Future<void>.delayed(const Duration(seconds: 1));
      expect((client as dynamic).isConnected, isTrue);

      // Server mode -> client mode -> server mode, without waiting.
      unawaited(server.stop());
      await server.start();
      expect(server.isRunning, isTrue);
      expect(server.pairing.value, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(
        (client as dynamic).isConnected,
        isFalse,
        reason: 'the connection of the old server is closed',
      );
      client.close();
      await clientTrust.forgetServer(peer.id);

      // And switching to client mode leaves nothing listening.
      final stoppedPort = server.port!;
      await server.stop();
      expect(server.isRunning, isFalse);
      await expectLater(
        Socket.connect(
          '127.0.0.1',
          stoppedPort,
        ).timeout(const Duration(seconds: 2)),
        throwsA(anything),
      );
    },
  );

  test('renaming a device tells the device it is paired with', () async {
    final session = server.startPairing();
    final peer = await pairWithServer(
      trust: clientTrust,
      host: '127.0.0.1',
      port: server.port!,
      code: session.code,
    );
    final client = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      server.port!,
      serverFingerprint: peer.fingerprint,
      trust: clientTrust,
      onGameState: (_) {},
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    final clientId = clientTrust.identity.id;
    String? clientNameAtServer() =>
        serverTrust.clients.where((c) => c.id == clientId).single.name;

    // The client was paired with a name, and renames itself.
    await clientTrust.renameDevice('Pixel of the Commander');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(clientNameAtServer(), 'Pixel of the Commander');

    // The server renames itself while the client is connected.
    await serverTrust.renameDevice('Gaming PC');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(clientTrust.servers.single.name, 'Gaming PC');

    // Back to the default: the default name is told, not an empty one.
    await clientTrust.renameDevice('  ');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(clientNameAtServer(), clientTrust.deviceName);
    expect(clientTrust.deviceName, isNot('localhost'));

    client.close();
    await serverTrust.renameDevice(null);
    await clientTrust.forgetServer(peer.id);
  });

  test('a client shows what the server chose for it', () async {
    clientDisplay.value = ClientDisplay.standard;
    final session = server.startPairing();
    final peer = await pairWithServer(
      trust: clientTrust,
      host: '127.0.0.1',
      port: server.port!,
      code: session.code,
    );
    final clientId = clientTrust.identity.id;
    const missions = ClientDisplay(
      page: 'missions',
      orientation: ClientOrientation.portrait,
    );
    // Chosen before the client connects: told when it does.
    await serverTrust.setClientDisplay(clientId, missions);
    final client = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      server.port!,
      serverFingerprint: peer.fingerprint,
      trust: clientTrust,
      onGameState: (_) {},
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(clientDisplay.value, missions);

    // Changed while it is connected: told at once.
    const cmdr = ClientDisplay(section: NavSection.cmdr);
    await serverTrust.setClientDisplay(clientId, cmdr);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(clientDisplay.value, cmdr);

    // Paired again, the client keeps it.
    final paired = serverTrust.clients.singleWhere((c) => c.id == clientId);
    await serverTrust.rememberClient(
      PairedPeer(
        id: paired.id,
        name: paired.name,
        fingerprint: paired.fingerprint,
        certificatePem: paired.certificatePem,
      ),
    );
    expect(
      serverTrust.clients.singleWhere((c) => c.id == clientId).display,
      cmdr,
    );

    client.close();
    clientDisplay.value = ClientDisplay.standard;
    await clientTrust.forgetServer(peer.id);
  });

  test('a client with a wrong server fingerprint does not connect', () async {
    final client = PlayerJournalEventRecordSource.websocket(
      '127.0.0.1',
      server.port!,
      serverFingerprint: 'ee' * 32,
      trust: clientTrust,
      onGameState: (_) {},
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    expect((client as dynamic).isConnected, isFalse);
    client.close();
  });

  test(
    'a browser without client certificate gets the reachability probe',
    () async {
      // The redirect of Frontier arrives like this, see `FrontierAuth`.
      final client = HttpClient()..badCertificateCallback = (_, _, _) => true;
      final request = await client.getUrl(
        Uri.parse('https://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      expect(response.statusCode, HttpStatus.ok);
      await response.drain<void>();
      client.close(force: true);
    },
  );

  test('only paired apps get the logos, by their certificate', () async {
    // The server has no logo to hand out without asking the websites; it
    // must not, in a test.
    ExternalAccess.allowed = false;
    addTearDown(() => ExternalAccess.allowed = true);
    final fp = serverTrust.identity.fingerprint;
    Future<int> logo(final PinnedClient pinned) async {
      try {
        final request = await pinned.client.getUrl(
          Uri.parse(
            'https://127.0.0.1:${server.port}/emergency/logos/fuelRats',
          ),
        );
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      } finally {
        pinned.client.close(force: true);
      }
    }

    // Without a certificate (an unpaired one does not even get through TLS).
    expect(await logo(PinnedClient(null, pinnedFingerprint: fp)), 403);
    final session = server.startPairing();
    final peer = await pairWithServer(
      trust: clientTrust,
      host: '127.0.0.1',
      port: server.port!,
      code: session.code,
    );
    expect(
      await logo(PinnedClient(clientTrust.identity, pinnedFingerprint: fp)),
      isNot(403),
    );
    await clientTrust.forgetServer(peer.id);
  });

  test('the page of the Frontier login shows text, not markup', () async {
    server.onAuthCallback = (_) async => 'Logged in as <script>x</script>';
    addTearDown(() => server.onAuthCallback = null);
    final client = HttpClient()..badCertificateCallback = (_, _, _) => true;
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(
      Uri.parse('https://127.0.0.1:${server.port}/oauth/callback?code=c'),
    );
    final page = await (await request.close()).transform(utf8.decoder).join();
    expect(page, contains('Logged in as &lt;script&gt;x&lt;&#47;script&gt;'));
    expect(page, isNot(contains('<script>')));
  });

  test('plain http is not spoken', () async {
    final socket = await Socket.connect('127.0.0.1', server.port!);
    socket.write('GET / HTTP/1.1\r\nHost: x\r\n\r\n');
    final received = await socket
        .fold<List<int>>([], (a, b) => a..addAll(b))
        .timeout(const Duration(seconds: 3), onTimeout: () => <int>[]);
    expect(utf8.decode(received, allowMalformed: true), isNot(contains('200')));
    socket.destroy();
  });
}

/// A store of preferences of its own, for the second instance.
Future<SharedPreferencesWithCache> _emptyPreferences() =>
    SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    );
