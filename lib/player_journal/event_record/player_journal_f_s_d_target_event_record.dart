import 'package:edna/player_journal/player_journal.dart';

/// A system was selected as the next jump target.
class PlayerJournalFSDTargetEventRecord extends PlayerJournalEventRecord {
  static const type = 'FSDTarget';

  /// The name of the target system.
  final String? _name;
  String? get name => _name;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final String? _starClass;
  String? get starClass => _starClass;

  final int? _remainingJumpsInRoute;
  int? get remainingJumpsInRoute => _remainingJumpsInRoute;

  PlayerJournalFSDTargetEventRecord({
    required super.timestamp,
    final String? name,
    final int? systemAddress,
    final String? starClass,
    final int? remainingJumpsInRoute,
  }) : _name = name,
       _systemAddress = systemAddress,
       _starClass = starClass,
       _remainingJumpsInRoute = remainingJumpsInRoute,
       super(event: PlayerJournalFSDTargetEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalFSDTargetEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalFSDTargetEventRecord(
      timestamp: timestamp,
      name: f.string('Name'),
      systemAddress: f.integer('SystemAddress'),
      starClass: f.string('StarClass'),
      remainingJumpsInRoute: f.integer('RemainingJumpsInRoute'),
    );
  }
}
