import 'package:edna/player_journal/player_journal.dart';

/// The commander was interdicted, by a player or an NPC.
class PlayerJournalInterdictedEventRecord extends PlayerJournalEventRecord {
  static const type = 'Interdicted';

  final bool? _submitted;
  bool? get submitted => _submitted;

  final String? _interdictor;
  String? get interdictor => _interdictor;

  final String? _interdictorLocalised;

  /// [interdictor] as the player sees it, falling back to the raw value.
  String? get interdictorLocalised => _interdictorLocalised ?? _interdictor;

  final bool? _isPlayer;
  bool? get isPlayer => _isPlayer;

  final bool? _isThargoid;
  bool? get isThargoid => _isThargoid;

  final int? _combatRank;
  int? get combatRank => _combatRank;

  final String? _faction;
  String? get faction => _faction;

  final String? _power;
  String? get power => _power;

  PlayerJournalInterdictedEventRecord({
    required super.timestamp,
    final bool? submitted,
    final String? interdictor,
    final String? interdictorLocalised,
    final bool? isPlayer,
    final bool? isThargoid,
    final int? combatRank,
    final String? faction,
    final String? power,
  }) : _submitted = submitted,
       _interdictor = interdictor,
       _interdictorLocalised = interdictorLocalised,
       _isPlayer = isPlayer,
       _isThargoid = isThargoid,
       _combatRank = combatRank,
       _faction = faction,
       _power = power,
       super(event: PlayerJournalInterdictedEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalInterdictedEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalInterdictedEventRecord(
      timestamp: timestamp,
      submitted: f.boolean('Submitted'),
      interdictor: f.string('Interdictor'),
      interdictorLocalised: f.string('Interdictor_Localised'),
      isPlayer: f.boolean('IsPlayer'),
      isThargoid: f.boolean('IsThargoid'),
      combatRank: f.integer('CombatRank'),
      faction: f.string('Faction'),
      power: f.string('Power'),
    );
  }
}
