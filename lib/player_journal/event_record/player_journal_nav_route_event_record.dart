import 'package:edna/player_journal/player_journal.dart';

/// A route was plotted in the galaxy map.
///
/// The journal line has no route since update 3.7, the game writes it to
/// `NavRoute.json`; [route] reads it from the companion data attached to this
/// record, see `CompanionFiles`, and from the line itself for older journals.
class PlayerJournalNavRouteEventRecord extends PlayerJournalEventRecord {
  static const type = 'NavRoute';

  /// The jumps of the route, starting with the current system; empty while
  /// neither the line nor the companion file has one.
  List<NavRouteEntry> get route {
    final entries =
        JournalFields(rawJson).objects('Route') ??
        JournalFields(companion ?? const {}).objects('Route') ??
        const <Map<String, dynamic>>[];
    return [for (final entry in entries) NavRouteEntry(entry)];
  }

  PlayerJournalNavRouteEventRecord({required super.timestamp})
    : super(event: PlayerJournalNavRouteEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalNavRouteEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    return PlayerJournalNavRouteEventRecord(timestamp: timestamp);
  }
}
