import 'package:edna/player_journal/player_journal.dart';

/// Fuel was scooped from a star; written every 5 tons and when scooping
/// stops.
class PlayerJournalFuelScoopEventRecord extends PlayerJournalEventRecord {
  static const type = 'FuelScoop';

  final double? _scooped;
  double? get scooped => _scooped;

  /// The fuel in the main tank afterwards.
  final double? _total;
  double? get total => _total;

  PlayerJournalFuelScoopEventRecord({
    required super.timestamp,
    final double? scooped,
    final double? total,
  }) : _scooped = scooped,
       _total = total,
       super(event: PlayerJournalFuelScoopEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalFuelScoopEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalFuelScoopEventRecord(
      timestamp: timestamp,
      scooped: f.decimal('Scooped'),
      total: f.decimal('Total'),
    );
  }
}
