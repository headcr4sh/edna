import 'package:edna/player_journal/player_journal.dart';

/// The commander chose how to continue after dying.
class PlayerJournalResurrectEventRecord extends PlayerJournalEventRecord {
  static const type = 'Resurrect';

  /// e.g. `rebuy` or `recover`.
  final String? _option;
  String? get option => _option;

  final int? _cost;
  int? get cost => _cost;

  final bool? _bankrupt;
  bool? get bankrupt => _bankrupt;

  PlayerJournalResurrectEventRecord({
    required super.timestamp,
    final String? option,
    final int? cost,
    final bool? bankrupt,
  }) : _option = option,
       _cost = cost,
       _bankrupt = bankrupt,
       super(event: PlayerJournalResurrectEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalResurrectEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalResurrectEventRecord(
      timestamp: timestamp,
      option: f.string('Option'),
      cost: f.integer('Cost'),
      bankrupt: f.boolean('Bankrupt'),
    );
  }
}
