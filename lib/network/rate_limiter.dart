import 'dart:math' show max;

import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

/// Thrown instead of sending a request while a service asked E.D.N.A. to
/// wait, or when its turn is too far off: the request is not sent at all.
///
/// It names no address: those of EDSM carry the API key of the player.
final class RateLimited extends http.ClientException {
  RateLimited(this.service, this.until)
    : super(
        '$service asked for fewer requests; none until '
        '${formatDateTime(until, seconds: true)}',
      );

  final String service;
  final DateTime until;
}

/// Keeps E.D.N.A. polite towards one service: every part of E.D.N.A. which
/// talks to it shares one limiter.
///
/// * Requests start at least [minGap] apart; each waits for its turn - and
///   fails at once with [RateLimited] if that is further off than [maxWait].
/// * `X-Rate-Limit-Remaining` and `X-Rate-Limit-Reset` (EDSM sends them) or
///   `RateLimit-Remaining` and `RateLimit-Reset` (EDAstro): with only
///   [reserve] requests left, the rest are spread until the reset.
/// * `429 Too Many Requests`, `503 Service Unavailable` or a failure the
///   caller reports ([failed]): nothing goes to the service for a pause that
///   doubles from [firstPause] up to [maxPause] - or for as long as its
///   `Retry-After` (else `X-Rate-Limit-Reset`) asks, if that is longer, up to
///   [maxRetryAfter]. Requests meanwhile fail with [RateLimited], and their
///   callers fall back to what they have cached. A success ends the doubling.
class RateLimiter {
  RateLimiter(
    this.service, {
    this.minGap = Duration.zero,
    this.firstPause = const Duration(minutes: 1),
    this.maxPause = const Duration(minutes: 30),
    this.maxRetryAfter = const Duration(days: 1),
    this.maxWait,
    final DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// The name of the service, for messages.
  final String service;

  /// The least time between the starts of two requests; set to zero by
  /// tests, which talk to fakes.
  Duration minGap;

  final Duration firstPause;
  final Duration maxPause;

  /// The longest `Retry-After` believed, whatever a service says.
  final Duration maxRetryAfter;

  /// Longer than this, a request does not wait for its turn; `null` to wait
  /// however long.
  final Duration? maxWait;

  /// From this many requests left on, they are spread until the reset.
  static const int reserve = 20;

  final DateTime Function() _clock;

  DateTime? _next;
  DateTime? _notBefore;
  DateTime? _blockedUntil;
  Duration _pause = Duration.zero;

  /// Until when the service is not asked at all, `null` if it may be asked.
  DateTime? get blockedUntil {
    final until = _blockedUntil;
    return until != null && until.isAfter(_clock()) ? until : null;
  }

  /// Whether the service is not to be asked now.
  bool get waiting => blockedUntil != null;

  /// Told of every pause and of its end (`null`), so that a pause can be
  /// kept over a restart, see [blockUntil].
  void Function(DateTime? until)? onBlocked;

  /// Not to ask the service before [until] - a pause of an earlier run.
  void blockUntil(final DateTime until) {
    if (until.isAfter(_clock()) &&
        (_blockedUntil == null || until.isAfter(_blockedUntil!))) {
      _blockedUntil = until;
    }
  }

  /// Forgets everything learned: for tests, and when the player enters
  /// another key, which deserves a fresh start.
  void reset() {
    _next = _notBefore = _blockedUntil = null;
    _pause = Duration.zero;
    onBlocked?.call(null);
  }

  /// Waits for the next turn of a request. Throws [RateLimited] while the
  /// service asked to wait, or if the turn is further off than [maxWait].
  Future<void> acquire() async {
    final now = _clock();
    if (blockedUntil case final blocked?) throw RateLimited(service, blocked);
    var due = now;
    for (final t in [_next, _notBefore]) {
      if (t != null && t.isAfter(due)) due = t;
    }
    final wait = due.difference(now);
    final most = maxWait;
    if (most != null && wait > most) throw RateLimited(service, due);
    _next = due.add(minGap);
    if (wait > Duration.zero) {
      await Future<void>.delayed(wait);
      // Another request was told to wait meanwhile.
      if (blockedUntil case final blocked?) throw RateLimited(service, blocked);
    }
  }

  /// Learns from the answer of a request; `true` if it asked E.D.N.A. to
  /// wait (429, 503).
  bool observe(final int status, final Map<String, String> headers) {
    int? header(final String name) => int.tryParse(headers[name]?.trim() ?? '');
    final resetIn =
        header('x-rate-limit-reset') ?? header('ratelimit-reset');
    if (status == 429 || status == 503) {
      failed(
        retryAfter:
            retryAfterOf(headers['retry-after'], now: _clock()) ??
            (resetIn == null ? null : Duration(seconds: resetIn)),
      );
      return true;
    }
    if (status >= 200 && status < 300) succeeded();
    final remaining =
        header('x-rate-limit-remaining') ?? header('ratelimit-remaining');
    _notBefore = remaining == null || resetIn == null || remaining > reserve
        ? null
        : _clock().add(
            Duration(
              milliseconds: remaining <= 0
                  ? resetIn * 1000
                  : (resetIn * 1000 / remaining).ceil(),
            ),
          );
    return false;
  }

  /// The service took a request: the pause starts small again.
  void succeeded() => _pause = Duration.zero;

  /// A request failed, or the service asked to wait: no request until the
  /// pause is over, see the class.
  void failed({final Duration? retryAfter}) {
    _pause = _pause == Duration.zero
        ? firstPause
        : _pause * 2 > maxPause
        ? maxPause
        : _pause * 2;
    var pause = _pause;
    if (retryAfter != null) {
      pause = Duration(
        microseconds: max(
          pause.inMicroseconds,
          retryAfter > maxRetryAfter
              ? maxRetryAfter.inMicroseconds
              : retryAfter.inMicroseconds,
        ),
      );
    }
    final until = _blockedUntil = _clock().add(pause);
    onBlocked?.call(until);
    debugPrint(
      'E.D.N.A. $service: asked to wait; not asked again until '
      '${until.toUtc().toIso8601String()}',
    );
  }

  /// Sends [request] with [send] in its turn and learns from the answer.
  Future<http.StreamedResponse> send(
    final http.BaseRequest request,
    final Future<http.StreamedResponse> Function(http.BaseRequest) send,
  ) async {
    await acquire();
    final response = await send(request);
    observe(response.statusCode, response.headers);
    return response;
  }
}

/// An [http.Client] which sends requests through [limiter] - those for which
/// [applies] holds, all of them if it is `null` - and the rest straight away.
class RateLimitedClient extends http.BaseClient {
  RateLimitedClient(this._inner, this.limiter, {this.applies});

  final http.Client _inner;
  final RateLimiter limiter;
  final bool Function(Uri url)? applies;

  @override
  Future<http.StreamedResponse> send(final http.BaseRequest request) =>
      applies?.call(request.url) ?? true
      ? limiter.send(request, _inner.send)
      : _inner.send(request);

  @override
  void close() => _inner.close();
}

/// The pause a `Retry-After` header asks for: seconds, or an HTTP date;
/// `null` if it says neither, or a time gone by.
Duration? retryAfterOf(final String? header, {final DateTime? now}) {
  if (header == null) return null;
  final seconds = int.tryParse(header.trim());
  if (seconds != null) return seconds < 0 ? null : Duration(seconds: seconds);
  try {
    final wait = parseHttpDate(header).difference(now ?? DateTime.now());
    return wait.isNegative ? null : wait;
  } on FormatException {
    return null;
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Parses `Sun, 06 Nov 1994 08:49:37 GMT`, the only form servers send - the
/// few lines of `HttpDate.parse` needed here, without `dart:io`, which the
/// web build does not have.
DateTime parseHttpDate(final String date) {
  final m = RegExp(
    r'^\w{3}, (\d{2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(date.trim());
  final month = m == null ? -1 : _months.indexOf(m.group(2)!);
  if (m == null || month < 0) throw FormatException('No HTTP date', date);
  return DateTime.utc(
    int.parse(m.group(3)!),
    month + 1,
    int.parse(m.group(1)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
    int.parse(m.group(6)!),
  );
}
