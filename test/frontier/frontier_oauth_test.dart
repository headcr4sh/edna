import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Client, ClientException;
import 'package:http/testing.dart' show MockClient;

import 'package:edna/frontier/frontier_oauth.dart';
import 'package:edna/version.dart' show ednaUserAgent;

import 'fake_frontier.dart';

const String _redirectUri = 'https://192.168.1.7:7500/oauth/callback';

/// What the address of a fresh login has to look like: one random URL safe
/// value for the state, one for the PKCE proof key, both base64url without
/// padding, which is 43 characters for the 32 bytes E.D.N.A. uses.
final RegExp _pkceValue = RegExp(r'^[A-Za-z0-9_-]{43}$');

void main() {
  group('loginUrl', () {
    test('asks Frontier for an authorization code with PKCE', () {
      final url = Uri.parse(_oauth().loginUrl(redirectUri: _redirectUri));

      expect(
        '${url.scheme}://${url.host}${url.path}',
        'https://auth.frontierstore.net/auth',
      );
      // Everything but the state and the challenge is fixed.
      expect(
        {
          for (final key in [
            'response_type',
            'client_id',
            'redirect_uri',
            'scope',
            'audience',
            'code_challenge_method',
          ])
            key: url.queryParameters[key],
        },
        <String, String?>{
          'response_type': 'code',
          'client_id': 'edna-test',
          'redirect_uri': _redirectUri,
          'scope': 'auth capi',
          'audience': 'all',
          'code_challenge_method': 'S256',
        },
      );
      expect(url.queryParameters['state'], matches(_pkceValue));
      expect(url.queryParameters['code_challenge'], matches(_pkceValue));
    });

    test('waits for a different answer for every attempt', () {
      final oauth = _oauth();

      final first = Uri.parse(oauth.loginUrl(redirectUri: _redirectUri));
      final second = Uri.parse(oauth.loginUrl(redirectUri: _redirectUri));

      expect(
        first.queryParameters['state'],
        isNot(second.queryParameters['state']),
      );
      expect(
        first.queryParameters['code_challenge'],
        isNot(second.queryParameters['code_challenge']),
      );
    });
  });

  group('completeLogin', () {
    test(
      'exchanges the code of the redirect for the session Frontier hands out',
      () async {
        final frontier = FakeFrontier(user: frontierAccount());
        final oauth = _oauth(httpClient: frontier.client());
        final login = Uri.parse(oauth.loginUrl(redirectUri: _redirectUri));

        final session = await oauth.completeLogin({
          'state': login.queryParameters['state']!,
          'code': 'code-1',
        });

        expect(session.accessToken, 'at-1');
        expect(session.refreshToken, 'rt-1');
        expect(session.user, 'Hull Serena');
        expect(session.isExpired, isFalse);

        final token = frontier.received.firstWhere(
          (r) => r.url.path == '/token',
        );
        expect(token.url.toString(), 'https://auth.frontierstore.net/token');
        expect(token.bodyFields, <String, String>{
          'grant_type': 'authorization_code',
          'code': 'code-1',
          'redirect_uri': _redirectUri,
          'client_id': 'edna-test',
          // Frontier only gives the code back with the key whose hash it was
          // shown when the login started.
          'code_verifier': token.bodyFields['code_verifier']!,
        });
        expect(token.bodyFields['code_verifier'], matches(_pkceValue));
        // What redeems the code is the key whose hash Frontier was shown when
        // the login started - without that a stolen code is worth nothing.
        expect(
          FrontierOAuth.pkceChallengeOf(token.bodyFields['code_verifier']!),
          login.queryParameters['code_challenge'],
        );

        // The name of the player is looked up with the new token.
        final me = frontier.received.firstWhere((r) => r.url.path == '/me');
        expect(me.headers['authorization'], 'Bearer at-1');
      },
    );

    test('tells Frontier who asks: the User-Agent of E.D.N.A.', () async {
      final frontier = FakeFrontier(user: frontierAccount());
      final oauth = _oauth(httpClient: frontier.client());

      await oauth.completeLogin({'state': _start(oauth), 'code': 'code-1'});

      expect(frontier.received.map((r) => r.url.path), ['/token', '/me']);
      for (final request in frontier.received) {
        expect(request.headers['user-agent'], ednaUserAgent);
      }
    });

    test('a pause Frontier asks for is kept, not a failed login', () async {
      final frontier = FakeFrontier(
        tokenStatus: 429,
        tokenHeaders: const {'retry-after': '120'},
      );
      final oauth = _oauth(httpClient: frontier.client());
      final session = FrontierSession(
        accessToken: 'at-old',
        expiresAt: DateTime.now(),
        refreshToken: 'rt-old',
      );

      await expectLater(
        oauth.refresh(session),
        throwsA(
          isA<FrontierAuthException>().having(
            (e) => e.temporary,
            'temporary',
            isTrue,
          ),
        ),
      );
      expect(oauth.backoff.waiting, isTrue);
      // Within the pause, Frontier is not asked at all.
      await expectLater(
        oauth.refresh(session),
        throwsA(isA<FrontierAuthException>()),
      );
      expect(frontier.tokenRequests, hasLength(1));
    });

    test(
      'a failure of Frontier itself is a pause, not a failed login',
      () async {
        for (final client in <Client>[
          FakeFrontier(tokenStatus: 502).client(),
          MockClient((_) async => throw ClientException('no route')),
        ]) {
          final oauth = _oauth(httpClient: client);
          final session = FrontierSession(
            accessToken: 'at-old',
            expiresAt: DateTime.now(),
            refreshToken: 'rt-old',
          );

          await expectLater(
            oauth.refresh(session),
            throwsA(
              isA<FrontierAuthException>().having(
                (e) => e.temporary,
                'temporary',
                isTrue,
              ),
            ),
          );
          expect(oauth.backoff.waiting, isTrue);
        }
      },
    );

    test(
      'keeps nothing but the name of the account details Frontier sends',
      () async {
        final frontier = FakeFrontier(user: frontierAccount());
        final oauth = _oauth(httpClient: frontier.client());

        final session = await oauth.completeLogin({
          'state': _start(oauth),
          'code': 'code-1',
        });

        final stored = session.toJsonString();
        expect(stored, contains('Hull Serena'));
        expect(stored, isNot(contains('private@example.com')));
        expect(stored, isNot(contains('4711')));
      },
    );

    test('accepts the relative expiry of the OAuth2 specification', () async {
      final frontier = FakeFrontier(
        tokens: const [
          <String, Object?>{'access_token': 'at-1', 'expires_in': 1800},
        ],
      );
      final oauth = _oauth(httpClient: frontier.client());

      final session = await oauth.completeLogin({
        'state': _start(oauth),
        'code': 'code-1',
      });

      final secondsLeft = session.expiresAt
          .difference(DateTime.now())
          .inSeconds;
      expect(secondsLeft, inInclusiveRange(1790, 1800));
    });

    test(
      'refuses a redirect which does not match the login it started',
      () async {
        final frontier = FakeFrontier();
        final oauth = _oauth(httpClient: frontier.client());
        _start(oauth);

        await expectLater(
          oauth.completeLogin({'state': 'some-other-state', 'code': 'code-1'}),
          throwsA(isA<FrontierAuthException>()),
        );
        // A code of unknown origin must not be offered to Frontier.
        expect(frontier.received, isEmpty);
      },
    );

    test('refuses a redirect arriving without a login in progress', () async {
      final oauth = _oauth(httpClient: FakeFrontier().client());

      await expectLater(
        oauth.completeLogin({'state': 'abc', 'code': 'code-1'}),
        throwsA(isA<FrontierAuthException>()),
      );
    });

    test('refuses a finished login a second time', () async {
      final frontier = FakeFrontier();
      final oauth = _oauth(httpClient: frontier.client());
      final state = _start(oauth);
      await oauth.completeLogin({'state': state, 'code': 'code-1'});

      // The browser of a player can be sent back more than once.
      await expectLater(
        oauth.completeLogin({'state': state, 'code': 'code-1'}),
        throwsA(isA<FrontierAuthException>()),
      );
    });

    test('tells the player what Frontier answered them', () async {
      final oauth = _oauth(httpClient: FakeFrontier().client());
      final state = _start(oauth);

      await expectLater(
        oauth.completeLogin({
          'state': state,
          'error': 'access_denied',
          'error_description': 'You are not allowed in from this country.',
        }),
        throwsA(
          isA<FrontierAuthException>().having(
            (final error) => error.message,
            'message',
            contains('not allowed in'),
          ),
        ),
      );
    });

    test(
      'tells the player what Frontier answered the token request with',
      () async {
        final frontier = FakeFrontier(
          tokenStatus: 500,
          tokenError: 'Authcode invalid',
          tokenErrorDescription: 'The authorization code has expired.',
        );
        final oauth = _oauth(httpClient: frontier.client());

        await expectLater(
          oauth.completeLogin({'state': _start(oauth), 'code': 'code-1'}),
          throwsA(
            isA<FrontierAuthException>().having(
              (final error) => error.message,
              'message',
              contains('authorization code has expired'),
            ),
          ),
        );
      },
    );

    test('logs the player in even when Frontier will not name them', () async {
      final oauth = _oauth(httpClient: FakeFrontier().client());

      final session = await oauth.completeLogin({
        'state': _start(oauth),
        'code': 'code-1',
      });

      expect(session.accessToken, 'at-1');
      expect(session.user, isNull);
    });
  });

  group('refresh', () {
    test('names the refresh token and keeps the player', () async {
      final frontier = FakeFrontier(
        tokens: const [
          <String, Object?>{
            'access_token': 'at-2',
            'refresh_token': 'rt-2',
            'expiry': 4102444800,
          },
        ],
      );
      final oauth = _oauth(httpClient: frontier.client());
      final session = FrontierSession(
        accessToken: 'at-1',
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
        refreshToken: 'rt-1',
        user: 'Hull Serena',
      );

      final refreshed = await oauth.refresh(session);

      expect(refreshed.accessToken, 'at-2');
      // Frontier replaces the refresh token, so the old one is worthless now.
      expect(refreshed.refreshToken, 'rt-2');
      expect(refreshed.user, 'Hull Serena');
      expect(
        frontier.received.firstWhere((r) => r.url.path == '/token').bodyFields,
        {
          'grant_type': 'refresh_token',
          'refresh_token': 'rt-1',
          'client_id': 'edna-test',
        },
      );
    });

    test('ends a login which cannot be renewed', () async {
      final oauth = _oauth(httpClient: FakeFrontier().client());

      await expectLater(
        oauth.refresh(
          FrontierSession(
            accessToken: 'at-1',
            expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
          ),
        ),
        throwsA(
          isA<FrontierAuthException>().having(
            (final error) => error.message,
            'message',
            contains('again'),
          ),
        ),
      );
    });
  });

  test('a client id is a UUID, forgiving spaces and capitals', () {
    const id = '72674c25-f965-44d3-b09f-148df41cb6a5';
    expect(frontierClientIdOf(id), id);
    expect(frontierClientIdOf('  ${id.toUpperCase()}\n'), id);
    for (final wrong in [
      null,
      '',
      'edna-test',
      '72674c25f96544d3b09f148df41cb6a5',
      '{72674c25-f965-44d3-b09f-148df41cb6a5}',
      '72674c25-f965-44d3-b09f-148df41cb6a',
      '72674c25-f965-44d3-b09f-148df41cb6ag',
    ]) {
      expect(frontierClientIdOf(wrong), isNull, reason: wrong);
    }
    // Tests are built without one.
    expect(frontierBuiltInClientId, isNull);
  });

  test('the PKCE challenge is the hash Frontier expects', () {
    // RFC 7636, appendix B.
    expect(
      FrontierOAuth.pkceChallengeOf(
        'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk',
      ),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  group('FrontierSession', () {
    test('survives the way it is stored in the preferences', () {
      final session = FrontierSession(
        accessToken: 'at-1',
        expiresAt: DateTime.utc(2100),
        refreshToken: 'rt-1',
        user: 'Hull Serena',
      );

      final stored = FrontierSession.fromJsonString(session.toJsonString());

      expect(stored.accessToken, session.accessToken);
      expect(stored.refreshToken, session.refreshToken);
      expect(stored.user, session.user);
      expect(stored.expiresAt, session.expiresAt);
    });

    test('knows when its access token ran out', () {
      expect(
        FrontierSession(
          accessToken: 'at-1',
          expiresAt: DateTime.utc(2100),
        ).isExpired,
        isFalse,
      );
      expect(
        FrontierSession(
          accessToken: 'at-1',
          expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
        ).isExpired,
        isTrue,
      );
    });
  });
}

FrontierOAuth _oauth({final Client? httpClient}) =>
    FrontierOAuth(clientId: 'edna-test', httpClient: httpClient);

/// Starts a login and returns the state its redirect is expected to carry.
String _start(final FrontierOAuth oauth) => Uri.parse(
  oauth.loginUrl(redirectUri: _redirectUri),
).queryParameters['state']!;
