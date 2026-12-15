import 'dart:async' show Completer;
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart' show Listenable, ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' show join;

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/secrets/secrets.dart' show Secrets;
import 'package:edna/frontier/frontier_auth.dart'
    show AuthTransport, FrontierAuth;
import 'package:edna/frontier/frontier_cache.dart'
    show FrontierCache, ednaFrontierCacheFile, frontierCacheFile;
import 'package:edna/frontier/frontier_oauth.dart'
    show FrontierOAuth, FrontierSession, debugFrontierBuiltInClientId;
import 'package:edna/input/action_emitter.dart' show ActionException;
import 'package:edna/network/protocol.dart'
    show AuthRequest, AuthStateMessage, FrontierAuthStatus, Protocol;

import 'fake_frontier.dart';
import '../mock_preferences.dart';
import '../secrets/memory_secret_store.dart';

/// The address a browser in the same network reaches this fake server at.
const String _address = '192.168.1.7:7500';

/// A stored login of a player, as E.D.N.A. keeps it in the credential store.
String _stored({
  final bool expired = false,
  final String clientId = 'edna-test',
}) => FrontierSession(
  accessToken: 'at-old',
  expiresAt: expired
      ? DateTime.now().subtract(const Duration(hours: 1))
      : DateTime.now().add(const Duration(hours: 1)),
  refreshToken: 'rt-old',
  user: 'Hull Serena',
  clientId: clientId,
).toJsonString();

/// Puts [session] in the credential store, as a run of before left it.
void _keepSession(final String? session) => Secrets.instance = Secrets(
  store: MemorySecretStore()..secrets.addAll({'frontier.session': ?session}),
);

/// The login kept, once it is.
Future<String?> _kept() async {
  await Secrets.instance.saved;
  return Secrets.instance['frontier.session'];
}

void main() {
  late FrontierAuth auth;
  late List<AuthStateMessage> broadcast;

  setUp(() async {
    mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
    await EdnaAppSettings().initialize();
    auth = FrontierAuth();
    broadcast = <AuthStateMessage>[];
  });

  /// What an instance in server mode does: it talks to [frontier] itself and
  /// tells its connected clients about every step.
  void startServer({
    final FakeFrontier? frontier,
    final List<String> endpoints = const <String>[_address],
  }) {
    auth.configure(
      EdnaAppMode.server,
      redirectEndpoints: () => endpoints,
      broadcast: broadcast.add,
      oauth: () => FrontierOAuth(
        clientId: EdnaAppSettings().frontierClientId ?? '',
        httpClient: (frontier ?? FakeFrontier()).client(),
      ),
    );
  }

  group('server', () {
    test(
      'a login offers the Frontier page and shows it to every client',
      () async {
        startServer();

        await auth.login();

        final url = Uri.parse(auth.state.loginUrl!);
        expect(url.host, 'auth.frontierstore.net');
        expect(
          url.queryParameters['redirect_uri'],
          // Not the address of the endpoint but the loopback of this machine,
          // over HTTPS (Frontier refuses plain HTTP): the client id E.D.N.A. logs
          // in with is registered for it, so no install needs to configure
          // anything, see `FrontierAuth.redirectUri`.
          'https://localhost:7500${Protocol.authCallbackPath}',
        );
        expect(auth.state.status, FrontierAuthStatus.awaitingLogin);
        // Clients show the very same state, they never build one of their own.
        expect(broadcast.last, auth.state);
      },
    );

    test('the redirect of the browser logs the player in everywhere', () async {
      final frontier = FakeFrontier(user: frontierAccount());
      startServer(frontier: frontier);
      await auth.login();
      final state = Uri.parse(auth.state.loginUrl!).queryParameters['state']!;

      final whatThePlayerReads = await auth.handleCallback({
        'state': state,
        'code': 'code-1',
      });

      expect(whatThePlayerReads, contains('Hull Serena'));
      expect(auth.state.status, FrontierAuthStatus.loggedIn);
      expect(auth.state.user, 'Hull Serena');
      expect(await auth.accessToken(), 'at-1');
      // The login outlives this run of the app.
      expect(await _kept(), contains('at-1'));
      // Clients learn the name of the player and nothing else: no token, no
      // refresh token, no account details.
      expect(broadcast.last.status, FrontierAuthStatus.loggedIn);
      expect(broadcast.last.user, 'Hull Serena');
      expect(broadcast.last.encode(), isNot(contains('at-1')));
    });

    test(
      'a stored login comes back without the player doing anything',
      () async {
        mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
        _keepSession(_stored());
        await EdnaAppSettings().initialize();
        final frontier = FakeFrontier();

        startServer(frontier: frontier);
        await settle();

        expect(auth.state.status, FrontierAuthStatus.loggedIn);
        expect(auth.state.user, 'Hull Serena');
        expect(frontier.received, isEmpty);
      },
    );

    test('a stored login which ran out is renewed in secret', () async {
      mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
      _keepSession(_stored(expired: true));
      await EdnaAppSettings().initialize();
      final frontier = FakeFrontier(
        tokens: const <Map<String, Object?>>[
          <String, Object?>{'access_token': 'at-2', 'expiry': 4102444800},
        ],
      );

      startServer(frontier: frontier);
      await settle();

      expect(await auth.accessToken(), 'at-2');
      expect(frontier.tokenRequests.first['grant_type'], 'refresh_token');
      expect(frontier.tokenRequests.first['refresh_token'], 'rt-old');
      // Frontier replaced the refresh token, so the stored login has to be the
      // new one.
      expect(await _kept(), contains('at-2'));
    });

    test('renewals asked for at once ask Frontier once', () async {
      mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
      _keepSession(_stored());
      await EdnaAppSettings().initialize();
      final frontier = FakeFrontier(
        tokens: const <Map<String, Object?>>[
          <String, Object?>{
            'access_token': 'at-2',
            'refresh_token': 'rt-2',
            'expiry': 4102444800,
          },
        ],
      );

      startServer(frontier: frontier);
      await settle();

      // Frontier replaces the refresh token with each renewal: a second one
      // sent along would fail and end the login.
      final tokens = await Future.wait([
        auth.renewedAccessToken(),
        auth.renewedAccessToken(),
        auth.renewedAccessToken(),
      ]);
      expect(tokens, ['at-2', 'at-2', 'at-2']);
      expect(frontier.tokenRequests, hasLength(1));
      expect(auth.state.status, FrontierAuthStatus.loggedIn);
    });

    test('a renewal which comes back after a logout is thrown away', () async {
      mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
      _keepSession(_stored());
      await EdnaAppSettings().initialize();
      final gate = Completer<void>();
      final frontier = FakeFrontier(tokenGate: gate.future);

      startServer(frontier: frontier);
      await settle();

      final renewal = auth.renewedAccessToken();
      await auth.logout();
      gate.complete();
      expect(await renewal, isNull);
      expect(auth.state.status, FrontierAuthStatus.loggedOut);
      expect(await auth.accessToken(), isNull);
      expect(await _kept(), isNull);
    });

    test('a login which cannot be renewed ends', () async {
      mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
      _keepSession(_stored(expired: true));
      await EdnaAppSettings().initialize();
      // A Frontier which refuses every token request.
      final frontier = FakeFrontier(
        tokenStatus: 400,
        tokenError: 'invalid_grant',
      );

      startServer(frontier: frontier);
      await settle();

      expect(auth.state.status, FrontierAuthStatus.loggedOut);
      expect(await auth.accessToken(), isNull);
      expect(await _kept(), isNull);
    });

    test('a renewal Frontier postpones keeps the login', () async {
      mockPreferences(<String, Object>{'frontier.clientId': 'edna-test'});
      _keepSession(_stored(expired: true));
      await EdnaAppSettings().initialize();
      // A Frontier which asks for a pause.
      final frontier = FakeFrontier(
        tokenStatus: 429,
        tokenHeaders: const {'retry-after': '600'},
      );

      startServer(frontier: frontier);
      await settle();

      expect(auth.state.status, FrontierAuthStatus.loggedIn);
      expect(await _kept(), contains('rt-old'));
      // No token now, and Frontier is not asked again during the pause.
      expect(await auth.accessToken(), isNull);
      expect(frontier.tokenRequests, hasLength(1));
    });

    test('an account without a game account ends the login once', () async {
      final frontier = FakeFrontier(user: frontierAccount());
      startServer(frontier: frontier);
      await auth.login();
      await auth.handleCallback({
        'state': Uri.parse(auth.state.loginUrl!).queryParameters['state']!,
        'code': 'code-1',
      });

      auth.endWithoutGameAccount();

      expect(auth.state.status, FrontierAuthStatus.failed);
      expect(auth.state.message, contains('no Elite Dangerous game account'));
      expect(broadcast.last, auth.state);
      expect(await auth.accessToken(), isNull);
      expect(await _kept(), isNull);
      // Said once: nothing changes when it comes again.
      final told = broadcast.length;
      auth.endWithoutGameAccount();
      expect(broadcast, hasLength(told));
    });

    test('logging out throws the tokens away', () async {
      startServer();
      await auth.login();
      await auth.handleCallback({
        'state': Uri.parse(auth.state.loginUrl!).queryParameters['state']!,
        'code': 'code-1',
      });

      await auth.logout();

      expect(auth.state.status, FrontierAuthStatus.loggedOut);
      expect(await auth.accessToken(), isNull);
      expect(await _kept(), isNull);
      expect(broadcast.last.status, FrontierAuthStatus.loggedOut);
    });

    test('what Frontier answered is kept and goes with the login', () async {
      // A file of this test instead of the one of the player.
      final dir = Directory.systemTemp.createTempSync('edna_frontier_cache_');
      frontierCacheFile = () => File(join(dir.path, 'frontier_cache.db'));
      await FrontierCache().close();
      addTearDown(() async {
        await FrontierCache().close();
        frontierCacheFile = ednaFrontierCacheFile;
        dir.deleteSync(recursive: true);
      });

      final frontier = FakeFrontier(user: frontierAccount());
      final oauth = FrontierOAuth(
        clientId: 'edna-test',
        cache: FrontierCache(),
        httpClient: frontier.client(),
      );
      auth.configure(
        EdnaAppMode.server,
        redirectEndpoints: () => const <String>[_address],
        broadcast: broadcast.add,
        oauth: () => oauth,
      );
      await auth.login();
      await auth.handleCallback({
        'state': Uri.parse(auth.state.loginUrl!).queryParameters['state']!,
        'code': 'code-1',
      });

      expect(await oauth.displayName('at-1'), 'Hull Serena');
      final askedSoFar = frontier.received.length;
      // The answer of Frontier is kept, so it is not asked for again and the
      // player does not wait for one.
      expect(await oauth.displayName('at-1'), 'Hull Serena');
      expect(frontier.received.length, askedSoFar);
      expect(
        await FrontierCache().read(FrontierOAuth.accountUrl),
        // Only the name: nothing else of the account details is kept.
        <String, Object?>{'name': 'Hull Serena'},
      );

      await auth.logout();
      // What was answered for a login which is over is dropped, which happens
      // in the background.
      await settle();

      expect(await FrontierCache().read(FrontierOAuth.accountUrl), isNull);
    });

    test('a redirect nobody waited for logs nobody in', () async {
      final frontier = FakeFrontier();
      startServer(frontier: frontier);
      await auth.login();

      final whatThePlayerReads = await auth.handleCallback({
        'state': 'state-of-another-login',
        'code': 'code-1',
      });

      expect(whatThePlayerReads, contains('did not work'));
      expect(auth.state.status, FrontierAuthStatus.failed);
      expect(broadcast.last.status, FrontierAuthStatus.failed);
      expect(frontier.tokenRequests, isEmpty);
    });

    test('a client of this server can ask for both', () async {
      startServer();

      await auth.handleAuthRequest(AuthRequest.login);
      expect(auth.state.status, FrontierAuthStatus.awaitingLogin);

      await auth.handleAuthRequest(AuthRequest.logout);
      expect(auth.state.status, FrontierAuthStatus.loggedOut);
    });

    test('without a client id the player is told what to do', () async {
      mockPreferences(<String, Object>{});
      await EdnaAppSettings().initialize();
      startServer();

      await auth.login();

      expect(auth.state.status, FrontierAuthStatus.failed);
      expect(auth.state.message, contains('client id'));
    });

    test('a server which could not take port 7500 says so', () async {
      startServer(endpoints: const <String>[]);

      await auth.login();

      expect(auth.state.status, FrontierAuthStatus.failed);
      expect(auth.state.message, contains('port 7500'));
    });

    test(
      'a build without a client id logs in with the one the player enters',
      () async {
        mockPreferences(<String, Object>{});
        await EdnaAppSettings().initialize();
        auth.configure(
          EdnaAppMode.server,
          redirectEndpoints: () => const <String>[_address],
          broadcast: broadcast.add,
        );
        expect(auth.hasClientId, isFalse);

        await auth.login();
        expect(auth.state.status, FrontierAuthStatus.failed);
        expect(auth.state.message, contains('no Frontier client id'));

        // Not a UUID: not kept.
        EdnaAppSettings().frontierClientId = 'edna-test';
        await settle();
        expect(EdnaAppSettings().frontierClientId, isNull);
        expect(auth.hasClientId, isFalse);

        EdnaAppSettings().frontierClientId =
            ' 72674C25-F965-44D3-B09F-148DF41CB6A5 ';
        await settle();
        expect(auth.hasClientId, isTrue);
        await auth.login();
        expect(auth.state.status, FrontierAuthStatus.awaitingLogin);
        expect(
          Uri.parse(auth.state.loginUrl!).queryParameters['client_id'],
          '72674c25-f965-44d3-b09f-148df41cb6a5',
        );
        auth.configure(EdnaAppMode.client);
      },
    );
  });

  group('release build', () {
    const builtIn = '72674c25-f965-44d3-b09f-148df41cb6a5';
    const developers = '0e3c1f5a-7d2b-4c8e-9a61-2f4b8d7c6e10';

    setUp(() => debugFrontierBuiltInClientId = builtIn);
    tearDown(() {
      debugFrontierBuiltInClientId = null;
      auth.configure(EdnaAppMode.client);
    });

    /// A server as the app starts it, with what a developer's build of
    /// before left in the preferences, and [session] kept.
    Future<void> startRelease({final String? session}) async {
      mockPreferences(<String, Object>{
        'frontier.clientId': developers,
      });
      _keepSession(session);
      await EdnaAppSettings().initialize();
      auth.configure(
        EdnaAppMode.server,
        redirectEndpoints: () => const <String>[_address],
        broadcast: broadcast.add,
      );
      await settle();
    }

    test(
      'logs in with the built-in client id, keeping the developer one',
      () async {
        await startRelease();

        await auth.login();

        final query = Uri.parse(auth.state.loginUrl!).queryParameters;
        expect(query['client_id'], builtIn);
        expect(
          query['redirect_uri'],
          'https://localhost:7500${Protocol.authCallbackPath}',
        );
        // Kept for the next developer build.
        expect(EdnaAppSettings().frontierClientId, developers);
      },
    );

    test('drops a login made with the developer client id', () async {
      await startRelease(session: _stored(clientId: developers));

      expect(auth.state.status, FrontierAuthStatus.failed);
      expect(auth.state.message, contains('another Frontier client id'));
      expect(await _kept(), isNull);
      expect(EdnaAppSettings().frontierClientId, developers);
    });

    test('keeps a login made with the built-in client id', () async {
      await startRelease(session: _stored(clientId: builtIn));

      expect(auth.state.status, FrontierAuthStatus.loggedIn);
      expect(await _kept(), contains('at-old'));
    });
  });

  group('client', () {
    late _FakeServer server;

    setUp(() {
      server = _FakeServer();
      auth.configure(EdnaAppMode.client, transport: server);
    });

    test('a login is a request to the server, never to Frontier', () async {
      await auth.login();

      expect(server.requests, <String>['login']);
      expect(auth.isServer, isFalse);
    });

    test('the player sees what the server reports', () async {
      await auth.login();
      server.report(
        const AuthStateMessage(
          FrontierAuthStatus.awaitingLogin,
          loginUrl: 'https://auth.frontierstore.net/auth?state=abc',
        ),
      );

      expect(auth.state.status, FrontierAuthStatus.awaitingLogin);
      expect(auth.state.loginUrl, contains('state=abc'));

      server.report(
        const AuthStateMessage(
          FrontierAuthStatus.loggedIn,
          user: 'Hull Serena',
        ),
      );
      expect(auth.state.user, 'Hull Serena');
      // A client holds no tokens, not even a copy of the name beyond what the
      // server shows.
      expect(auth.session, isNull);
      expect(await auth.accessToken(), isNull);
    });

    test('a logout is a request to the server too', () async {
      await auth.logout();

      expect(server.requests, <String>['logout']);
    });

    test('a lost connection is not a login', () async {
      server.report(
        const AuthStateMessage(
          FrontierAuthStatus.loggedIn,
          user: 'Hull Serena',
        ),
      );

      server.connected = false;

      expect(auth.state.status, FrontierAuthStatus.loggedOut);
    });

    test('a request which cannot be delivered is reported', () async {
      server.connected = false;

      await auth.login();

      expect(auth.state.status, FrontierAuthStatus.failed);
      // Worded for the player, not as a dump of an exception class.
      expect(auth.state.message, 'No connection to the E.D.N.A. server.');

      // Once the server answers again, its state is shown again.
      server.connected = true;
      server.report(const AuthStateMessage(FrontierAuthStatus.loggedOut));
      expect(auth.state.status, FrontierAuthStatus.loggedOut);
    });

    test('without a server there is nothing to ask', () async {
      auth.configure(EdnaAppMode.client);

      await auth.login();

      expect(auth.state.status, FrontierAuthStatus.failed);
      expect(auth.state.message, contains('server'));
    });
  });
}

/// Lets the login an instance restores in the background come to an end.
Future<void> settle() async {
  for (var attempt = 0; attempt < 10; attempt++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// The connection of a client instance to its server, as far as logins go: the
/// requests it takes and the states it tells.
class _FakeServer implements AuthTransport {
  _FakeServer();

  /// The requests this server was asked for, in order.
  final List<String> requests = <String>[];

  final ValueNotifier<AuthStateMessage?> state =
      ValueNotifier<AuthStateMessage?>(null);

  bool _connected = true;

  /// Whether requests can still be delivered - a connection which is gone
  /// leaves its clients without a login state, as
  /// `WebsocketPlayerJournalEventRecordSource` does.
  bool get connected => _connected;

  set connected(final bool value) {
    _connected = value;
    if (!value) {
      state.value = null;
    }
  }

  /// What the server tells its clients about the login.
  void report(final AuthStateMessage message) => state.value = message;

  @override
  bool get isConnected => connected;

  @override
  AuthStateMessage? get authState => connected ? state.value : null;

  @override
  Listenable? get authChanges => state;

  @override
  Future<void> requestLogin() => _ask('login');

  @override
  Future<void> requestLogout() => _ask('logout');

  Future<void> _ask(final String what) async {
    if (!connected) {
      throw const ActionException('No connection to the E.D.N.A. server.');
    }
    requests.add(what);
  }
}
