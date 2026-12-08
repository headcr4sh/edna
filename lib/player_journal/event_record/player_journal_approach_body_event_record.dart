import 'package:edna/player_journal/player_journal.dart';

/// The ship came close enough to a planet for orbital cruise.
class PlayerJournalApproachBodyEventRecord extends PlayerJournalEventRecord {
  static const type = 'ApproachBody';

  final String? _starSystem;
  String? get starSystem => _starSystem;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final String? _body;
  String? get body => _body;

  final int? _bodyId;
  int? get bodyId => _bodyId;

  PlayerJournalApproachBodyEventRecord({
    required super.timestamp,
    final String? starSystem,
    final int? systemAddress,
    final String? body,
    final int? bodyId,
  }) : _starSystem = starSystem,
       _systemAddress = systemAddress,
       _body = body,
       _bodyId = bodyId,
       super(event: PlayerJournalApproachBodyEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalApproachBodyEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalApproachBodyEventRecord(
      timestamp: timestamp,
      starSystem: f.string('StarSystem'),
      systemAddress: f.integer('SystemAddress'),
      body: f.string('Body'),
      bodyId: f.integer('BodyID'),
    );
  }
}
