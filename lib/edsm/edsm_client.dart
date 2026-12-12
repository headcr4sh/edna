import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:edna/network/rate_limiter.dart';
import 'package:http/http.dart' as http;

/// [error] as it may be logged: secrets in addresses it names - the API key
/// of the player - replaced.
String redactError(final Object error) => LoggingClient.redactText('$error');

/// Keeps regular EDSM requests within the limits the service reports.
final RateLimiter edsmLimiter = RateLimiter(
  'EDSM',
  minGap: const Duration(seconds: 1),
  maxWait: const Duration(seconds: 15),
);

/// The endpoint for systems near the player's position in the galaxy map.
const edsmNearbyPath = '/api-v1/sphere-systems';

/// The nearby-system search has its own rate limit and can pause independently.
final RateLimiter edsmNearbyLimiter = RateLimiter(
  'EDSM nearby systems',
  minGap: const Duration(seconds: 1),
  maxWait: const Duration(seconds: 15),
);

/// Applies the EDSM rate limit for the requested endpoint.
class EdsmClient extends http.BaseClient {
  EdsmClient([final http.Client? inner, final RateLimiter? limiter])
    : _inner = LoggingClient(inner ?? http.Client()),
      _limiter = limiter ?? edsmLimiter;

  final http.Client _inner;
  final RateLimiter _limiter;

  @override
  Future<http.StreamedResponse> send(final http.BaseRequest request) {
    if (!isEdsm(request.url)) return _inner.send(request);
    final limiter = request.url.path == edsmNearbyPath
        ? edsmNearbyLimiter
        : _limiter;
    return limiter.send(request, _inner.send);
  }

  @override
  void close() => _inner.close();

  static bool isEdsm(final Uri url) =>
      url.host == 'edsm.net' || url.host.endsWith('.edsm.net');
}
