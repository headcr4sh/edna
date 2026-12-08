import 'package:edna/player_journal/player_journal.dart';

/// The ship dropped out of supercruise.
class PlayerJournalSupercruiseExitEventRecord extends PlayerJournalEventRecord {
  static const type = 'SupercruiseExit';

  final String? _starSystem;
  String? get starSystem => _starSystem;

  final int? _systemAddress;
  int? get systemAddress => _systemAddress;

  final String? _body;
  String? get body => _body;

  final int? _bodyId;
  int? get bodyId => _bodyId;

  final String? _bodyType;
  String? get bodyType => _bodyType;

  final bool? _taxi;
  bool? get taxi => _taxi;

  final bool? _multicrew;
  bool? get multicrew => _multicrew;

  PlayerJournalSupercruiseExitEventRecord({
    required super.timestamp,
    this._starSystem,
    this._systemAddress,
    this._body,
    this._bodyId,
    this._bodyType,
    this._taxi,
    this._multicrew,
  }) : super(event: PlayerJournalSupercruiseExitEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalSupercruiseExitEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalSupercruiseExitEventRecord(
      timestamp: timestamp,
      starSystem: f.string('StarSystem'),
      systemAddress: f.integer('SystemAddress'),
      body: f.string('Body'),
      bodyId: f.integer('BodyID'),
      bodyType: f.string('BodyType'),
      taxi: f.boolean('Taxi'),
      multicrew: f.boolean('Multicrew'),
    );
  }
}
