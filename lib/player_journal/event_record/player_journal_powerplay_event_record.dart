import 'package:edna/player_journal/player_journal.dart';

/// The power the commander is pledged to, written at startup.
///
/// Powerplay 2.0 (update 4.0, October 2024) dropped `Votes` and added the
/// `PowerplayMerits` and `PowerplayRank` events; [votes] is only set in older
/// journals.
class PlayerJournalPowerplayEventRecord extends PlayerJournalEventRecord {
  static const type = 'Powerplay';

  final String? _power;
  String? get power => _power;

  final int? _rank;
  int? get rank => _rank;

  final int? _merits;
  int? get merits => _merits;

  final int? _votes;
  int? get votes => _votes;

  /// Seconds since the pledge.
  final int? _timePledged;
  int? get timePledged => _timePledged;

  PlayerJournalPowerplayEventRecord({
    required super.timestamp,
    final String? power,
    final int? rank,
    final int? merits,
    final int? votes,
    final int? timePledged,
  }) : _power = power,
       _rank = rank,
       _merits = merits,
       _votes = votes,
       _timePledged = timePledged,
       super(event: PlayerJournalPowerplayEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalPowerplayEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalPowerplayEventRecord(
      timestamp: timestamp,
      power: f.string('Power'),
      rank: f.integer('Rank'),
      merits: f.integer('Merits'),
      votes: f.integer('Votes'),
      timePledged: f.integer('TimePledged'),
    );
  }
}
