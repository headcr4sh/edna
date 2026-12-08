import 'package:edna/l10n/tr.dart';

/// 1234567 as `1,234,567` (`1.234.567` in German).
String formatNumber(final int value) {
  final separator = TrLocale.language == 'de' ? '.' : ',';
  final digits = value.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => separator,
  );
  return value < 0 ? '-$digits' : digits;
}

/// 1234567 as `1,234,567 CR`.
String formatCredits(final int credits) =>
    tr('{amount} CR', {'amount': formatNumber(credits)});

/// A duration as days, hours and minutes, e.g. `3d 4h 12m`.
String formatDuration(final Duration duration) {
  final days = duration.inDays;
  final hours = duration.inHours % 24;
  final minutes = duration.inMinutes % 60;
  if (days > 0) {
    return tr('{days}d {hours}h {minutes}m', {
      'days': formatNumber(days),
      'hours': hours,
      'minutes': minutes,
    });
  }
  return tr('{hours}h {minutes}m', {'hours': hours, 'minutes': minutes});
}
