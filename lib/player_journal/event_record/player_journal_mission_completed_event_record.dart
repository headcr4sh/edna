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
    final String? faction,
    final String? name,
    final String? localisedName,
    final int? missionId,
    final String? commodity,
    final String? commodityLocalised,
    final int? count,
    final String? target,
    final String? targetLocalised,
    final String? targetType,
    final String? targetTypeLocalised,
    final String? targetFaction,
    final String? destinationSystem,
    final String? destinationStation,
    final String? destinationSettlement,
    final int? reward,
    final int? donated,
    final List<dynamic>? commodityReward,
    final List<MaterialAmount> materialsReward = const [],
    final List<dynamic>? factionEffects,
  }) : _faction = faction,
       _name = name,
       _localisedName = localisedName,
       _missionId = missionId,
       _commodity = commodity,
       _commodityLocalised = commodityLocalised,
       _count = count,
       _target = target,
       _targetLocalised = targetLocalised,
       _targetType = targetType,
       _targetTypeLocalised = targetTypeLocalised,
       _targetFaction = targetFaction,
       _destinationSystem = destinationSystem,
       _destinationStation = destinationStation,
       _destinationSettlement = destinationSettlement,
       _reward = reward,
       _donated = donated,
       _commodityReward = commodityReward,
       _materialsReward = materialsReward,
       _factionEffects = factionEffects,
       super(event: PlayerJournalMissionCompletedEventRecord.type);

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
