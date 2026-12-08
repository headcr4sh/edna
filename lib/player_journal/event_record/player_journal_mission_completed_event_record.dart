import 'package:edna/player_journal/player_journal.dart';

/// A mission was handed in.
class PlayerJournalMissionCompletedEventRecord
    extends PlayerJournalEventRecord {
  static const type = 'MissionCompleted';

  final String? _faction;
  String? get faction => _faction;

  final String? _name;
  String? get name => _name;

  final String? _localisedName;
  String? get localisedName => _localisedName;

  final int? _missionId;
  int? get missionId => _missionId;

  final String? _commodity;
  String? get commodity => _commodity;

  final String? _commodityLocalised;

  /// [commodity] as the player sees it, falling back to the raw value.
  String? get commodityLocalised => _commodityLocalised ?? _commodity;

  final int? _count;
  int? get count => _count;

  final String? _target;
  String? get target => _target;

  final String? _targetLocalised;

  /// [target] as the player sees it, falling back to the raw value.
  String? get targetLocalised => _targetLocalised ?? _target;

  final String? _targetType;
  String? get targetType => _targetType;

  final String? _targetTypeLocalised;

  /// [targetType] as the player sees it, falling back to the raw value.
  String? get targetTypeLocalised => _targetTypeLocalised ?? _targetType;

  final String? _targetFaction;
  String? get targetFaction => _targetFaction;

  final String? _destinationSystem;
  String? get destinationSystem => _destinationSystem;

  final String? _destinationStation;
  String? get destinationStation => _destinationStation;

  final String? _destinationSettlement;
  String? get destinationSettlement => _destinationSettlement;

  final int? _reward;
  int? get reward => _reward;

  final int? _donated;
  int? get donated => _donated;

  final List<dynamic>? _commodityReward;
  List<dynamic>? get commodityReward => _commodityReward;

  final List<MaterialAmount> _materialsReward;
  List<MaterialAmount> get materialsReward => _materialsReward;

  final List<dynamic>? _factionEffects;
  List<dynamic>? get factionEffects => _factionEffects;

  /// The name of the mission as the player sees it, falling back to [name].
  String? get title => _localisedName ?? _name;

  PlayerJournalMissionCompletedEventRecord({
    required super.timestamp,
    this._faction,
    this._name,
    this._localisedName,
    this._missionId,
    this._commodity,
    this._commodityLocalised,
    this._count,
    this._target,
    this._targetLocalised,
    this._targetType,
    this._targetTypeLocalised,
    this._targetFaction,
    this._destinationSystem,
    this._destinationStation,
    this._destinationSettlement,
    this._reward,
    this._donated,
    this._commodityReward,
    this._materialsReward = const [],
    this._factionEffects,
  }) : super(event: PlayerJournalMissionCompletedEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMissionCompletedEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMissionCompletedEventRecord(
      timestamp: timestamp,
      faction: f.string('Faction'),
      name: f.string('Name'),
      localisedName: f.string('LocalisedName'),
      missionId: f.integer('MissionID'),
      commodity: f.string('Commodity'),
      commodityLocalised: f.string('Commodity_Localised'),
      count: f.integer('Count'),
      target: f.string('Target'),
      targetLocalised: f.string('Target_Localised'),
      targetType: f.string('TargetType'),
      targetTypeLocalised: f.string('TargetType_Localised'),
      targetFaction: f.string('TargetFaction'),
      destinationSystem: f.string('DestinationSystem'),
      destinationStation: f.string('DestinationStation'),
      destinationSettlement: f.string('DestinationSettlement'),
      reward: f.integer('Reward'),
      donated: f.integer('Donated'),
      commodityReward: f.list('CommodityReward'),
      materialsReward: MaterialAmount.listOf(f.objects('MaterialsReward')),
      factionEffects: f.list('FactionEffects'),
    );
  }
}
