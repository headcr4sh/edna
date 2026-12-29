import './companion_file.dart' show CompanionFile;

/// The areas of the game journal events belong to.
///
/// They follow the chapters of Frontier's Player Journal documentation and the
/// regions of EDDI's `JournalMonitor`, so that an event can be looked up in
/// either. [colonisation] has no chapter of its own in the documentation, it
/// came with update 4.1 (Trailblazers).
enum JournalEventCategory {
  startup,
  travel,
  combat,
  exploration,
  trade,
  stationServices,
  powerplay,
  squadrons,
  fleetCarriers,

  /// What came with Odyssey and mostly happens on foot: suits, weapons,
  /// micro resources, taxis and drop ships.
  odyssey,
  colonisation,
  other,
}

/// What is known about one journal event, see [journalEventCatalogue].
class JournalEventDefinition {
  /// The name in the `event` field, e.g. `FSDJump`.
  final String name;

  final JournalEventCategory category;

  /// Whether current game versions no longer write this event. It is still
  /// recognised, because old journals are replayed (e.g. for statistics).
  final bool legacy;

  /// The companion file the game rewrites right before it writes this event,
  /// `null` for most events. The event itself then carries little or nothing,
  /// the data is in the file, see `CompanionFiles`.
  final CompanionFile? companionFile;

  const JournalEventDefinition(
    this.name,
    this.category, {
    this.legacy = false,
    this.companionFile,
  });

  @override
  String toString() => '$name (${category.name})';
}

/// Every journal event E.D.N.A. knows about.
///
/// Sources: the events EDDI's `JournalMonitor` handles or deliberately ignores
/// (branch `develop`), which covers the game up to the 4.x updates
/// (Powerplay 2.0, colonisation), plus the events of Frontier's Player Journal
/// documentation (as published on elite-journal.readthedocs.io) that EDDI
/// leaves out - mostly ones the game no longer writes, marked [legacy].
///
/// An event which is not listed here still parses, as an unknown record, so a
/// new game update does not break anything; see `PlayerJournalEventRecord`.
const List<JournalEventDefinition> journalEventCatalogue = [
  // startup: 16 events.
  JournalEventDefinition(
    'Cargo',
    JournalEventCategory.startup,
    companionFile: CompanionFile.cargo,
  ),
  JournalEventDefinition('ClearSavedGame', JournalEventCategory.startup),
  JournalEventDefinition('Commander', JournalEventCategory.startup),
  JournalEventDefinition('Fileheader', JournalEventCategory.startup),
  JournalEventDefinition('LoadGame', JournalEventCategory.startup),
  JournalEventDefinition('Loadout', JournalEventCategory.startup),
  JournalEventDefinition('Materials', JournalEventCategory.startup),
  JournalEventDefinition('Missions', JournalEventCategory.startup),
  JournalEventDefinition('NewCommander', JournalEventCategory.startup),
  JournalEventDefinition('Passengers', JournalEventCategory.startup),
  JournalEventDefinition('Powerplay', JournalEventCategory.startup),
  JournalEventDefinition('Progress', JournalEventCategory.startup),
  JournalEventDefinition('Rank', JournalEventCategory.startup),
  JournalEventDefinition('Reputation', JournalEventCategory.startup),
  JournalEventDefinition('SquadronStartup', JournalEventCategory.startup),
  JournalEventDefinition('Statistics', JournalEventCategory.startup),
  // travel: 19 events.
  JournalEventDefinition('ApproachBody', JournalEventCategory.travel),
  JournalEventDefinition('Docked', JournalEventCategory.travel),
  JournalEventDefinition('DockingCancelled', JournalEventCategory.travel),
  JournalEventDefinition('DockingDenied', JournalEventCategory.travel),
  JournalEventDefinition('DockingGranted', JournalEventCategory.travel),
  JournalEventDefinition('DockingRequested', JournalEventCategory.travel),
  JournalEventDefinition('DockingTimeout', JournalEventCategory.travel),
  JournalEventDefinition('FSDJump', JournalEventCategory.travel),
  JournalEventDefinition('FSDTarget', JournalEventCategory.travel),
  JournalEventDefinition('LeaveBody', JournalEventCategory.travel),
  JournalEventDefinition('Liftoff', JournalEventCategory.travel),
  JournalEventDefinition('Location', JournalEventCategory.travel),
  JournalEventDefinition(
    'NavRoute',
    JournalEventCategory.travel,
    companionFile: CompanionFile.navRoute,
  ),
  JournalEventDefinition('NavRouteClear', JournalEventCategory.travel),
  JournalEventDefinition('StartJump', JournalEventCategory.travel),
  JournalEventDefinition('SupercruiseEntry', JournalEventCategory.travel),
  JournalEventDefinition('SupercruiseExit', JournalEventCategory.travel),
  JournalEventDefinition('Touchdown', JournalEventCategory.travel),
  JournalEventDefinition('Undocked', JournalEventCategory.travel),
  // combat: 16 events.
  JournalEventDefinition('Bounty', JournalEventCategory.combat),
  JournalEventDefinition('CapShipBond', JournalEventCategory.combat),
  JournalEventDefinition('Died', JournalEventCategory.combat),
  JournalEventDefinition('EscapeInterdiction', JournalEventCategory.combat),
  JournalEventDefinition('FactionKillBond', JournalEventCategory.combat),
  JournalEventDefinition('FighterDestroyed', JournalEventCategory.combat),
  JournalEventDefinition('HeatDamage', JournalEventCategory.combat),
  JournalEventDefinition('HeatWarning', JournalEventCategory.combat),
  JournalEventDefinition('HullDamage', JournalEventCategory.combat),
  JournalEventDefinition('Interdicted', JournalEventCategory.combat),
  JournalEventDefinition('Interdiction', JournalEventCategory.combat),
  JournalEventDefinition('PVPKill', JournalEventCategory.combat),
  JournalEventDefinition('ShieldState', JournalEventCategory.combat),
  JournalEventDefinition('ShipTargeted', JournalEventCategory.combat),
  JournalEventDefinition('SRVDestroyed', JournalEventCategory.combat),
  JournalEventDefinition('UnderAttack', JournalEventCategory.combat),
  // exploration: 20 events.
  JournalEventDefinition(
    'BuyExplorationData',
    JournalEventCategory.exploration,
  ),
  JournalEventDefinition('CodexEntry', JournalEventCategory.exploration),
  JournalEventDefinition(
    'DiscoveryScan',
    JournalEventCategory.exploration,
    legacy: true,
  ),
  JournalEventDefinition('FSSAllBodiesFound', JournalEventCategory.exploration),
  JournalEventDefinition('FSSBodySignals', JournalEventCategory.exploration),
  JournalEventDefinition('FSSDiscoveryScan', JournalEventCategory.exploration),
  JournalEventDefinition(
    'FSSSignalDiscovered',
    JournalEventCategory.exploration,
  ),
  JournalEventDefinition('MaterialCollected', JournalEventCategory.exploration),
  JournalEventDefinition('MaterialDiscarded', JournalEventCategory.exploration),
  JournalEventDefinition(
    'MaterialDiscovered',
    JournalEventCategory.exploration,
  ),
  JournalEventDefinition(
    'MultiSellExplorationData',
    JournalEventCategory.exploration,
  ),
  JournalEventDefinition('NavBeaconScan', JournalEventCategory.exploration),
  JournalEventDefinition('SAAScanComplete', JournalEventCategory.exploration),
  JournalEventDefinition('SAASignalsFound', JournalEventCategory.exploration),
  JournalEventDefinition('Scan', JournalEventCategory.exploration),
  JournalEventDefinition('ScanBaryCentre', JournalEventCategory.exploration),
  JournalEventDefinition('ScanOrganic', JournalEventCategory.exploration),
  JournalEventDefinition('Screenshot', JournalEventCategory.exploration),
  JournalEventDefinition(
    'SellExplorationData',
    JournalEventCategory.exploration,
  ),
  JournalEventDefinition('SellOrganicData', JournalEventCategory.exploration),
  // trade: 7 events.
  JournalEventDefinition('AsteroidCracked', JournalEventCategory.trade),
  JournalEventDefinition('BuyTradeData', JournalEventCategory.trade),
  JournalEventDefinition('CollectCargo', JournalEventCategory.trade),
  JournalEventDefinition('EjectCargo', JournalEventCategory.trade),
  JournalEventDefinition('MarketBuy', JournalEventCategory.trade),
  JournalEventDefinition('MarketSell', JournalEventCategory.trade),
  JournalEventDefinition('MiningRefined', JournalEventCategory.trade),
  // stationServices: 62 events.
  JournalEventDefinition('BuyAmmo', JournalEventCategory.stationServices),
  JournalEventDefinition('BuyDrones', JournalEventCategory.stationServices),
  JournalEventDefinition('CargoDepot', JournalEventCategory.stationServices),
  JournalEventDefinition('ClearImpound', JournalEventCategory.stationServices),
  JournalEventDefinition('CommunityGoal', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'CommunityGoalDiscard',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'CommunityGoalJoin',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'CommunityGoalReward',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('CrewAssign', JournalEventCategory.stationServices),
  JournalEventDefinition('CrewFire', JournalEventCategory.stationServices),
  JournalEventDefinition('CrewHire', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'EngineerApply',
    JournalEventCategory.stationServices,
    legacy: true,
  ),
  JournalEventDefinition(
    'EngineerContribution',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('EngineerCraft', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'EngineerLegacyConvert',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'EngineerProgress',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'FetchRemoteModule',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'Market',
    JournalEventCategory.stationServices,
    companionFile: CompanionFile.market,
  ),
  JournalEventDefinition('MarketID', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'MassModuleStore',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('MaterialTrade', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'MissionAbandoned',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'MissionAccepted',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'MissionCompleted',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('MissionFailed', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'MissionRedirected',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('ModuleBuy', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'ModuleBuyAndStore',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'ModuleRetrieve',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('ModuleSell', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'ModuleSellRemote',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('ModuleStore', JournalEventCategory.stationServices),
  JournalEventDefinition('ModuleSwap', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'Outfitting',
    JournalEventCategory.stationServices,
    companionFile: CompanionFile.outfitting,
  ),
  JournalEventDefinition('PayBounties', JournalEventCategory.stationServices),
  // Game 4.5: fines and bounties paid at a Record Cleaner.
  JournalEventDefinition(
    'CrimeBountyPayoff',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('PayFines', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'PayLegacyFines',
    JournalEventCategory.stationServices,
    legacy: true,
  ),
  JournalEventDefinition('RedeemVoucher', JournalEventCategory.stationServices),
  JournalEventDefinition('RefuelAll', JournalEventCategory.stationServices),
  JournalEventDefinition('RefuelPartial', JournalEventCategory.stationServices),
  JournalEventDefinition('Repair', JournalEventCategory.stationServices),
  JournalEventDefinition('RepairAll', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'RestockVehicle',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('Resupply', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'ScientificResearch',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'SearchAndRescue',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('SellDrones', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'SellShipOnRebuy',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition(
    'SetUserShipName',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('ShipRedeemed', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'Shipyard',
    JournalEventCategory.stationServices,
    companionFile: CompanionFile.shipyard,
  ),
  JournalEventDefinition(
    'ShipyardBankDeposit',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('ShipyardBuy', JournalEventCategory.stationServices),
  JournalEventDefinition('ShipyardNew', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'ShipyardRedeem',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('ShipyardSell', JournalEventCategory.stationServices),
  JournalEventDefinition('ShipyardSwap', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'ShipyardTransfer',
    JournalEventCategory.stationServices,
  ),
  JournalEventDefinition('StoredModules', JournalEventCategory.stationServices),
  JournalEventDefinition('StoredShips', JournalEventCategory.stationServices),
  JournalEventDefinition(
    'TechnologyBroker',
    JournalEventCategory.stationServices,
  ),
  // powerplay: 14 events.
  JournalEventDefinition(
    'DeliverPowerMicroResources',
    JournalEventCategory.powerplay,
  ),
  JournalEventDefinition('HoloscreenHacked', JournalEventCategory.powerplay),
  JournalEventDefinition('PowerplayCollect', JournalEventCategory.powerplay),
  JournalEventDefinition(
    'PowerplayDefect',
    JournalEventCategory.powerplay,
    legacy: true,
  ),
  JournalEventDefinition('PowerplayDeliver', JournalEventCategory.powerplay),
  JournalEventDefinition(
    'PowerplayFastTrack',
    JournalEventCategory.powerplay,
    legacy: true,
  ),
  JournalEventDefinition('PowerplayJoin', JournalEventCategory.powerplay),
  JournalEventDefinition('PowerplayLeave', JournalEventCategory.powerplay),
  JournalEventDefinition('PowerplayMerits', JournalEventCategory.powerplay),
  JournalEventDefinition('PowerplayRank', JournalEventCategory.powerplay),
  JournalEventDefinition(
    'PowerplaySalary',
    JournalEventCategory.powerplay,
    legacy: true,
  ),
  JournalEventDefinition(
    'PowerplayVote',
    JournalEventCategory.powerplay,
    legacy: true,
  ),
  JournalEventDefinition('PowerplayVoucher', JournalEventCategory.powerplay),
  JournalEventDefinition(
    'RequestPowerMicroResources',
    JournalEventCategory.powerplay,
  ),
  // squadrons: 14 events.
  JournalEventDefinition('AppliedToSquadron', JournalEventCategory.squadrons),
  JournalEventDefinition(
    'CancelledSquadronApplication',
    JournalEventCategory.squadrons,
  ),
  JournalEventDefinition('DisbandedSquadron', JournalEventCategory.squadrons),
  JournalEventDefinition('InvitedToSquadron', JournalEventCategory.squadrons),
  JournalEventDefinition('JoinedSquadron', JournalEventCategory.squadrons),
  JournalEventDefinition('KickedFromSquadron', JournalEventCategory.squadrons),
  JournalEventDefinition('LeftSquadron', JournalEventCategory.squadrons),
  JournalEventDefinition(
    'SharedBookmarkToSquadron',
    JournalEventCategory.squadrons,
  ),
  JournalEventDefinition(
    'SquadronApplicationApproved',
    JournalEventCategory.squadrons,
  ),
  JournalEventDefinition(
    'SquadronApplicationRejected',
    JournalEventCategory.squadrons,
  ),
  JournalEventDefinition('SquadronCreated', JournalEventCategory.squadrons),
  JournalEventDefinition('SquadronDemotion', JournalEventCategory.squadrons),
  JournalEventDefinition('SquadronPromotion', JournalEventCategory.squadrons),
  JournalEventDefinition(
    'WonATrophyForSquadron',
    JournalEventCategory.squadrons,
  ),
  // fleetCarriers: 17 events.
  JournalEventDefinition(
    'CarrierBankTransfer',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition('CarrierBuy', JournalEventCategory.fleetCarriers),
  JournalEventDefinition(
    'CarrierCancelDecommission',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition(
    'CarrierCrewServices',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition(
    'CarrierDecommission',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition(
    'CarrierDepositFuel',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition(
    'CarrierDockingPermission',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition('CarrierFinance', JournalEventCategory.fleetCarriers),
  JournalEventDefinition('CarrierJump', JournalEventCategory.fleetCarriers),
  JournalEventDefinition(
    'CarrierJumpCancelled',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition(
    'CarrierJumpRequest',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition('CarrierLocation', JournalEventCategory.fleetCarriers),
  JournalEventDefinition(
    'CarrierModulePack',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition(
    'CarrierNameChange',
    JournalEventCategory.fleetCarriers,
  ),
  JournalEventDefinition('CarrierShipPack', JournalEventCategory.fleetCarriers),
  JournalEventDefinition('CarrierStats', JournalEventCategory.fleetCarriers),
  JournalEventDefinition(
    'CarrierTradeOrder',
    JournalEventCategory.fleetCarriers,
  ),
  // odyssey: 33 events.
  JournalEventDefinition(
    'Backpack',
    JournalEventCategory.odyssey,
    companionFile: CompanionFile.backpack,
  ),
  JournalEventDefinition('BackpackChange', JournalEventCategory.odyssey),
  JournalEventDefinition(
    'BackpackMaterials',
    JournalEventCategory.odyssey,
    legacy: true,
  ),
  JournalEventDefinition('BookDropship', JournalEventCategory.odyssey),
  JournalEventDefinition('BookTaxi', JournalEventCategory.odyssey),
  JournalEventDefinition('BuyMicroResources', JournalEventCategory.odyssey),
  JournalEventDefinition('BuySuit', JournalEventCategory.odyssey),
  JournalEventDefinition('BuyWeapon', JournalEventCategory.odyssey),
  JournalEventDefinition('CancelDropship', JournalEventCategory.odyssey),
  JournalEventDefinition('CancelTaxi', JournalEventCategory.odyssey),
  JournalEventDefinition('CollectItems', JournalEventCategory.odyssey),
  JournalEventDefinition('CreateSuitLoadout', JournalEventCategory.odyssey),
  JournalEventDefinition('DeleteSuitLoadout', JournalEventCategory.odyssey),
  JournalEventDefinition('Disembark', JournalEventCategory.odyssey),
  JournalEventDefinition('DropItems', JournalEventCategory.odyssey),
  JournalEventDefinition('DropshipDeploy', JournalEventCategory.odyssey),
  JournalEventDefinition('Embark', JournalEventCategory.odyssey),
  JournalEventDefinition(
    'FCMaterials',
    JournalEventCategory.odyssey,
    companionFile: CompanionFile.fcMaterials,
  ),
  JournalEventDefinition('LoadoutEquipModule', JournalEventCategory.odyssey),
  JournalEventDefinition('LoadoutRemoveModule', JournalEventCategory.odyssey),
  JournalEventDefinition('RenameSuitLoadout', JournalEventCategory.odyssey),
  JournalEventDefinition('SellMicroResources', JournalEventCategory.odyssey),
  JournalEventDefinition('SellSuit', JournalEventCategory.odyssey),
  JournalEventDefinition('SellWeapon', JournalEventCategory.odyssey),
  JournalEventDefinition(
    'ShipLocker',
    JournalEventCategory.odyssey,
    companionFile: CompanionFile.shipLocker,
  ),
  JournalEventDefinition(
    'ShipLockerMaterials',
    JournalEventCategory.odyssey,
    legacy: true,
  ),
  JournalEventDefinition('SuitLoadout', JournalEventCategory.odyssey),
  JournalEventDefinition('SwitchSuitLoadout', JournalEventCategory.odyssey),
  JournalEventDefinition('TradeMicroResources', JournalEventCategory.odyssey),
  JournalEventDefinition(
    'TransferMicroResources',
    JournalEventCategory.odyssey,
  ),
  JournalEventDefinition('UpgradeSuit', JournalEventCategory.odyssey),
  JournalEventDefinition('UpgradeWeapon', JournalEventCategory.odyssey),
  JournalEventDefinition('UseConsumable', JournalEventCategory.odyssey),
  // colonisation: 6 events.
  JournalEventDefinition(
    'ColonisationBeaconDeployed',
    JournalEventCategory.colonisation,
  ),
  JournalEventDefinition(
    'ColonisationConstructionDepot',
    JournalEventCategory.colonisation,
  ),
  JournalEventDefinition(
    'ColonisationContribution',
    JournalEventCategory.colonisation,
  ),
  JournalEventDefinition(
    'ColonisationSystemClaim',
    JournalEventCategory.colonisation,
  ),
  JournalEventDefinition(
    'ColonisationSystemClaimRelease',
    JournalEventCategory.colonisation,
  ),
  JournalEventDefinition(
    'CompleteConstruction',
    JournalEventCategory.colonisation,
  ),
  // other: 57 events.
  JournalEventDefinition('AfmuRepairs', JournalEventCategory.other),
  JournalEventDefinition('ApproachSettlement', JournalEventCategory.other),
  JournalEventDefinition('CargoTransfer', JournalEventCategory.other),
  JournalEventDefinition('ChangeCrewRole', JournalEventCategory.other),
  JournalEventDefinition('CockpitBreached', JournalEventCategory.other),
  JournalEventDefinition('CommitCrime', JournalEventCategory.other),
  JournalEventDefinition('Continued', JournalEventCategory.other),
  JournalEventDefinition('CrewLaunchFighter', JournalEventCategory.other),
  JournalEventDefinition('CrewMemberJoins', JournalEventCategory.other),
  JournalEventDefinition('CrewMemberQuits', JournalEventCategory.other),
  JournalEventDefinition('CrewMemberRoleChange', JournalEventCategory.other),
  // Game 4.5: the authorities learnt of crimes; no journal manual yet.
  JournalEventDefinition('CrimeConfirm', JournalEventCategory.other),
  JournalEventDefinition('CrimeVictim', JournalEventCategory.other),
  JournalEventDefinition('DatalinkScan', JournalEventCategory.other),
  JournalEventDefinition('DatalinkVoucher', JournalEventCategory.other),
  JournalEventDefinition('DataScanned', JournalEventCategory.other),
  JournalEventDefinition('DockFighter', JournalEventCategory.other),
  JournalEventDefinition('DockSRV', JournalEventCategory.other),
  JournalEventDefinition('EndCrewSession', JournalEventCategory.other),
  JournalEventDefinition('FighterRebuilt', JournalEventCategory.other),
  JournalEventDefinition('Friends', JournalEventCategory.other),
  JournalEventDefinition('FuelScoop', JournalEventCategory.other),
  JournalEventDefinition('GameModeChange', JournalEventCategory.other),
  JournalEventDefinition('JetConeBoost', JournalEventCategory.other),
  JournalEventDefinition('JetConeDamage', JournalEventCategory.other),
  JournalEventDefinition('JoinACrew', JournalEventCategory.other),
  JournalEventDefinition('KickCrewMember', JournalEventCategory.other),
  JournalEventDefinition('LaunchDrone', JournalEventCategory.other),
  JournalEventDefinition('LaunchFighter', JournalEventCategory.other),
  JournalEventDefinition('LaunchSRV', JournalEventCategory.other),
  JournalEventDefinition('LaunchVessel', JournalEventCategory.other),
  JournalEventDefinition(
    'ModuleInfo',
    JournalEventCategory.other,
    companionFile: CompanionFile.modulesInfo,
  ),
  JournalEventDefinition('Music', JournalEventCategory.other),
  JournalEventDefinition('NpcCrewPaidWage', JournalEventCategory.other),
  JournalEventDefinition('NpcCrewRank', JournalEventCategory.other),
  JournalEventDefinition('Promotion', JournalEventCategory.other),
  JournalEventDefinition('ProspectedAsteroid', JournalEventCategory.other),
  JournalEventDefinition('QuitACrew', JournalEventCategory.other),
  JournalEventDefinition('RebootRepair', JournalEventCategory.other),
  JournalEventDefinition('ReceiveText', JournalEventCategory.other),
  JournalEventDefinition('RepairDrone', JournalEventCategory.other),
  JournalEventDefinition('ReservoirReplenished', JournalEventCategory.other),
  JournalEventDefinition('Resurrect', JournalEventCategory.other),
  JournalEventDefinition('Scanned', JournalEventCategory.other),
  JournalEventDefinition('SelfDestruct', JournalEventCategory.other),
  JournalEventDefinition('SendText', JournalEventCategory.other),
  JournalEventDefinition('Shutdown', JournalEventCategory.other),
  JournalEventDefinition(
    'SupercruiseDestinationDrop',
    JournalEventCategory.other,
  ),
  // Game 4.5: gave up to the authorities; no journal manual yet.
  JournalEventDefinition('Surrender', JournalEventCategory.other),
  JournalEventDefinition('Synthesis', JournalEventCategory.other),
  JournalEventDefinition('SystemsShutdown', JournalEventCategory.other),
  JournalEventDefinition('USSDrop', JournalEventCategory.other),
  JournalEventDefinition('VehicleSwitch', JournalEventCategory.other),
  JournalEventDefinition('WingAdd', JournalEventCategory.other),
  JournalEventDefinition('WingInvite', JournalEventCategory.other),
  JournalEventDefinition('WingJoin', JournalEventCategory.other),
  JournalEventDefinition('WingLeave', JournalEventCategory.other),
];

/// [journalEventCatalogue] by event name.
final Map<String, JournalEventDefinition> journalEventsByName = {
  for (final definition in journalEventCatalogue) definition.name: definition,
};

/// The catalogue entry of the event called [name], `null` for an event
/// E.D.N.A. does not know.
JournalEventDefinition? journalEventDefinition(final String name) =>
    journalEventsByName[name];
