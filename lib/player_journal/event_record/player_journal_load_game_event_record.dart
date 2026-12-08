import 'package:edna/player_journal/player_journal.dart';

/// Written at startup once the commander is loaded: ship, credits and game mode.
class PlayerJournalLoadGameEventRecord extends PlayerJournalEventRecord {
  static const type = 'LoadGame';

  final String? _commander;
  String? get commander => _commander;

  /// The Frontier ID of the commander.
  final String? _fid;
  String? get fid => _fid;

  final bool? _horizons;
  bool? get horizons => _horizons;

  final bool? _odyssey;
  bool? get odyssey => _odyssey;

  /// The internal ship type, e.g. `TypeX_3`.
  final String? _ship;
  String? get ship => _ship;

  final String? _shipLocalised;

  /// [ship] as the player sees it, falling back to the raw value.
  String? get shipLocalised => _shipLocalised ?? _ship;

  final int? _shipId;
  int? get shipId => _shipId;

  final String? _shipName;
  String? get shipName => _shipName;

  final String? _shipIdent;
  String? get shipIdent => _shipIdent;

  final double? _fuelLevel;
  double? get fuelLevel => _fuelLevel;

  final double? _fuelCapacity;
  double? get fuelCapacity => _fuelCapacity;

  final bool? _startLanded;
  bool? get startLanded => _startLanded;

  final bool? _startDead;
  bool? get startDead => _startDead;

  /// `Open`, `Solo` or `Group`.
  final String? _gameMode;
  String? get gameMode => _gameMode;

  /// The private group, only set in game mode `Group`.
  final String? _group;
  String? get group => _group;

  final int? _credits;
  int? get credits => _credits;

  final int? _loan;
  int? get loan => _loan;

  final String? _language;
  String? get language => _language;

  final String? _gameVersion;
  String? get gameVersion => _gameVersion;

  final String? _build;
  String? get build => _build;

  PlayerJournalLoadGameEventRecord({
    required super.timestamp,
    final String? commander,
    final String? fid,
    final bool? horizons,
    final bool? odyssey,
    final String? ship,
    final String? shipLocalised,
    final int? shipId,
    final String? shipName,
    final String? shipIdent,
    final double? fuelLevel,
    final double? fuelCapacity,
    final bool? startLanded,
    final bool? startDead,
    final String? gameMode,
    final String? group,
    final int? credits,
    final int? loan,
    final String? language,
    final String? gameVersion,
    final String? build,
  }) : _commander = commander,
       _fid = fid,
       _horizons = horizons,
       _odyssey = odyssey,
       _ship = ship,
       _shipLocalised = shipLocalised,
       _shipId = shipId,
       _shipName = shipName,
       _shipIdent = shipIdent,
       _fuelLevel = fuelLevel,
       _fuelCapacity = fuelCapacity,
       _startLanded = startLanded,
       _startDead = startDead,
       _gameMode = gameMode,
       _group = group,
       _credits = credits,
       _loan = loan,
       _language = language,
       _gameVersion = gameVersion,
       _build = build,
       super(event: PlayerJournalLoadGameEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalLoadGameEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalLoadGameEventRecord(
      timestamp: timestamp,
      commander: f.string('Commander'),
      fid: f.string('FID'),
      horizons: f.boolean('Horizons'),
      odyssey: f.boolean('Odyssey'),
      ship: f.string('Ship'),
      shipLocalised: f.string('Ship_Localised'),
      shipId: f.integer('ShipID'),
      shipName: f.string('ShipName'),
      shipIdent: f.string('ShipIdent'),
      fuelLevel: f.decimal('FuelLevel'),
      fuelCapacity: f.decimal('FuelCapacity'),
      startLanded: f.boolean('StartLanded'),
      startDead: f.boolean('StartDead'),
      gameMode: f.string('GameMode'),
      group: f.string('Group'),
      credits: f.integer('Credits'),
      loan: f.integer('Loan'),
      language: f.string('language'),
      gameVersion: f.string('gameversion'),
      build: f.string('build'),
    );
  }
}
