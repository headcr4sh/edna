import 'package:edna/player_journal/player_journal.dart';

/// A mission was accepted. Which fields are set depends on the kind of mission.
class PlayerJournalMissionAcceptedEventRecord extends PlayerJournalEventRecord {
  static const type = 'MissionAccepted';

  final String? _faction;
  String? get faction => _faction;

  /// The internal name, e.g. `Mission_Delivery`.
  final String? _name;
  String? get name => _name;

  final String? _localisedName;
  String? get localisedName => _localisedName;

  final int? _missionId;
  int? get missionId => _missionId;

  final DateTime? _expiry;
  DateTime? get expiry => _expiry;

  final bool? _wing;
  bool? get wing => _wing;

  final String? _influence;
  String? get influence => _influence;

  final String? _reputation;
  String? get reputation => _reputation;

  final int? _reward;
  int? get reward => _reward;

  final String? _commodity;
  String? get commodity => _commodity;

  final String? _commodityLocalised;

  /// [commodity] as the player sees it, falling back to the raw value.
  String? get commodityLocalised => _commodityLocalised ?? _commodity;

  final int? _count;
  int? get count => _count;

  final String? _donation;
  String? get donation => _donation;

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

  final int? _killCount;
  int? get killCount => _killCount;

  final String? _destinationSystem;
  String? get destinationSystem => _destinationSystem;

  final String? _destinationStation;
  String? get destinationStation => _destinationStation;

  final String? _destinationSettlement;
  String? get destinationSettlement => _destinationSettlement;

  final int? _passengerCount;
  int? get passengerCount => _passengerCount;

  final bool? _passengerVips;
  bool? get passengerVips => _passengerVips;

  final bool? _passengerWanted;
  bool? get passengerWanted => _passengerWanted;

  final String? _passengerType;
  String? get passengerType => _passengerType;

  /// The name of the mission as the player sees it, falling back to [name].
  String? get title => _localisedName ?? _name;

  PlayerJournalMissionAcceptedEventRecord({
    required super.timestamp,
    final String? faction,
    final String? name,
    final String? localisedName,
    final int? missionId,
    final DateTime? expiry,
    final bool? wing,
    final String? influence,
    final String? reputation,
    final int? reward,
    final String? commodity,
    final String? commodityLocalised,
    final int? count,
    final String? donation,
    final String? target,
    final String? targetLocalised,
    final String? targetType,
    final String? targetTypeLocalised,
    final String? targetFaction,
    final int? killCount,
    final String? destinationSystem,
    final String? destinationStation,
    final String? destinationSettlement,
    final int? passengerCount,
    final bool? passengerVips,
    final bool? passengerWanted,
    final String? passengerType,
  }) : _faction = faction,
       _name = name,
       _localisedName = localisedName,
       _missionId = missionId,
       _expiry = expiry,
       _wing = wing,
       _influence = influence,
       _reputation = reputation,
       _reward = reward,
       _commodity = commodity,
       _commodityLocalised = commodityLocalised,
       _count = count,
       _donation = donation,
       _target = target,
       _targetLocalised = targetLocalised,
       _targetType = targetType,
       _targetTypeLocalised = targetTypeLocalised,
       _targetFaction = targetFaction,
       _killCount = killCount,
       _destinationSystem = destinationSystem,
       _destinationStation = destinationStation,
       _destinationSettlement = destinationSettlement,
       _passengerCount = passengerCount,
       _passengerVips = passengerVips,
       _passengerWanted = passengerWanted,
       _passengerType = passengerType,
       super(event: PlayerJournalMissionAcceptedEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalMissionAcceptedEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalMissionAcceptedEventRecord(
      timestamp: timestamp,
      faction: f.string('Faction'),
      name: f.string('Name'),
      localisedName: f.string('LocalisedName'),
      missionId: f.integer('MissionID'),
      expiry: f.dateTime('Expiry'),
      wing: f.boolean('Wing'),
      influence: f.string('Influence'),
      reputation: f.string('Reputation'),
      reward: f.integer('Reward'),
      commodity: f.string('Commodity'),
      commodityLocalised: f.string('Commodity_Localised'),
      count: f.integer('Count'),
      donation: f.string('Donation'),
      target: f.string('Target'),
      targetLocalised: f.string('Target_Localised'),
      targetType: f.string('TargetType'),
      targetTypeLocalised: f.string('TargetType_Localised'),
      targetFaction: f.string('TargetFaction'),
      killCount: f.integer('KillCount'),
      destinationSystem: f.string('DestinationSystem'),
      destinationStation: f.string('DestinationStation'),
      destinationSettlement: f.string('DestinationSettlement'),
      passengerCount: f.integer('PassengerCount'),
      passengerVips: f.boolean('PassengerVIPs'),
      passengerWanted: f.boolean('PassengerWanted'),
      passengerType: f.string('PassengerType'),
    );
  }
}
