import 'package:edna/player_journal/player_journal.dart';

/// The hull of the ship, or of a fighter, fell below another 20 percent.
class PlayerJournalHullDamageEventRecord extends PlayerJournalEventRecord {
  static const type = 'HullDamage';

  /// From 0 to 1.
  final double? _health;
  double? get health => _health;

  final bool? _playerPilot;
  bool? get playerPilot => _playerPilot;

  final bool? _fighter;
  bool? get fighter => _fighter;

  PlayerJournalHullDamageEventRecord({
    required super.timestamp,
    final double? health,
    final bool? playerPilot,
    final bool? fighter,
  }) : _health = health,
       _playerPilot = playerPilot,
       _fighter = fighter,
       super(event: PlayerJournalHullDamageEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalHullDamageEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalHullDamageEventRecord(
      timestamp: timestamp,
      health: f.decimal('Health'),
      playerPilot: f.boolean('PlayerPilot'),
      fighter: f.boolean('Fighter'),
    );
  }
}
