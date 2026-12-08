import 'package:edna/player_journal/player_journal.dart';

/// The frame shift drive charged for a jump to hyperspace or supercruise.
class PlayerJournalStartJumpEventRecord extends PlayerJournalEventRecord {
  static const type = 'StartJump';

  /// `Hyperspace` or `Supercruise`.
  final String? _jumpType;
  String? get jumpType => _jumpType;

  final bool? _taxi;
  bool? get taxi => _taxi;

  /// Only set for a hyperspace jump.
  final String? _starSystem;
  String? get starSystem => _starSystem;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final String? _starClass;
  String? get starClass => _starClass;

  PlayerJournalStartJumpEventRecord({
    required super.timestamp,
    final String? jumpType,
    final bool? taxi,
    final String? starSystem,
    final int? systemAddress,
    final String? starClass,
  }) : _jumpType = jumpType,
       _taxi = taxi,
       _starSystem = starSystem,
       _systemAddress = systemAddress,
       _starClass = starClass,
       super(event: PlayerJournalStartJumpEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalStartJumpEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalStartJumpEventRecord(
      timestamp: timestamp,
      jumpType: f.string('JumpType'),
      taxi: f.boolean('Taxi'),
      starSystem: f.string('StarSystem'),
      systemAddress: f.integer('SystemAddress'),
      starClass: f.string('StarClass'),
    );
  }
}
