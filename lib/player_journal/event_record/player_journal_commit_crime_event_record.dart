import 'package:edna/player_journal/player_journal.dart';

/// The commander committed a crime and got a fine or a bounty for it.
class PlayerJournalCommitCrimeEventRecord extends PlayerJournalEventRecord {
  static const type = 'CommitCrime';

  /// e.g. `assault`, `murder`, `collidedAtSpeedInNoFireZone`.
  final String? _crimeType;
  String? get crimeType => _crimeType;

  final String? _crimeTypeLocalised;

  /// [crimeType] as the player sees it, falling back to the raw value.
  String? get crimeTypeLocalised => _crimeTypeLocalised ?? _crimeType;

  final String? _faction;
  String? get faction => _faction;

  final String? _victim;
  String? get victim => _victim;

  final String? _victimLocalised;

  /// [victim] as the player sees it, falling back to the raw value.
  String? get victimLocalised => _victimLocalised ?? _victim;

  final int? _fine;
  int? get fine => _fine;

  final int? _bounty;
  int? get bounty => _bounty;

  PlayerJournalCommitCrimeEventRecord({
    required super.timestamp,
    this._crimeType,
    this._crimeTypeLocalised,
    this._faction,
    this._victim,
    this._victimLocalised,
    this._fine,
    this._bounty,
  }) : super(event: PlayerJournalCommitCrimeEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalCommitCrimeEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalCommitCrimeEventRecord(
      timestamp: timestamp,
      crimeType: f.string('CrimeType'),
      crimeTypeLocalised: f.string('CrimeType_Localised'),
      faction: f.string('Faction'),
      victim: f.string('Victim'),
      victimLocalised: f.string('Victim_Localised'),
      fine: f.integer('Fine'),
      bounty: f.integer('Bounty'),
    );
  }
}
