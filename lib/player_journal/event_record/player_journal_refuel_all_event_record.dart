import 'package:edna/player_journal/player_journal.dart';

/// The ship was refuelled at a station.
class PlayerJournalRefuelAllEventRecord extends PlayerJournalEventRecord {
  static const type = 'RefuelAll';

  final int? _cost;
  int? get cost => _cost;

  final double? _amount;
  double? get amount => _amount;

  PlayerJournalRefuelAllEventRecord({
    required super.timestamp,
    final int? cost,
    final double? amount,
  }) : _cost = cost,
       _amount = amount,
       super(event: PlayerJournalRefuelAllEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalRefuelAllEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalRefuelAllEventRecord(
      timestamp: timestamp,
      cost: f.integer('Cost'),
      amount: f.decimal('Amount'),
    );
  }
}
