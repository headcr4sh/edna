import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/version.dart' show ednaUserAgent;
import 'dart:async' show TimeoutException;
import 'dart:convert' show base64Url, jsonDecode, jsonEncode, utf8;
import 'dart:math' show Random;

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' show Client, ClientException, Response;

import 'package:edna/network/rate_limiter.dart' show RateLimiter;
import 'frontier_cache.dart' show FrontierCache;

/// The base address of the Frontier Auth service, the OAuth2 provider of
/// Frontier Developments, see
/// <https://hosting.zaonce.net/docs/oauth2/instructions.html>.
const String frontierAuthBaseUrl = 'https://auth.frontierstore.net';

/// What E.D.N.A. asks Frontier for: the identity of the player and access to
/// their Companion API information.
const String frontierDefaultScope = 'auth capi';

/// E.D.N.A. does not care which store a player bought Elite Dangerous in, so it
/// accepts every login Frontier offers.
const String frontierDefaultAudience = 'all';

/// The client id this build of E.D.N.A. logs in with, `null` for a build
/// without one (a developer's own): then the player enters one in the
/// preferences, see [frontierClientIdOf].
///
/// Baked in by the build pipeline from the `FRONTIER_CLIENT_ID` secret, with
/// `--dart-define=EDNA_FRONTIER_CLIENT_ID=<uuid>`, and registered for
/// `https://localhost:7500/oauth/callback` to `:7510`, the addresses a server
/// instance answers at, see `FrontierAuth.redirectUri`. It is not secret: it ships with
/// the app, needs no client secret and PKCE protects every login. It is kept
/// out of the code only so that one registration can be swapped for another
/// without a commit.
String? get frontierBuiltInClientId =>
    debugFrontierBuiltInClientId ?? _frontierBuiltInClientId;

final String? _frontierBuiltInClientId = frontierClientIdOf(
  const String.fromEnvironment('EDNA_FRONTIER_CLIENT_ID'),
);

/// Stands in for [frontierBuiltInClientId] in tests, which are built without
/// one.
@visibleForTesting
String? debugFrontierBuiltInClientId;

/// The client id in [text], `null` if it is none.
///
/// Frontier hands out UUIDs (`xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`, hex
/// digits). Spaces around it and capital letters, as they come with copying,
/// are forgiven; the result is in lower case, as Frontier shows it.
String? frontierClientIdOf(final String? text) {
  final id = text?.trim().toLowerCase();
  return id != null && _uuid.hasMatch(id) ? id : null;
}

final RegExp _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// Frontier did not log the player in.
///
/// The message is phrased for users of the app, as it is shown to them when a
/// login stays broken.
final class FrontierAuthException implements Exception {
  const FrontierAuthException(this.message, {this.temporary = false});

  /// What went wrong.
  final String message;

  /// Whether Frontier only asked E.D.N.A. to wait (HTTP 429 or 503): the
  /// login is not over, it is to be renewed later.
  final bool temporary;

  @override
  String toString() => 'FrontierAuthException: $message';
}

/// The tokens a player obtained from Frontier together with the name Frontier
/// knows them by.
final class FrontierSession {
  const FrontierSession({
    required this.accessToken,
    required this.expiresAt,
    this.refreshToken,
    this.user,
    this.clientId,
  });

  /// The token to send to the Frontier APIs as `Authorization: Bearer`.
  final String accessToken;

  /// When [accessToken] stops being accepted. Frontier access tokens are short
  /// lived, which is why [refreshToken] has to be kept around.
  final DateTime expiresAt;

  /// The token which yields a fresh [accessToken], `null` if Frontier did not
  /// give one - then this session cannot outlive [expiresAt].
  ///
  /// Frontier replaces this token with every refresh, so it has to be stored
  /// again each time.
  final String? refreshToken;

  /// The name Frontier knows the player by. Only this is kept of the account
  /// details Frontier sends, see [FrontierOAuth.displayName].
  final String? user;

  /// The client id the login was made with, `null` for one kept before
  /// E.D.N.A. noted it. Its tokens only work with that one, see
  /// `FrontierAuth._restoreSession`.
  final String? clientId;

  /// Whether [accessToken] is past the point Frontier told us it would work,
  /// or a minute from it: renewed before it runs out, a request does not
  /// go with a token which runs out on the way and is refused.
  bool get isExpired =>
      !DateTime.now().add(const Duration(minutes: 1)).isBefore(expiresAt);

  String toJsonString() => jsonEncode(<String, Object?>{
    'accessToken': accessToken,
    'expiresAt': expiresAt.toIso8601String(),
    'refreshToken': refreshToken,
    'user': user,
    'clientId': clientId,
  });

  /// Throws what [jsonDecode] and [DateTime.parse] throw for a value which is
  /// not one of this class' own [toJsonString]s, see
  /// `FrontierAuth._restoreSession`.
  factory FrontierSession.fromJsonString(final String value) {
    final json = jsonDecode(value) as Map<String, Object?>;
    return FrontierSession(
      accessToken: json['accessToken']! as String,
      expiresAt: DateTime.parse(json['expiresAt']! as String),
      refreshToken: json['refreshToken'] as String?,
      user: json['user'] as String?,
      clientId: json['clientId'] as String?,
    );
  }

  /// This session with the tokens of a refreshed login, keeping the name of the
  /// player.
  FrontierSession withUser(final String? user) => FrontierSession(
    accessToken: accessToken,
    expiresAt: expiresAt,
    refreshToken: refreshToken,
    user: user ?? this.user,
    clientId: clientId,
  );

  @override
  String toString() =>
      'FrontierSession(${user ?? '<no name>'}, expires $expiresAt)';
}

/// Client of the Frontier Auth service: the OAuth2 authorization code grant
/// with PKCE.
///
/// Only E.D.N.A. instances in server mode talk to Frontier, see `FrontierAuth`,
/// because the service expects a redirect URI which has to point at a host the
/// browser of the player can reach. It logs in without a client secret: PKCE
/// is what protects the login of a public client like E.D.N.A.
class FrontierOAuth {
  FrontierOAuth({
    required this.clientId,
    this.scope = frontierDefaultScope,
    this.audience = frontierDefaultAudience,
    this.cache,
    final Client? httpClient,
  }) : _http = LoggingClient(httpClient ?? Client());

  /// The OAuth2 client id Frontier issued for this application.
  final String clientId;

  /// What access [FrontierSession.accessToken] gives.
  final String scope;

  /// Which stores a player may log in with.
  final String audience;

  /// Where the name of the player is kept between runs, `null` for a client
  /// which asks Frontier every time, see [displayName].
  final FrontierCache? cache;

  final Client _http;

  /// Keeps E.D.N.A. away from the Frontier Auth service while it asks for a
  /// pause.
  final RateLimiter backoff = RateLimiter(
    'Frontier login',
    maxPause: const Duration(hours: 1),
  );

  /// The account details of the logged in player, of which E.D.N.A. keeps
  /// only the name, see [displayName].
  static const String accountUrl = '$frontierAuthBaseUrl/me';

  static const Map<String, String> _headers = {
    'Accept': 'application/json',
    'User-Agent': ednaUserAgent,
  };

  /// Proof key of the login which is in progress, see [_challengeOf].
  String? _codeVerifier;

  /// Random value handed to Frontier and expected back, which is what makes a
  /// redirect arriving here belong to a login this instance started.
  String? _state;

  /// The redirect URI [loginUrl] told Frontier about; the token exchange has to
  /// name exactly the address the browser was sent to.
  String? _redirectUri;

  /// The address of the Frontier login page for a player, asking them to let
  /// this application see their account.
  ///
  /// [redirectUri] is the address Frontier is to send the browser back to,
  /// which has to be one registered for [clientId] at Frontier. The result of
  /// the login arrives there as query parameters, see [completeLogin].
  String loginUrl({required final String redirectUri}) {
    final verifier = _randomToken();
    _codeVerifier = verifier;
    _state = _randomToken();
    _redirectUri = redirectUri;
    return Uri.parse('$frontierAuthBaseUrl/auth')
        .replace(
          queryParameters: {
            'response_type': 'code',
            'client_id': clientId,
            'redirect_uri': redirectUri,
            'scope': scope,
            'audience': audience,
            'state': _state!,
            'code_challenge': pkceChallengeOf(verifier),
            'code_challenge_method': 'S256',
          },
        )
        .toString();
  }

  /// The session behind the authorization code Frontier redirected the browser
  /// back with.
  ///
  /// [query] are the query parameters of that redirect. Throws
  /// [FrontierAuthException] if the redirect does not belong to a login started
  /// with [loginUrl], if Frontier says the player is not allowed in or if the
  /// code cannot be exchanged for a session.
  Future<FrontierSession> completeLogin(final Map<String, String> query) async {
    final state = _state;
    final verifier = _codeVerifier;
    final redirectUri = _redirectUri;
    // A redirect nobody asked for could carry a code an attacker controls.
    if (state == null ||
        verifier == null ||
        redirectUri == null ||
        query['state'] != state) {
      _state = null;
      _codeVerifier = null;
      throw FrontierAuthException(
        tr(
          'This login does not match the one this E.D.N.A. instance started. '
          'Ask the player to start the login again.',
        ),
      );
    }
    _state = null;
    final error = query['error'];
    if (error != null) {
      _codeVerifier = null;
      final description = query['error_description'];
      throw FrontierAuthException(
        tr('Frontier did not log the player in: {reason}', {
          'reason': description == null || description.isEmpty
              ? error
              : description,
        }),
      );
    }
    final code = query['code'];
    if (code == null || code.isEmpty) {
      _codeVerifier = null;
      throw FrontierAuthException(
        tr('The response from Frontier carries no authorization code.'),
      );
    }
    final session = await _token({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
    });
    _codeVerifier = null;
    // Whatever the cache holds belongs to whoever was logged in here before.
    await cache?.clear();
    return session.withUser(await displayName(session.accessToken));
  }

  /// The session of [session] with a fresh access token.
  ///
  /// Frontier replaces the refresh token too, so the result has to replace
  /// [session] wherever it is stored.
  Future<FrontierSession> refresh(final FrontierSession session) async {
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      throw FrontierAuthException(
        tr(
          'The login at Frontier has expired and cannot be renewed. Ask the '
          'player to log in again.',
        ),
      );
    }
    final refreshed = await _token({
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
    });
    // Refreshed tokens may say less about a player than the original ones, so
    // the name which is already known is kept.
    return refreshed.withUser(
      await displayName(refreshed.accessToken) ?? session.user,
    );
  }

  /// The name Frontier knows the holder of [accessToken] by, `null` if Frontier
  /// does not tell or says something this version does not understand.
  ///
  /// `/me` also carries personal data of the player - their address, their
  /// e-mail, their given and family name - of which only the name to show is
  /// kept, in [cache] for its time, so that a login renewed within it does not
  /// ask again.
  Future<String?> displayName(final String accessToken) async {
    ExternalAccess.require('Frontier');
    final cached = await cache?.read(accountUrl);
    if (cached?['name'] case final String name) {
      return name;
    }
    if (backoff.waiting) {
      return null;
    }
    final Map<String, Object?> account;
    try {
      final response = await _http
          .get(
            Uri.parse(accountUrl),
            headers: {..._headers, 'Authorization': 'Bearer $accessToken'},
          )
          .timeout(_timeout);
      if (!backoff.observe(response.statusCode, response.headers) &&
          response.statusCode >= 500) {
        backoff.failed();
      }
      final Object? json = jsonDecode(response.body);
      if (response.statusCode != 200 || json is! Map<String, Object?>) {
        return null;
      }
      account = json;
    } on TimeoutException {
      backoff.failed();
      return null;
    } on ClientException {
      // Not reached: no reason to ask again soon.
      backoff.failed();
      return null;
    } on Object {
      return null;
    }
    final full = '${account['firstname'] ?? ''} ${account['lastname'] ?? ''}'
        .trim();
    final name = full.isEmpty ? account['customer_id']?.toString() : full;
    if (name != null) {
      await cache?.write(accountUrl, <String, Object?>{'name': name});
    }
    return name;
  }

  void close() => _http.close();

  /// Requests tokens from Frontier, [parameters] naming the grant and what it
  /// needs.
  Future<FrontierSession> _token(final Map<String, String> parameters) async {
    ExternalAccess.require('Frontier');
    if (backoff.waiting) {
      throw FrontierAuthException(_busy, temporary: true);
    }
    final Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$frontierAuthBaseUrl/token'),
            headers: _headers,
            body: <String, String>{...parameters, 'client_id': clientId},
          )
          .timeout(_timeout);
    } on Object {
      // Not reached, or no answer in time: no reason to end a login, but
      // one to wait before asking again.
      backoff.failed();
      throw FrontierAuthException(_busy, temporary: true);
    }
    if (backoff.observe(response.statusCode, response.headers)) {
      throw FrontierAuthException(_busy, temporary: true);
    }
    // Frontier names what it refused, at times with a 5xx; a 5xx naming
    // nothing, or a failure of its own (RFC 6749, 5.2), is over in a while.
    if (response.statusCode >= 500 &&
        switch (_oauthErrorCodeOf(response)) {
          null || 'server_error' || 'temporarily_unavailable' => true,
          _ => false,
        }) {
      backoff.failed();
      throw FrontierAuthException(_busy, temporary: true);
    }
    if (response.statusCode != 200) {
      throw FrontierAuthException(_errorOf(response));
    }
    final Object? json;
    try {
      json = jsonDecode(response.body);
    } on FormatException {
      throw FrontierAuthException(
        tr(
          'Frontier answered the token request with something that is not '
          'JSON (HTTP {status}).',
          {'status': response.statusCode},
        ),
      );
    }
    if (json is! Map<String, Object?>) {
      throw FrontierAuthException(
        tr('Frontier answered the token request without a JSON object.'),
      );
    }
    final accessToken = json['access_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw FrontierAuthException(
        tr('Frontier did not hand out an access token.'),
      );
    }
    return FrontierSession(
      accessToken: accessToken,
      expiresAt: _expiryOf(json),
      refreshToken: json['refresh_token'] as String?,
      clientId: clientId,
    );
  }

  /// What a player reads while the Frontier Auth service asks for a pause.
  /// How long Frontier Auth is waited for.
  static const Duration _timeout = Duration(seconds: 30);

  static String get _busy => tr(
    'Frontier is busy and asked E.D.N.A. to wait. Try again in a few '
    'minutes.',
  );

  /// What Frontier says about a failed request, phrased for players.
  static String _errorOf(final Response response) =>
      _oauthField(response, 'error_description') ??
      _oauthErrorCodeOf(response) ??
      tr('Frontier answered with HTTP {status}.', {
        'status': response.statusCode,
      });

  /// The OAuth2 error code of [response], `null` if it has none.
  static String? _oauthErrorCodeOf(final Response response) =>
      _oauthField(response, 'error');

  static String? _oauthField(final Response response, final String field) {
    try {
      final json = jsonDecode(response.body) as Map<String, Object?>;
      if (json[field] case final String text when text.isNotEmpty) {
        return text;
      }
    } on Object {
      // No error JSON at all.
    }
    return null;
  }

  /// When the tokens of a response stop being valid.
  ///
  /// Frontier answers with an absolute `expiry` timestamp, the OAuth2
  /// specification with a relative `expires_in`; both are accepted, so that
  /// Frontier moving to the specification does not break logins.
  static DateTime _expiryOf(final Map<String, Object?> json) {
    final expiry = json['expiry'];
    if (expiry is num) {
      return DateTime.fromMillisecondsSinceEpoch((expiry * 1000).toInt());
    }
    final expiresIn = json['expires_in'];
    if (expiresIn is num) {
      return DateTime.now().add(Duration(seconds: expiresIn.toInt()));
    }
    // Frontier access tokens are valid for half an hour.
    return DateTime.now().add(const Duration(minutes: 25));
  }

  /// The PKCE challenge of [verifier]: its SHA-256 hash in base64url without
  /// padding, which is what Frontier asks for when it sees the verifier again.
  /// See RFC 7636, section 4.2.
  @visibleForTesting
  static String pkceChallengeOf(final String verifier) => _withoutPadding(
    base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes),
  );

  /// A random, URL safe value: 32 random bytes, base64url encoded without
  /// padding, which is what makes both a PKCE verifier and a state valid.
  static String _randomToken() => _withoutPadding(
    base64Url.encode(List<int>.generate(32, (final _) => _random.nextInt(256))),
  );

  static String _withoutPadding(final String value) =>
      value.replaceAll('=', '');

  static final Random _random = Random.secure();
}
