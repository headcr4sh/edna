import 'package:edna/player_journal/player_journal.dart';

/// The ship entered supercruise.
class PlayerJournalSupercruiseEntryEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'SupercruiseEntry';

  final String? _starSystem;
  String? get starSystem => _starSystem;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final bool? _taxi;
  bool? get taxi => _taxi;

  final bool? _multicrew;
  bool? get multicrew => _multicrew;

  PlayerJournalSupercruiseEntryEventRecord({
    required super.timestamp,
    final String? starSystem,
    final int? systemAddress,
    final bool? taxi,
    final bool? multicrew,
  }) : _starSystem = starSystem,
       _systemAddress = systemAddress,
       _taxi = taxi,
       _multicrew = multicrew,
       super(event: PlayerJournalSupercruiseEntryEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalSupercruiseEntryEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalSupercruiseEntryEventRecord(
      timestamp: timestamp,
      starSystem: f.string('StarSystem'),
      systemAddress: f.integer('SystemAddress'),
      taxi: f.boolean('Taxi'),
      multicrew: f.boolean('Multicrew'),
    );
  }
}
