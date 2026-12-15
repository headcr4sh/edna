import 'package:edna/galaxy_map/catalogue_stats.dart' show CatalogueStats;
import 'package:flutter/foundation.dart' show immutable;

/// Where Spansh publishes its nightly files, see `StarCatalogue`.
const spanshDownloads = 'downloads.spansh.co.uk';

/// Use the smallest rolling file containing the missing interval. Allow
/// for generation time: Last-Modified can be hours past the last record.
/// Never silently substitute the full download after a long absence.
Uri? catalogueUpdateDump(DateTime previous, DateTime now) {
  final end = now.toUtc().add(const Duration(hours: 12));
  final gap = end.difference(previous);
  bool withinMonths(int months) => !previous.isBefore(
    DateTime.utc(
      end.year,
      end.month - months,
      end.day,
      end.hour,
      end.minute,
      end.second,
    ),
  );
  final window = switch (gap) {
    <= const Duration(days: 1) => '1day',
    <= const Duration(days: 7) => '1week',
    <= const Duration(days: 14) => '2weeks',
    _ when withinMonths(1) => '1month',
    _ when withinMonths(6) => '6months',
    _ => null,
  };
  return window == null
      ? null
      : Uri.https(spanshDownloads, '/systems_$window.json.gz');
}

enum StarCatalogueTask { idle, importing, updating }

/// The state of the Spansh catalogue shown in Preferences.
@immutable
final class StarCatalogueState {
  const StarCatalogueState({
    this.systems = 0,
    this.dumpOf,
    this.task = StarCatalogueTask.idle,
    this.progress,
    this.stats,
    this.paused = false,
    this.error,
  });

  /// Systems with positions in the galaxy database at the last dump import.
  final int systems;
  final DateTime? dumpOf;
  final StarCatalogueTask task;
  final double? progress;
  final CatalogueStats? stats;
  final bool paused;
  final String? error;

  bool get installed => dumpOf != null;
  bool get needsFullDownload =>
      dumpOf == null || catalogueUpdateDump(dumpOf!, DateTime.now()) == null;
}
