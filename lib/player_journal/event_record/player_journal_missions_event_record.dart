import 'package:edna/player_journal/player_journal.dart';

/// The missions the commander has, written at startup.
class PlayerJournalMissionsEventRecord extends PlayerJournalEventRecord {
  static const type = 'Missions';

  final List<MissionSummary> _active;
  List<MissionSummary> get active => _active;

  final List<MissionSummary> _failed;
  List<MissionSummary> get failed => _failed;

  final List<MissionSummary> _complete;
  List<MissionSummary> get complete => _complete;

  PlayerJournalMissionsEventRecord({
    required super.timestamp,
    final List<MissionSummary> active = const [],
    final List<MissionSummary> failed = const [],
    final List<MissionSummary> complete = const [],
  }) : _active = active,
       _failed = failed,
       _complete = complete,
       super(event: PlayerJournalMissionsEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMissionsEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMissionsEventRecord(
      timestamp: timestamp,
      active: [
        for (final m in f.objects('Active') ?? const <Map<String, dynamic>>[])
          MissionSummary(m),
      ],
      failed: [
        for (final m in f.objects('Failed') ?? const <Map<String, dynamic>>[])
          MissionSummary(m),
      ],
      complete: [
        for (final m in f.objects('Complete') ?? const <Map<String, dynamic>>[])
          MissionSummary(m),
      ],
    );
  }
}
