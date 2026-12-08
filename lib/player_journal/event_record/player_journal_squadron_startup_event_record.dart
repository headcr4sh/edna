import 'package:edna/player_journal/player_journal.dart';

/// The squadron the commander is in, written at startup.
class PlayerJournalSquadronStartupEventRecord extends PlayerJournalEventRecord {
  static const type = 'SquadronStartup';

  final String? _squadronName;
  String? get squadronName => _squadronName;

  final int? _currentRank;
  int? get currentRank => _currentRank;

  PlayerJournalSquadronStartupEventRecord({
    required super.timestamp,
    final String? squadronName,
    final int? currentRank,
  }) : _squadronName = squadronName,
       _currentRank = currentRank,
       super(event: PlayerJournalSquadronStartupEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalSquadronStartupEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalSquadronStartupEventRecord(
      timestamp: timestamp,
      squadronName: f.string('SquadronName'),
      currentRank: f.integer('CurrentRank'),
    );
  }
}
