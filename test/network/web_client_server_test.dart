import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:edna/data/remote_data.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/network/web_client.dart';
import 'package:edna/network/websocket_server.dart';
import 'package:edna/theme/hud_colors.dart';
import 'package:edna/web_client/web_connection.dart';
import 'package:http/http.dart' as http_pkg;
import 'package:http/io_client.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';
import '../mock_preferences.dart';

// No TestWidgetsFlutterBinding: it mocks HttpClient, see websocket_server_https_test.
void main() {
  late EdnaTrust trust;
  late Directory web;
  late WebsocketServer server;
  late HttpClient http;
  late String origin;

  setUpAll(() async {
    mockPreferences({});
    trust = await EdnaTrust().initialize();
  });

  setUp(() async {
    web = Directory.systemTemp.createTempSync('edna_web');
    File('${web.path}/index.html').writeAsStringSync('<html>edna</html>');
    File('${web.path}/main.dart.js').writeAsStringSync('console.log(1)');
    File('${web.path}/.secret').writeAsStringSync('no');
    Directory('${web.path}/..').createSync();
    server = WebsocketServer();
    await server.start();
    server.webClient = WebClientAssets(web);
    http = HttpClient()..badCertificateCallback = (_, _, _) => true;
    origin = 'https://127.0.0.1:${server.port}';
  });

  tearDown(() async {
    http.close(force: true);
    await server.stop();
    web.deleteSync(recursive: true);
    for (final c in trust.clients.toList()) {
      await trust.forgetClient(c.id);
    }
  });

  Future<(int, String, HttpHeaders)> get(
    final String path, {
    final String? accept,
  }) async {
    final request = await http.getUrl(Uri.parse('$origin$path'));
    if (accept != null) request.headers.set('accept', accept);
    final response = await request.close();
    return (
      response.statusCode,
      await utf8.decodeStream(response),
      response.headers,
    );
  }

  Future<(int, Map<String, dynamic>)> pair(
    final String code, {
    final String? withOrigin,
  }) async {
    final request = await http.postUrl(
      Uri.parse('$origin${Protocol.webPairPath}'),
    );
    request.headers.set('origin', withOrigin ?? origin);
    request.write(jsonEncode({'code': code, 'name': 'Phone browser'}));
    final response = await request.close();
    return (
      response.statusCode,
      jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>,
    );
  }

  test('serves the page to browsers and the probe to apps', () async {
    final page = await get('/', accept: 'text/html,*/*');
    expect(page.$1, 200);
    expect(page.$2, contains('edna'));
    expect(page.$3.value('x-frame-options'), 'DENY');
    final probe = await get('/', accept: 'application/json');
    expect(jsonDecode(probe.$2)['app'], 'edna');
    expect((await get('/main.dart.js')).$2, contains('console'));
  });

  test('serves the fallback fonts, which browsers would else fetch from '
      'Google Fonts', () async {
    const font = 'fonts/fallback/notocoloremoji/v39/abc.0.woff2';
    File('${web.path}/$font')
      ..createSync(recursive: true)
      ..writeAsStringSync('wOF2');
    final response = await get('/$font');
    expect(response.$1, 200);
    expect(response.$2, 'wOF2');
    expect(response.$3.contentType?.mimeType, 'font/woff2');
  });

  test('refuses hidden files and paths leaving the directory', () async {
    expect((await get('/.secret')).$2, isNot('no'));
    final assets = WebClientAssets(web);
    expect(assets.resolve('/../etc/passwd'), isNull);
    expect(assets.resolve('/%2e%2e/x'), isNull);
    expect(assets.resolve('/.secret'), isNull);
    expect(assets.resolve('/main.dart.js'), isNotNull);
  });

  test('says so when there is no web client', () async {
    server.webClient = null;
    final page = await get('/', accept: 'text/html');
    expect(page.$1, 503);
    expect(page.$2, contains('web client'));
  });

  test(
    'pairing needs the pairing mode, the code and the same origin',
    () async {
      expect((await pair('123456')).$1, 409);
      final session = server.startPairing();
      expect(
        (await pair(session.code, withOrigin: 'https://evil.example')).$1,
        403,
      );
      final wrong = session.code == '000000' ? '111111' : '000000';
      final bad = await pair(wrong);
      expect(bad.$1, 403);
      expect(bad.$2['attemptsLeft'], 4);
      final ok = await pair(session.code);
      expect(ok.$1, 200);
      expect(ok.$2['token'], isA<String>());
      expect(server.pairing.value, isNull, reason: 'pairing ends on success');
      expect(
        trust.clients.any((c) => c.fingerprint.startsWith('web-')),
        isTrue,
      );
      // The token itself is not stored.
      expect(
        trust.clients.any(
          (c) => c.toJson().toString().contains('${ok.$2['token']}'),
        ),
        isFalse,
      );
    },
  );

  Future<WebSocket> connect({final String? withOrigin}) => WebSocket.connect(
    'wss://127.0.0.1:${server.port}/',
    headers: {'origin': withOrigin ?? origin},
    customClient: http,
  );

  test('no game state is built without authenticated clients', () async {
    final hud = HudColors();
    final original = hud.scheme;
    addTearDown(() => hud.scheme = original);
    var builds = 0;
    StateSections.instance.register(
      StateSection(
        name: 'broadcastProbe',
        produce: () {
          builds++;
          return null;
        },
        apply: (_) {},
      ),
    );
    final browser = await connect();
    final closed = browser.drain<void>();
    hud.scheme = HudScheme.values.firstWhere((s) => s != original);
    expect(builds, 0);
    await browser.close();
    await closed;
  });

  test('a paired browser gets the state, an unknown one is closed', () async {
    final session = server.startPairing();
    final token = (await pair(session.code)).$2['token'] as String;

    final stranger = await connect();
    final strangerEvents = stranger.toList();
    stranger.add(const WebAuthMessage('nope').encode());
    await strangerEvents;
    expect(stranger.closeCode, Protocol.unpairedCloseCode);

    final browser = await connect();
    final messages = StreamController<String>();
    browser.listen((m) => messages.add(m as String));
    // Nothing is said before the browser identified itself.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(messages.hasListener, isFalse);
    browser.add(WebAuthMessage(token).encode());
    final seen = <String>[];
    await for (final m in messages.stream.take(2)) {
      seen.add(m);
    }
    expect(seen.any((m) => GameStateMessage.tryDecode(m) != null), isTrue);

    // Unpairing disconnects the browser.
    final peer = trust.clients.firstWhere(
      (c) => c.fingerprint.startsWith('web-'),
    );
    await trust.forgetClient(peer.id);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(browser.closeCode, Protocol.unpairedCloseCode);
    expect(server.isClientConnected(peer.fingerprint), isFalse);
  });

  test('only a paired browser gets the logos, by its token', () async {
    // The server has no logo to hand out without asking the websites; it
    // must not, in a test.
    ExternalAccess.allowed = false;
    addTearDown(() => ExternalAccess.allowed = true);
    Future<int> logo([final String? token]) async {
      final request = await http.getUrl(
        Uri.parse('$origin/emergency/logos/fuelRats'),
      );
      if (token != null) request.headers.set('authorization', 'Bearer $token');
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    expect(await logo(), 403);
    expect(await logo('nope'), 403);
    final session = server.startPairing();
    final token = (await pair(session.code)).$2['token'] as String;
    expect(await logo(token), isNot(403));
    await trust.forgetClient(
      trust.clients.firstWhere((c) => c.fingerprint.startsWith('web-')).id,
    );
    expect(await logo(token), 403);
  });

  test('a page of another site cannot open the socket', () async {
    await expectLater(
      connect(withOrigin: 'https://evil.example'),
      throwsA(isA<WebSocketException>()),
    );
  });

  test('a browser which stays silent is dropped', () async {
    final silent = await connect();
    final done = Completer<void>();
    silent.listen((_) {}, onDone: done.complete);
    await done.future.timeout(const Duration(seconds: 8));
    expect(silent.closeCode, Protocol.unpairedCloseCode);
  });

  group('WebClientConnection', () {
    late WebClientConnection connection;
    final states = <GameStateMessage?>[];

    setUp(() {
      mockPreferences({});
      states.clear();
      connection = WebClientConnection(
        origin: Uri.parse(origin),
        connector: (uri) => IOWebSocketChannel.connect(
          uri,
          headers: {'origin': origin},
          customClient: http,
        ),
        client: _WithOrigin(IOClient(http), origin),
        retryDelay: const Duration(milliseconds: 200),
        onGameState: states.add,
      );
    });

    tearDown(() => connection.close());

    Future<void> until(final bool Function() condition) async {
      final end = DateTime.now().add(const Duration(seconds: 10));
      while (!condition()) {
        if (DateTime.now().isAfter(end)) fail('timed out');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    test('explains why pairing did not work', () async {
      await connection.start();
      expect(connection.state, WebLinkState.needsPairing);
      expect(await connection.pair('123456', 'x'), contains('pairing mode'));
      final session = server.startPairing();
      final wrong = session.code == '000000' ? '111111' : '000000';
      expect(await connection.pair(wrong, 'x'), contains('4 attempts left'));
      expect(connection.state, WebLinkState.needsPairing);
    });

    test('pairs, follows the server, and notices being unpaired', () async {
      await connection.start();
      final session = server.startPairing();
      expect(await connection.pair(session.code, 'Tablet'), isNull);
      await until(() => connection.state == WebLinkState.connected);
      expect(connection.isConnected, isTrue);
      await until(() => states.any((s) => s != null));
      expect(trust.clients.single.name, 'Tablet');

      // A browser which comes back later is let in with its stored token.
      final again = WebClientConnection(
        origin: Uri.parse(origin),
        connector: (uri) => IOWebSocketChannel.connect(
          uri,
          headers: {'origin': origin},
          customClient: http,
        ),
        client: _WithOrigin(IOClient(http), origin),
      );
      await again.start();
      await until(() => again.state == WebLinkState.connected);
      again.close();

      await trust.forgetClient(trust.clients.first.id);
      await until(() => connection.state == WebLinkState.unpaired);
      expect(states.last, isNull);
      expect(connection.message, contains('not paired'));
    });

    test(
      'a client gets Galnet and EDSM data through its server, cached',
      () async {
        var asked = 0;
        RemoteData.instance.direct = (kind, params) async {
          asked++;
          return kind == DataKind.edsmSearch
              ? [
                  {'name': 'Sol'},
                ]
              : {'kind': kind.name, ...params};
        };
        addTearDown(() => RemoteData.instance.direct = null);
        await connection.start();
        final session = server.startPairing();
        await connection.pair(session.code, 'Tablet');
        await until(() => connection.state == WebLinkState.connected);

        final client = RemoteData(persist: false)
          ..remote = connection.fetchData;
        // The server keeps answers in SQLite between runs: ask for something it
        // cannot have been asked before.
        final name = 'Sol-${DateTime.now().microsecondsSinceEpoch}';
        final first = await client.get(DataKind.edsmSystem, {'name': name});
        expect(first, {'kind': 'edsmSystem', 'name': name});
        expect(await client.get(DataKind.edsmSystem, {'name': name}), first);
        expect(asked, 1, reason: 'the second answer comes from the cache');

        RemoteData.instance.direct = (_, _) async => throw Exception('down');
        final other = RemoteData(persist: false)..remote = connection.fetchData;
        await expectLater(
          other.get(DataKind.galnet, {'language': 'xx-$name'}),
          throwsException,
        );
      },
    );
  });
}

/// Browsers add the `Origin` of the page to every request by themselves.
class _WithOrigin extends http_pkg.BaseClient {
  _WithOrigin(this._inner, this._origin);
  final http_pkg.Client _inner;
  final String _origin;

  @override
  Future<http_pkg.StreamedResponse> send(http_pkg.BaseRequest request) {
    request.headers['origin'] = _origin;
    return _inner.send(request);
  }
}
