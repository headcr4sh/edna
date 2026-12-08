import 'package:edna/player_journal/player_journal.dart';

/// A bounty was awarded for a kill.
///
/// Ships list each paying faction in [rewards] and the sum in [totalReward];
/// skimmers and other small targets have a single [faction] and [reward]
/// instead.
class PlayerJournalBountyEventRecord extends PlayerJournalEventRecord {
  static const type = 'Bounty';

  final String? _target;
  String? get target => _target;

  final String? _targetLocalised;

  /// [target] as the player sees it, falling back to the raw value.
  String? get targetLocalised => _targetLocalised ?? _target;

  final String? _victimFaction;
  String? get victimFaction => _victimFaction;

  final String? _victimFactionLocalised;

  /// [victimFaction] as the player sees it, falling back to the raw value.
  String? get victimFactionLocalised =>
      _victimFactionLocalised ?? _victimFaction;

  final List<BountyReward> _rewards;
  List<BountyReward> get rewards => _rewards;

  final int? _totalReward;
  int? get totalReward => _totalReward;

  final String? _faction;
  String? get faction => _faction;

  final int? _reward;
  int? get reward => _reward;

  final int? _sharedWithOthers;
  int? get sharedWithOthers => _sharedWithOthers;

  final String? _pilotName;
  String? get pilotName => _pilotName;

  final String? _pilotNameLocalised;

  /// [pilotName] as the player sees it, falling back to the raw value.
  String? get pilotNameLocalised => _pilotNameLocalised ?? _pilotName;

  /// What the kill earned, whichever way the event lists it.
  int? get amount => _totalReward ?? _reward;

  PlayerJournalBountyEventRecord({
    required super.timestamp,
    final String? target,
    final String? targetLocalised,
    final String? victimFaction,
    final String? victimFactionLocalised,
    final List<BountyReward> rewards = const [],
    final int? totalReward,
    final String? faction,
    final int? reward,
    final int? sharedWithOthers,
    final String? pilotName,
    final String? pilotNameLocalised,
  }) : _target = target,
       _targetLocalised = targetLocalised,
       _victimFaction = victimFaction,
       _victimFactionLocalised = victimFactionLocalised,
       _rewards = rewards,
       _totalReward = totalReward,
       _faction = faction,
       _reward = reward,
       _sharedWithOthers = sharedWithOthers,
       _pilotName = pilotName,
       _pilotNameLocalised = pilotNameLocalised,
       super(event: PlayerJournalBountyEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalBountyEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalBountyEventRecord(
      timestamp: timestamp,
      target: f.string('Target'),
      targetLocalised: f.string('Target_Localised'),
      victimFaction: f.string('VictimFaction'),
      victimFactionLocalised: f.string('VictimFaction_Localised'),
      rewards: [
        for (final r in f.objects('Rewards') ?? const <Map<String, dynamic>>[])
          BountyReward(r),
      ],
      totalReward: f.integer('TotalReward'),
      faction: f.string('Faction'),
      reward: f.integer('Reward'),
      sharedWithOthers: f.integer('SharedWithOthers'),
      pilotName: f.string('PilotName'),
      pilotNameLocalised: f.string('PilotName_Localised'),
    );
  }
}
