import 'package:edna/l10n/tr.dart';

/// How E.D.N.A. shows dates and times, chosen per device in the preferences.
enum TimeDisplay {
  /// The time zone of the device.
  local,

  /// The game's: UTC, with the year 1286 years ahead (3312 for 2026).
  game,
}

/// The [TimeDisplay] in use; set from the settings, see `EdnaAppSettings`.
TimeDisplay timeDisplay = TimeDisplay.local;

/// How far the game's calendar is ahead of ours.
const int gameYearOffset = 1286;

String _two(final int n) => n.toString().padLeft(2, '0');

/// Remaining time in mm:ss or h:mm:ss, counting the last partial second.
String formatCountdown(final Duration remaining) {
  if (remaining <= Duration.zero) return '00:00';
  final total = (remaining.inMicroseconds / Duration.microsecondsPerSecond)
      .ceil();
  final minutes = _two(total ~/ 60 % 60);
  final seconds = _two(total % 60);
  return total >= 3600
      ? '${total ~/ 3600}:$minutes:$seconds'
      : '$minutes:$seconds';
}

/// [t] in the zone of [timeDisplay]: the year of the game is only added when
/// formatting, a [DateTime] cannot hold it (29 February).
DateTime _zoned(final DateTime t) =>
    timeDisplay == TimeDisplay.game ? t.toUtc() : t.toLocal();

int _year(final DateTime zoned) =>
    zoned.year + (timeDisplay == TimeDisplay.game ? gameYearOffset : 0);

/// `14:05`, or `14:05:09` with [seconds], or `14:05:09.123` with [millis].
String formatClock(
  final DateTime t, {
  final bool seconds = false,
  final bool millis = false,
}) {
  final z = _zoned(t);
  return '${_two(z.hour)}:${_two(z.minute)}'
      '${seconds || millis ? ':${_two(z.second)}' : ''}'
      '${millis ? '.${z.millisecond.toString().padLeft(3, '0')}' : ''}';
}

/// `2026-05-01`, or `3312-05-01` in game time.
String formatDate(final DateTime t) {
  final z = _zoned(t);
  return '${_year(z).toString().padLeft(4, '0')}-${_two(z.month)}-'
      '${_two(z.day)}';
}

/// `2026-05-01 14:05`, see [formatDate] and [formatClock].
String formatDateTime(
  final DateTime t, {
  final bool seconds = false,
  final bool millis = false,
}) => '${formatDate(t)} ${formatClock(t, seconds: seconds, millis: millis)}';

/// Whether [a] and [b] are the same day, as [timeDisplay] counts days.
bool sameDay(final DateTime a, final DateTime b) {
  final x = _zoned(a);
  final y = _zoned(b);
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// How long ago [t] was: `5 min ago`, `3 h ago`, `2 d ago`.
String formatAge(final DateTime t, final DateTime now) {
  final age = now.difference(t);
  if (age.inMinutes < 60) {
    return tr('{count} min ago', {'count': age.inMinutes.clamp(1, 59)});
  }
  return age.inHours < 48
      ? tr('{count} h ago', {'count': age.inHours})
      : tr('{count} d ago', {'count': age.inDays});
}
