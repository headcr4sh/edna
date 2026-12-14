/// Elapsed time, also across daylight saving changes.
enum FlightPeriod {
  day(1),
  week(7),
  month(31),
  year(365);

  const FlightPeriod(this.days);
  final int days;
  Duration get duration => Duration(days: days);
}

/// A relative start is measured back from the chosen end, which follows
/// the clock until the commander pins it to a particular journal second.
final class FlightHistoryFilter {
  const FlightHistoryFilter({
    this.period = FlightPeriod.day,
    this.from,
    this.to,
  });

  final FlightPeriod period;
  final DateTime? from;
  final DateTime? to;

  ({DateTime from, DateTime to}) range(DateTime now) {
    final end =
        to ??
        DateTime.fromMillisecondsSinceEpoch(
          now.millisecondsSinceEpoch ~/ 1000 * 1000,
          isUtc: true,
        );
    return (from: from ?? end.subtract(period.duration), to: end);
  }

  List<String> toSettings() => [
    from?.toUtc().toIso8601String() ?? period.name,
    to?.toUtc().toIso8601String() ?? 'now',
  ];

  factory FlightHistoryFilter.fromSettings(List<String>? values) {
    if (values case [final start, final end]) {
      final period = FlightPeriod.values.asNameMap()[start];
      final from = DateTime.tryParse(start)?.toUtc();
      final to = DateTime.tryParse(end)?.toUtc();
      if ((period != null || from != null) &&
          (end == 'now' || to != null) &&
          (from == null || to == null || !from.isAfter(to))) {
        return FlightHistoryFilter(
          period: period ?? FlightPeriod.day,
          from: from,
          to: to,
        );
      }
    }
    return const FlightHistoryFilter();
  }
}
