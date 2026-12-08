import 'package:edna/player_journal/player_journal.dart';

/// The commander gave a mission up.
class PlayerJournalMissionAbandonedEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'MissionAbandoned';

  final String? _name;
  String? get name => _name;

  final String? _localisedName;
  String? get localisedName => _localisedName;

  final int? _missionId;
  int? get missionId => _missionId;

  final int? _fine;
  int? get fine => _fine;

  /// The name of the mission as the player sees it, falling back to [name].
  String? get title => _localisedName ?? _name;

  PlayerJournalMissionAbandonedEventRecord({
    required super.timestamp,
    final String? name,
    final String? localisedName,
    final int? missionId,
    final int? fine,
  }) : _name = name,
       _localisedName = localisedName,
       _missionId = missionId,
       _fine = fine,
       super(event: PlayerJournalMissionAbandonedEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMissionAbandonedEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMissionAbandonedEventRecord(
      timestamp: timestamp,
      name: f.string('Name'),
      localisedName: f.string('LocalisedName'),
      missionId: f.integer('MissionID'),
      fine: f.integer('Fine'),
    );
  }
}
