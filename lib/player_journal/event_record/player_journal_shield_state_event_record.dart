import 'package:edna/player_journal/player_journal.dart';

/// The shields went down or came back up.
class PlayerJournalShieldStateEventRecord extends PlayerJournalEventRecord {
  static const type = 'ShieldState';

  final bool? _shieldsUp;
  bool? get shieldsUp => _shieldsUp;

  PlayerJournalShieldStateEventRecord({
    required super.timestamp,
    final bool? shieldsUp,
  }) : _shieldsUp = shieldsUp,
       super(event: PlayerJournalShieldStateEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalShieldStateEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalShieldStateEventRecord(
      timestamp: timestamp,
      shieldsUp: f.boolean('ShieldsUp'),
    );
  }
}
