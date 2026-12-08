import 'package:edna/player_journal/player_journal.dart';

/// The standing with the superpowers at startup, from -100 (hostile) to 100
/// (allied). A superpower the commander never met is left out.
class PlayerJournalReputationEventRecord extends PlayerJournalEventRecord {
  static const type = 'Reputation';

  final double? _empire;
  double? get empire => _empire;

  final double? _federation;
  double? get federation => _federation;

  final double? _independent;
  double? get independent => _independent;

  final double? _alliance;
  double? get alliance => _alliance;

  PlayerJournalReputationEventRecord({
    required super.timestamp,
    final double? empire,
    final double? federation,
    final double? independent,
    final double? alliance,
  }) : _empire = empire,
       _federation = federation,
       _independent = independent,
       _alliance = alliance,
       super(event: PlayerJournalReputationEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalReputationEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalReputationEventRecord(
      timestamp: timestamp,
      empire: f.decimal('Empire'),
      federation: f.decimal('Federation'),
      independent: f.decimal('Independent'),
      alliance: f.decimal('Alliance'),
    );
  }
}
