import 'package:edna/l10n/dates.dart';
import 'package:edna/debug/logging_client.dart' show LoggingClient;
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:http/http.dart' as http;

/// Thrown instead of sending a request while EDSM asked E.D.N.A. to slow
/// down: the request is not sent at all.
final class EdsmRateLimited extends http.ClientException {
  EdsmRateLimited(this.until, [final Uri? uri])
    : super(
        'EDSM asked for fewer requests; none until '
        '${formatDateTime(until, seconds: true)}',
        uri,
      );

  final DateTime until;
}

/// Keeps E.D.N.A. within what EDSM allows - all of E.D.N.A.: the system and
/// galaxy maps, cargo prices, commander look-ups, the key check and the
/// journal upload share one [instance].
///
/// * Requests at least [minGap] apart.
/// * EDSM tells in `X-Rate-Limit-Remaining` how many requests are left until
///   `X-Rate-Limit-Reset` (seconds): with only [reserve] left, the rest is
///   spread over that time.
/// * After `429 Too Many Requests` nothing goes to EDSM until it said it is
///   fine again (`Retry-After`, else the reset), or - if it does not say -
///   for a pause that doubles from [firstPause] up to [maxPause].
/// * Requests which would have to wait longer than [maxWait] are not queued:
///   they fail at once with [EdsmRateLimited], and their callers fall back to
///   what they have cached.
class EdsmThrottle {
  EdsmThrottle({final DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final EdsmThrottle instance = EdsmThrottle();

  /// The least time between two requests; zero in tests.
  @visibleForTesting
  static Duration minGap = const Duration(seconds: 1);

  /// From this many requests left on, they are spread until the reset.
  static const int reserve = 20;

  static const Duration firstPause = Duration(minutes: 1);
  static const Duration maxPause = Duration(minutes: 30);

  /// Longer than this, a request does not wait for its turn.
  static const Duration maxWait = Duration(seconds: 15);

  final DateTime Function() _clock;

  DateTime? _last;
  DateTime? _notBefore;
  DateTime? _blockedUntil;
  Duration _pause = Duration.zero;

  /// Until when EDSM is not asked at all, `null` if it may be asked.
  DateTime? get blockedUntil {
    final until = _blockedUntil;
    return until != null && until.isAfter(_clock()) ? until : null;
  }

  /// Forgets everything learned, for tests.
  @visibleForTesting
  void reset() {
    _last = null;
    _notBefore = null;
    _blockedUntil = null;
    _pause = Duration.zero;
  }

  /// Sends [request] with [send] when it is its turn: every request takes
  /// the next free slot, at least [minGap] after the one before.
  Future<http.StreamedResponse> send(
    final http.BaseRequest request,
    final Future<http.StreamedResponse> Function(http.BaseRequest) send,
  ) async {
    final now = _clock();
    final blocked = blockedUntil;
    if (blocked != null) throw EdsmRateLimited(blocked, request.url);
    var due = _last?.add(minGap) ?? now;
    if (due.isBefore(now)) due = now;
    final notBefore = _notBefore;
    if (notBefore != null && notBefore.isAfter(due)) due = notBefore;
    final wait = due.difference(now);
    if (wait > maxWait) throw EdsmRateLimited(due, request.url);
    _last = due;
    if (wait > Duration.zero) {
      await Future<void>.delayed(wait);
      // A 429 of another request meanwhile.
      final blocked = blockedUntil;
      if (blocked != null) throw EdsmRateLimited(blocked, request.url);
    }
    final response = await send(request);
    _learn(response.statusCode, response.headers);
    return response;
  }

  void _learn(final int status, final Map<String, String> headers) {
    final now = _clock();
    int? header(final String name) => int.tryParse(headers[name]?.trim() ?? '');
    final remaining = header('x-rate-limit-remaining');
    final resetIn = header('x-rate-limit-reset');
    if (status == 429) {
      final retryAfter = header('retry-after');
      final told = retryAfter ?? resetIn;
      _pause = _pause == Duration.zero
          ? firstPause
          : _pause * 2 > maxPause
          ? maxPause
          : _pause * 2;
      final pause = told != null && told > 0 ? Duration(seconds: told) : _pause;
      _blockedUntil = now.add(pause);
      debugPrint(
        'E.D.N.A. EDSM: too many requests (429); EDSM is not asked again for '
        '${pause.inSeconds} s',
      );
      return;
    }
    if (status >= 200 && status < 300) _pause = Duration.zero;
    _notBefore = null;
    if (remaining != null && resetIn != null && remaining <= reserve) {
      _notBefore = now.add(
        Duration(
          milliseconds: remaining <= 0
              ? resetIn * 1000
              : (resetIn * 1000 / remaining).ceil(),
        ),
      );
    }
  }
}

/// An [http.Client] which sends requests to EDSM through
/// [EdsmThrottle.instance], and anything else straight away.
class EdsmClient extends http.BaseClient {
  EdsmClient([final http.Client? inner, final EdsmThrottle? throttle])
    : _inner = LoggingClient(inner ?? http.Client()),
      _throttle = throttle ?? EdsmThrottle.instance;

  final http.Client _inner;
  final EdsmThrottle _throttle;

  static bool isEdsm(final Uri url) =>
      url.host == 'edsm.net' || url.host.endsWith('.edsm.net');

  @override
  Future<http.StreamedResponse> send(final http.BaseRequest request) =>
      isEdsm(request.url)
      ? _throttle.send(request, _inner.send)
      : _inner.send(request);

  @override
  void close() => _inner.close();
}
