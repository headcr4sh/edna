import 'package:edna/player_journal/player_journal.dart';

/// One of the `Jurisdictions` of a `CommitCrime` (game 4.5): a faction or a
/// Powerplay power the crime is against.
class PlayerJournalCrimeJurisdiction {
  /// `Faction` or `Power`.
  final String? type;
  final String? name;
  final int? factionId;
  final int? powerId;
  final int? fine;
  final int? bounty;

  /// Whether the authorities know of the crime yet.
  final bool? confirmed;

  /// Whether the jurisdiction is now hostile to the commander.
  final bool? hostile;

  const PlayerJournalCrimeJurisdiction({
    this.type,
    this.name,
    this.factionId,
    this.powerId,
    this.fine,
    this.bounty,
    this.confirmed,
    this.hostile,
  });

  factory PlayerJournalCrimeJurisdiction.fromJson(
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalCrimeJurisdiction(
      type: f.string('Type'),
      name: f.string('Name'),
      factionId: f.integer('FactionID'),
      powerId: f.integer('PowerID'),
      fine: f.integer('Fine'),
      bounty: f.integer('Bounty'),
      confirmed: f.boolean('Confirmed'),
      hostile: f.boolean('Hostile'),
    );
  }
}

/// The commander committed a crime and got a fine or a bounty for it.
///
/// Since game 4.5 the faction, fine and bounty are in [jurisdictions]; the
/// top-level fields are those of older journals.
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

  final List<PlayerJournalCrimeJurisdiction> _jurisdictions;
  List<PlayerJournalCrimeJurisdiction> get jurisdictions => _jurisdictions;

  PlayerJournalCommitCrimeEventRecord({
    required super.timestamp,
    this._crimeType,
    this._crimeTypeLocalised,
    this._faction,
    this._victim,
    this._victimLocalised,
    this._fine,
    this._bounty,
    this._jurisdictions = const [],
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
      jurisdictions: [
        for (final j
            in f.objects('Jurisdictions') ?? const <Map<String, dynamic>>[])
          PlayerJournalCrimeJurisdiction.fromJson(j),
      ],
    );
  }
}
