import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/network/rate_limiter.dart';
import 'package:http/http.dart' as http;

/// [error] as it may be logged: secrets in addresses it names - the API key
/// of the player - replaced.
String redactError(final Object error) => LoggingClient.redactText('$error');

/// Keeps E.D.N.A. within what EDSM allows - all of E.D.N.A.: the system and
/// galaxy maps, cargo prices, commander look-ups, the key check and the
/// journal upload share it. A second apart; EDSM's `X-Rate-Limit-*` headers
/// spread the rest; a request which would wait longer than 15 s is not sent
/// but answered from the cache, see [RateLimiter].
final RateLimiter edsmLimiter = RateLimiter(
  'EDSM',
  minGap: const Duration(seconds: 1),
  maxWait: const Duration(seconds: 15),
);

/// An [http.Client] which sends requests to EDSM through [edsmLimiter], and
/// anything else straight away.
class EdsmClient extends RateLimitedClient {
  EdsmClient([final http.Client? inner, final RateLimiter? limiter])
    : super(
        LoggingClient(inner ?? http.Client()),
        limiter ?? edsmLimiter,
        applies: isEdsm,
      );

  static bool isEdsm(final Uri url) =>
      url.host == 'edsm.net' || url.host.endsWith('.edsm.net');
}
