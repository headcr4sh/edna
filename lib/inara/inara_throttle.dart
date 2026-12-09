import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Keeps E.D.N.A. within what Inara asks of applications - all requests of
/// E.D.N.A. share one [instance]: the uploads of the journal, the check of
/// the key and whatever else asks Inara.
///
/// The developer guide of Inara (<https://inara.cz/elite/inara-api-devguide/>)
/// asks applications to "be polite": to batch, to ask as rarely as they can,
/// and - says its author - to send two requests a minute at the most. Keys
/// of applications which push harder are invalidated.
///
/// * Requests at least [minGap] apart, two a minute at the most. A request
///   waits for its turn.
/// * After a request which failed - Inara refused the batch, answered with an
///   HTTP error or not at all - nothing goes to Inara for a pause, doubling
///   from [firstPause] up to [maxPause], or as long as its `Retry-After`
///   says, if that is longer. Requests in that time are not sent at all.
class InaraThrottle {
  InaraThrottle({final DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final InaraThrottle instance = InaraThrottle();

  /// The least time between two requests; zero in tests.
  @visibleForTesting
  static Duration minGap = const Duration(seconds: 30);

  static const Duration firstPause = Duration(minutes: 5);
  static const Duration maxPause = Duration(hours: 1);

  /// The longest `Retry-After` believed: a day, whatever Inara says.
  static const Duration maxRetryAfter = Duration(days: 1);

  final DateTime Function() _clock;

  DateTime? _nextSlot;
  DateTime? _blockedUntil;
  Duration _pause = Duration.zero;

  /// Until when Inara is not asked at all, `null` if it may be asked.
  DateTime? get blockedUntil {
    final until = _blockedUntil;
    return until != null && until.isAfter(_clock()) ? until : null;
  }

  /// Forgets everything learned: for tests, and when the player enters
  /// another key, which deserves a fresh start.
  void reset() {
    _nextSlot = null;
    _blockedUntil = null;
    _pause = Duration.zero;
  }

  /// Waits for the next free slot, [minGap] after the one before. `false` if
  /// Inara is not to be asked now at all, see [blockedUntil].
  Future<bool> acquire() async {
    if (blockedUntil != null) return false;
    final now = _clock();
    final next = _nextSlot;
    final slot = next == null || next.isBefore(now) ? now : next;
    _nextSlot = slot.add(minGap);
    final wait = slot.difference(now);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    return blockedUntil == null;
  }

  /// Inara took the request: the pause starts small again.
  void succeeded() => _pause = Duration.zero;

  /// The request failed: no request until the pause is over - the next one
  /// twice as long, up to [maxPause], or [retryAfter] if Inara asked for
  /// longer.
  void failed({final Duration? retryAfter}) {
    _pause = _pause == Duration.zero
        ? firstPause
        : Duration(
            microseconds: math.min(
              _pause.inMicroseconds * 2,
              maxPause.inMicroseconds,
            ),
          );
    var pause = _pause;
    if (retryAfter != null && retryAfter > pause) {
      pause = retryAfter > maxRetryAfter ? maxRetryAfter : retryAfter;
    }
    _blockedUntil = _clock().add(pause);
  }

  /// The pause `Retry-After` asks for: seconds, or an HTTP date.
  static Duration? retryAfterOf(final String? header, {final DateTime? now}) {
    if (header == null) return null;
    final seconds = int.tryParse(header.trim());
    if (seconds != null) return Duration(seconds: seconds);
    try {
      final at = HttpDateParser.parse(header);
      final wait = at.difference(now ?? DateTime.now());
      return wait.isNegative ? null : wait;
    } on FormatException {
      return null;
    }
  }
}

/// The few lines of `HttpDate.parse` needed here, without `dart:io`, which
/// the web build does not have.
abstract final class HttpDateParser {
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Parses `Sun, 06 Nov 1994 08:49:37 GMT`, the only form servers send.
  static DateTime parse(final String date) {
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
}
