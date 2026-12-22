import 'package:edna/l10n/tr.dart';

/// The thousands separator of the language of the app: `1.234.567` in
/// German, Spanish and Italian, `1 234 567` (a narrow no-break space) in
/// French.
String get _thousands => switch (TrLocale.language) {
  'de' || 'es' || 'it' => '.',
  'fr' => '\u202f',
  _ => ',',
};

/// Whether the language of the app writes `1,5` rather than `1.5`.
bool get _decimalComma =>
    const {'de', 'fr', 'es', 'it'}.contains(TrLocale.language);

/// 1234567 as `1,234,567` (`1.234.567` in German), see [_thousands].
String formatNumber(final int value) {
  final separator = _thousands;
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

/// A distance in light years, as precise as it is worth at its size:
/// 0.42 ly, 4.2 ly, 42 ly, 4.2 kly.
String formatLightYears(final double ly) {
  if (ly >= 1000) {
    final k = ly / 1000;
    return '${k.toStringAsFixed(k >= 10 || k == k.roundToDouble() ? 0 : 1)} kly';
  }
  if (ly >= 10) return '${ly.toStringAsFixed(0)} ly';
  if (ly >= 1) return '${ly.toStringAsFixed(1)} ly';
  return '${ly.toStringAsFixed(2)} ly';
}

/// 1234.5 as `1,234.5` (`1.234,5` in German, French, Spanish and Italian), with at most [digits]
/// decimals and no trailing zeros.
String formatDecimal(final double value, {final int digits = 2}) {
  final rounded = double.parse(value.toStringAsFixed(digits));
  final whole = rounded.truncate();
  final fraction = rounded
      .abs()
      .toStringAsFixed(digits)
      .split('.')
      .last
      .replaceFirst(RegExp(r'0+$'), '');
  final sign = rounded < 0 && whole == 0 ? '-' : '';
  if (fraction.isEmpty) return '$sign${formatNumber(whole)}';
  return '$sign${formatNumber(whole)}${_decimalComma ? ',' : '.'}'
      '$fraction';
}

/// An amount of data in KB, MB or GB, as large as it is worth: `1.5 MB`.
String formatBytes(final int bytes) => bytes >= 1 << 30
    ? '${formatDecimal(bytes / (1 << 30), digits: 1)} GB'
    : bytes >= 1 << 20
    ? '${formatDecimal(bytes / (1 << 20), digits: 1)} MB'
    : '${formatNumber((bytes / 1024).ceil())} KB';
