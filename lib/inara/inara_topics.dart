/// What the player may hand over to Inara, each switched on or off on its
/// own, see `EdnaAppSettings.inaraTopicsOff`: every Inara event E.D.N.A.
/// sends belongs to exactly one, see [InaraTopic.of].
enum InaraTopic {
  travel('Jumps and dockings', {
    'addCommanderTravelFSDJump',
    'addCommanderTravelDock',
    'addCommanderTravelCarrierJump',
    'setCommanderTravelLocation',
  }),
  landings('Landings', {'addCommanderTravelLand'}),
  ranks('Pilot ranks', {'setCommanderRankPilot'}),
  statistics('Statistics', {'setCommanderGameStatistics'}),
  credits('Credits', {'setCommanderCredits'}),
  engineers('Engineers', {'setCommanderRankEngineer'}),
  powerplay('Powerplay', {'setCommanderRankPower'}),
  reputation('Reputation', {
    'setCommanderReputationMajorFaction',
    'setCommanderReputationMinorFaction',
  }),
  ships('Ships and fleet', {
    'setCommanderShip',
    'addCommanderShip',
    'delCommanderShip',
    'setCommanderShipTransfer',
  }),
  loadouts('Ship loadouts', {'setCommanderShipLoadout'}),
  storedModules('Stored modules', {'setCommanderStorageModules'}),
  cargo('Cargo', {'setCommanderInventoryCargo'}),
  materials('Materials', {'setCommanderInventoryMaterials'}),
  shipLocker('Ship locker', {
    'resetCommanderInventory',
    'setCommanderInventory',
  }),
  suits('Suit loadouts', {
    'setCommanderSuitLoadout',
    'updateCommanderSuitLoadout',
    'delCommanderSuitLoadout',
  }),
  permits('Permits', {'addCommanderPermit'}),
  missions('Missions', {
    'addCommanderMission',
    'setCommanderMissionAbandoned',
    'setCommanderMissionCompleted',
    'setCommanderMissionFailed',
  }),
  communityGoals('Community goals', {'setCommanderCommunityGoalProgress'}),
  combat('Combat', {
    'addCommanderCombatDeath',
    'addCommanderCombatInterdicted',
    'addCommanderCombatInterdiction',
    'addCommanderCombatInterdictionEscape',
    'addCommanderCombatKill',
  }),
  friends('Friends', {'addCommanderFriend', 'delCommanderFriend'});

  const InaraTopic(this.label, this.events);

  /// The name in the preferences, for `tr()`.
  final String label;

  /// The names of the Inara events of this topic.
  final Set<String> events;

  /// What is off until the player switches it on: the combat log names the
  /// other commanders the player fought.
  static const Set<InaraTopic> offByDefault = {combat};

  /// The topic of the Inara event [name], `null` for one E.D.N.A. does not
  /// send.
  static InaraTopic? of(final String name) {
    for (final topic in values) {
      if (topic.events.contains(name)) return topic;
    }
    return null;
  }
}
