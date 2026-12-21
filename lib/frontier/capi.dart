import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'dart:convert' show jsonDecode;

import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/network/rate_limiter.dart' show RateLimiter;
import 'package:edna/frontier/frontier_cache.dart' show FrontierCache;
import 'package:edna/network/external_access.dart' show ExternalAccess;
import 'package:edna/network/response_cache.dart' show ResponseCache;
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

/// The endpoints of the Frontier Companion API E.D.N.A. uses, with how long
/// an answer is good for. Frontier asks applications to call CAPI as rarely
/// as they can: the cache answers within that time.
enum CapiEndpoint {
  profile('/profile', Duration(minutes: 5)),
  market('/market', Duration(minutes: 2)),
  fleetCarrier('/fleetcarrier', Duration(minutes: 15)),
  communityGoals('/communitygoals', Duration(minutes: 30)),
  shipyard('/shipyard', Duration(minutes: 2)),
  squadron('/squadron', Duration(hours: 1));

  const CapiEndpoint(this.path, this.maxAge);

  final String path;
  final Duration maxAge;

  /// Whether answers are kept in `FrontierCache`. Not the market and the
  /// shipyard: they are of the station the player is docked at, and only
  /// then worth asking for.
  bool get cached => this != market && this != shipyard;
}

/// What became of a CAPI request.
enum CapiOutcome {
  /// Answered: see [CapiAnswer.json].
  ok,

  /// Nothing there: e.g. no fleet carrier (HTTP 204).
  none,

  /// Nobody logged in at Frontier, or the login ended.
  notLoggedIn,

  /// Frontier is down, in maintenance (HTTP 418), not reachable, or asked
  /// E.D.N.A. to wait (HTTP 429, 503), see [RateLimiter].
  unavailable,

  /// The Frontier account has no Elite Dangerous game account (HTTP 422).
  noGameAccount,
}

/// The CAPI host for the game the journal reports by its `gameversion`:
/// Live (4.0 and later), Legacy (Horizons 3.8) or the public beta - the way
/// `EddnMessageBuilder` tells them apart. Live while the journal did not say.
String capiHostFor(final String? gameVersion) {
  if (gameVersion == null) return capiLiveHost;
  if (gameVersion.toLowerCase().contains('beta')) {
    return 'pts-companion.orerve.net';
  }
  final major = int.tryParse(gameVersion.split('.').first);
  return major != null && major < 4
      ? 'legacy-companion.orerve.net'
      : capiLiveHost;
}

const String capiLiveHost = 'companion.orerve.net';

/// [at] is when an answer was fetched, from Frontier or into the cache.
typedef CapiAnswer = ({CapiOutcome outcome, Object? json, DateTime? at});

/// The Frontier Companion API (`companion.orerve.net`), asked with the tokens
/// of the Frontier login of this server, see [FrontierAuth].
///
/// A refused token (HTTP 401) is renewed once and the request tried again.
/// While Frontier asks for a pause (HTTP 429, 503), nothing is asked, see
/// [backoff].
class CompanionApi {
  CompanionApi({
    final http.Client Function()? client,
    final Future<String?> Function()? token,
    final Future<String?> Function()? renewToken,
    final ResponseCache? cache,
    this.host = capiLiveHost,
    this.minGap = const Duration(minutes: 1),
  }) : _client = (() => LoggingClient((client ?? http.Client.new)())),
       _token = token ?? (() => FrontierAuth().accessToken()),
       _renewToken = renewToken ?? (() => FrontierAuth().renewedAccessToken()),
       _store = cache ?? FrontierCache();

  final http.Client Function() _client;
  final Future<String?> Function() _token;
  final Future<String?> Function() _renewToken;
  final ResponseCache _store;

  /// Where CAPI is asked, see [capiHostFor]. The cache keeps the answers of
  /// each host apart.
  String host;

  /// Keeps E.D.N.A. away from CAPI while it asks for a pause.
  final RateLimiter backoff = RateLimiter(
    'Frontier CAPI',
    maxPause: const Duration(hours: 1),
  );

  String _url(final CapiEndpoint e) => 'https://$host${e.path}';

  /// The least time between two requests to one endpoint: within it, the
  /// cache answers however old its answer, or nothing does.
  final Duration minGap;

  final Map<String, DateTime> _askedAt = {};
  final Map<String, Future<CapiAnswer>> _inFlight = {};

  /// When [endpoint] was last asked at Frontier, `null` if not in this run.
  DateTime? askedAt(final CapiEndpoint endpoint) => _askedAt[_url(endpoint)];

  /// Asks [endpoint]; an answer of less than [maxAge] (by default the one of
  /// the endpoint) is taken from the cache. Asked again while a request to
  /// it is under way, it waits for that one's answer.
  Future<CapiAnswer> get(
    final CapiEndpoint endpoint, {
    final Duration? maxAge,
    final bool networkOnly = false,
  }) {
    final url = _url(endpoint);
    return _inFlight[url] ??= _get(endpoint, url, maxAge, networkOnly)
        .whenComplete(() {
          _inFlight.remove(url);
        });
  }

  Future<CapiAnswer> _get(
    final CapiEndpoint endpoint,
    final String url,
    final Duration? maxAge,
    final bool networkOnly,
  ) async {
    if (!ExternalAccess.allowed) {
      return (outcome: CapiOutcome.unavailable, json: null, at: null);
    }
    if (endpoint.cached && !networkOnly) {
      final cached = await _store.readEntry(
        url,
        maxAge: maxAge ?? endpoint.maxAge,
      );
      if (cached != null) {
        return (outcome: CapiOutcome.ok, json: cached.body, at: cached.at);
      }
    }
    // "Nothing there" and "no game account" are answers, believed as long:
    // asked again, Frontier would say the same.
    final refused = await _store.refusal(
      url,
      maxAge: networkOnly ? Duration.zero : maxAge ?? endpoint.maxAge,
    );
    if (refused != null) {
      return (outcome: _refusalOutcome(refused), json: null, at: null);
    }
    if (backoff.waiting) {
      return (outcome: CapiOutcome.unavailable, json: null, at: null);
    }
    final last = _askedAt[url];
    if (last != null && DateTime.now().difference(last) < minGap) {
      if (networkOnly) {
        return (outcome: CapiOutcome.unavailable, json: null, at: null);
      }
      const any = Duration(days: 36500);
      final kept = endpoint.cached
          ? await _store.readEntry(url, maxAge: any)
          : null;
      if (kept != null) {
        return (outcome: CapiOutcome.ok, json: kept.body, at: kept.at);
      }
      final refused = await _store.refusal(url, maxAge: any);
      return refused == null
          ? (outcome: CapiOutcome.unavailable, json: null, at: null)
          : (outcome: _refusalOutcome(refused), json: null, at: null);
    }
    _askedAt[url] = DateTime.now();
    var token = await _token();
    if (token == null) {
      return (outcome: CapiOutcome.notLoggedIn, json: null, at: null);
    }
    var response = await _ask(url, token);
    if (response?.statusCode == 401) {
      token = await _renewToken();
      if (token == null) {
        return (outcome: CapiOutcome.notLoggedIn, json: null, at: null);
      }
      response = await _ask(url, token);
    }
    if (response != null) {
      backoff.observe(response.statusCode, response.headers);
    }
    switch (response?.statusCode) {
      case null || 418 || >= 500:
        return (outcome: CapiOutcome.unavailable, json: null, at: null);
      case 401 || 403:
        return (outcome: CapiOutcome.notLoggedIn, json: null, at: null);
      case 204 || 404 || 422:
        final status = response!.statusCode;
        await _store.refuse(url, status);
        return (outcome: _refusalOutcome(status), json: null, at: null);
      case 200:
        final Object? json;
        try {
          json = jsonDecode(response!.body);
        } on FormatException {
          return (outcome: CapiOutcome.unavailable, json: null, at: null);
        }
        if (endpoint.cached && !networkOnly && json is Map<String, Object?>) {
          await _store.write(url, json);
        }
        return (outcome: CapiOutcome.ok, json: json, at: DateTime.now());
    }
    return (outcome: CapiOutcome.unavailable, json: null, at: null);
  }

  static CapiOutcome _refusalOutcome(final int status) =>
      status == 422 ? CapiOutcome.noGameAccount : CapiOutcome.none;

  Future<http.Response?> _ask(final String url, final String token) async {
    final client = _client();
    try {
      return await client
          .get(
            Uri.parse(url),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
              'User-Agent': ednaUserAgent,
            },
          )
          .timeout(const Duration(seconds: 30));
    } on Object catch (error) {
      debugPrint('E.D.N.A. CAPI: $url failed: $error');
      return null;
    } finally {
      client.close();
    }
  }
}
