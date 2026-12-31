/// A journal which touches every part of the state of a commander, for the
/// tests which stop and go on anywhere in it.
List<Map<String, dynamic>> playerJournal([final String fid = 'F1']) {
  var second = 0;
  Map<String, dynamic> event(
    final String name, [
    final Map<String, dynamic> fields = const {},
  ]) => {
    'timestamp': DateTime.utc(
      2026,
      12,
      31,
      10,
    ).add(Duration(seconds: second++)).toIso8601String().replaceAll('.000', ''),
    'event': name,
    ...fields,
  };
  return [
    event('Fileheader', {'part': 1}),
    event('Commander', {'FID': fid, 'Name': 'Jameson'}),
    event('Materials', {
      'Raw': [
        {'Name': 'iron', 'Count': 20},
        {'Name': 'nickel', 'Name_Localised': 'Nickel', 'Count': 5},
      ],
      'Manufactured': <Object?>[],
      'Encoded': [
        {'Name': 'shielddensityreports', 'Count': 3},
      ],
    }),
    event('LoadGame', {
      'FID': fid,
      'Commander': 'Jameson',
      'Credits': 1000,
      'Loan': 0,
      'GameMode': 'Open',
      'Ship': 'Krait_MkII',
      'ShipID': 7,
      'ShipName': 'Nautilus',
      'ShipIdent': 'NA-01',
      'FuelLevel': 32.0,
      'FuelCapacity': 32.0,
    }),
    event('GameModeChange', {'GameMode': 'MainGame'}),
    event('Loadout', {
      'Ship': 'krait_mkii',
      'ShipID': 7,
      'ShipName': 'Nautilus',
      'ShipIdent': 'NA-01',
      'HullValue': 44000000,
      'ModulesValue': 90000000,
      'HullHealth': 0.9,
      'UnladenMass': 500.5,
      'CargoCapacity': 32,
      'MaxJumpRange': 30.5,
      'FuelCapacity': {'Main': 32.0, 'Reserve': 0.63},
      'Rebuy': 7000000,
      'Modules': [
        {
          'Slot': 'Armour',
          'Item': 'krait_mkii_armour_grade1',
          'On': true,
          'Priority': 1,
          'Health': 1.0,
        },
        {
          'Slot': 'FrameShiftDrive',
          'Item': 'int_hyperdrive_size5_class5',
          'On': true,
          'Priority': 0,
          'Health': 0.95,
          'Engineering': {
            'BlueprintName': 'FSD_LongRange',
            'Level': 5,
            'Quality': 1.0,
          },
        },
      ],
    }),
    event('Cargo', {
      'Vessel': 'Ship',
      'Count': 5,
      'Inventory': [
        {'Name': 'gold', 'Count': 4, 'Stolen': 1},
        {'Name': 'drones', 'Name_Localised': 'Limpet', 'Count': 1, 'Stolen': 0},
      ],
    }),
    event('Statistics', {
      'Bank_Account': {'Current_Wealth': 5000, 'Owned_Ship_Count': 3},
      'TG_ENCOUNTERS': {'TG_ENCOUNTER_TOTAL_LAST_SYSTEM': 'Lave'},
      'Exploration': {'Greatest_Distance_From_Start': 65.25},
    }),
    event('Rank', {'Combat': 3, 'Trade': 5}),
    event('Progress', {'Combat': 40, 'Trade': 0}),
    event('Reputation', {'Empire': 12.5, 'Federation': -3.0}),
    event('EngineerProgress', {
      'Engineers': [
        {
          'Engineer': 'Felicity Farseer',
          'EngineerID': 300100,
          'Progress': 'Unlocked',
          'Rank': 4,
          'RankProgress': 0,
        },
        {
          'Engineer': 'Elvira Martuuk',
          'EngineerID': 300160,
          'Progress': 'Known',
        },
      ],
    }),
    event('Powerplay', {
      'Power': 'Aisling Duval',
      'Rank': 2,
      'Merits': 1500,
      'TimePledged': 86400,
    }),
    event('SquadronStartup', {
      'SquadronID': 1,
      'SquadronName': 'Test Squadron',
      'CurrentRank': 2,
    }),
    event('Missions', {
      'Active': [
        {
          'MissionID': 5,
          'Name': 'Mission_Courier_name',
          'PassengerMission': false,
          'Expires': 86400,
        },
      ],
      'Failed': <Object?>[],
      'Complete': <Object?>[],
    }),
    event('ShipLocker', {
      'Items': [
        {'Name': 'largecapacitypowerregulator', 'Count': 2, 'OwnerID': 0},
      ],
      'Components': [
        {'Name': 'graphene', 'Name_Localised': 'Graphene', 'Count': 9},
      ],
      'Consumables': <Object?>[],
      'Data': <Object?>[],
    }),
    event('Location', {
      'StarSystem': 'Sol',
      'SystemAddress': 10477373803,
      'StarPos': [0.0, 0.0, 0.0],
      'Docked': true,
      'StationName': 'Abraham Lincoln',
      'MarketID': 128016896,
      'Body': 'Earth',
      'BodyID': 4,
      'ControllingPower': 'Jerome Archer',
      'Powers': ['Li Yong-Rui', 'Jerome Archer'],
      'PowerplayState': 'Fortified',
      'PowerplayStateControlProgress': 0.12,
      'PowerplayStateReinforcement': 1200,
      'PowerplayConflictProgress': [
        {'Power': 'Li Yong-Rui', 'ConflictProgress': 0.3},
      ],
      'SystemFaction': {'Name': 'Mother Gaia'},
      'Factions': [
        {
          'Name': 'Mother Gaia',
          'FactionState': 'Boom',
          'Government': 'Democracy',
          'Influence': 0.4,
          'MyReputation': 12.5,
          'ActiveStates': [
            {'State': 'Boom'},
            {'State': 'War'},
          ],
        },
        {'Name': 'Sol Workers', 'FactionState': 'None', 'Influence': 0.2},
      ],
      'Conflicts': [
        {
          'WarType': 'war',
          'Status': 'active',
          'Faction1': {'Name': 'Mother Gaia', 'Stake': 'Galileo', 'WonDays': 1},
          'Faction2': {'Name': 'Sol Workers', 'Stake': '', 'WonDays': 0},
        },
      ],
    }),
    event('BuySuit', {
      'Name': 'UtilitySuit_Class1',
      'Name_Localised': r'$UtilitySuit_Class1_Name;',
      'SuitID': 1700000000000001,
      'SuitMods': ['suit_nightvision', 'suit_quieterfootsteps'],
    }),
    event('SuitLoadout', {
      'SuitID': 1700000000000002,
      'SuitName': 'tacticalsuit_class3',
      'SuitMods': <Object?>[],
      'LoadoutID': 4293000003,
      'LoadoutName': 'Fight',
      'Modules': [
        {
          'SlotName': 'PrimaryWeapon1',
          'SuitModuleID': 1700000000000003,
          'ModuleName': 'wpn_m_sniper_plasma_charged',
          'ModuleName_Localised': 'Manticore Executioner',
          'Class': 2,
          'WeaponMods': ['weapon_scope'],
        },
      ],
    }),
    event('CrewHire', {
      'Name': 'Ada Byron',
      'CrewID': 257533440,
      'Faction': 'Mother Gaia',
      'CombatRank': 3,
    }),
    event('CrewAssign', {
      'Name': 'Ada Byron',
      'CrewID': 257533440,
      'Role': 'Active',
    }),
    event('MissionAccepted', {
      'MissionID': 6,
      'Name': 'Mission_Delivery',
      'LocalisedName': 'Deliver 12 units of Gold',
      'Faction': 'Mother Gaia',
      'DestinationSystem': 'Lave',
      'DestinationStation': 'Lave Station',
      'Commodity': r'$Gold_Name;',
      'Commodity_Localised': 'Gold',
      'Count': 12,
      'Reward': 50000,
      'Expiry': '2027-01-02T10:00:00Z',
      'Wing': true,
    }),
    event('StoredShips', {
      'StationName': 'Abraham Lincoln',
      'MarketID': 128016896,
      'StarSystem': 'Sol',
      'ShipsHere': [
        {'ShipID': 3, 'ShipType': 'python', 'Value': 60000000, 'Hot': false},
      ],
      'ShipsRemote': [
        {
          'ShipID': 4,
          'ShipType': 'adder',
          'StarSystem': 'Lave',
          'ShipMarketID': 5,
          'TransferPrice': 100,
          'TransferTime': 600,
          'Value': 80000,
          'Hot': true,
        },
      ],
    }),
    event('ShipyardTransfer', {
      'ShipType': 'adder',
      'ShipID': 4,
      'MarketID': 128016896,
      'TransferPrice': 100,
      'TransferTime': 600,
    }),
    event('ShipyardSell', {'SellShipID': 3, 'ShipPrice': 50000000}),
    event('StoredModules', {
      'StationName': 'Abraham Lincoln',
      'StarSystem': 'Sol',
      'Items': [
        {'Name': r'$int_shieldgenerator_name;', 'BuyPrice': 5, 'Hot': false},
      ],
    }),
    event('CarrierLocation', {
      'CarrierType': 'FleetCarrier',
      'CarrierID': 3700000000,
      'StarSystem': 'Lave',
      'SystemAddress': 7268024264097,
    }),
    event('Undocked', {'StationName': 'Abraham Lincoln'}),
    event('SupercruiseDestinationDrop', {
      'Type': r'$MULTIPLAYER_SCENARIO14_TITLE;',
      'Threat': 0,
    }),
    event('LaunchDrone', {'Type': 'Prospector'}),
    event('ProspectedAsteroid', {
      'Materials': [
        {'Name': 'Bauxite', 'Proportion': 12.5},
        {'Name': 'painite', 'Name_Localised': 'Painite', 'Proportion': 30.0},
      ],
      'MotherlodeMaterial': 'Alexandrite',
      'Content': r'$AsteroidMaterialContent_High;',
      'Remaining': 100.0,
    }),
    event('MiningRefined', {
      'Type': r'$painite_name;',
      'Type_Localised': 'Painite',
    }),
    event('MaterialCollected', {'Category': 'Raw', 'Name': 'iron', 'Count': 3}),
    event('HullDamage', {'Health': 0.7, 'PlayerPilot': true, 'Fighter': false}),
    event('RepairDrone', {'HullRepaired': 20.0}),
    event('JetConeBoost', {'BoostValue': 4.0}),
    event('CargoTransfer', {'Transfers': <Object?>[]}),
    event('FuelScoop', {'Scooped': 2.5, 'Total': 30.5}),
    event('RefuelAll', {'Cost': 150, 'Amount': 1.5}),
    event('Synthesis', {
      'Name': 'Repair Basic',
      'Materials': [
        {'Name': 'nickel', 'Count': 5},
      ],
    }),
    event('CollectItems', {
      'Name': 'healthpack',
      'Name_Localised': 'Medkit',
      'Type': 'Consumable',
      'OwnerID': 0,
      'Count': 1,
      'Stolen': false,
    }),
    // Says only that the file next to the journal changed.
    event('ShipLocker'),
    event('CargoDepot', {
      'MissionID': 6,
      'UpdateType': 'Deliver',
      'CargoType': 'Gold',
      'Count': 4,
      'ItemsCollected': 0,
      'ItemsDelivered': 4,
      'TotalItemsToDeliver': 12,
      'Progress': 0.0,
    }),
    event('MissionCompleted', {
      'MissionID': 5,
      'Name': 'Mission_Courier_name',
      'Reward': 100,
      'MaterialsReward': [
        {
          'Name': 'Iron',
          'Category': r'$MICRORESOURCE_CATEGORY_Raw;',
          'Count': 1,
        },
      ],
    }),
    event('PowerplayMerits', {
      'Power': 'Aisling Duval',
      'MeritsGained': 20,
      'TotalMerits': 1520,
    }),
    for (final id in [1, 2])
      event('Scan', {
        'ScanType': 'Detailed',
        'BodyName': 'Lave $id',
        'BodyID': id,
        'SystemAddress': 7268024264097,
        'PlanetClass': 'Water world',
        'MassEM': 1.0,
        'WasDiscovered': false,
        'WasMapped': false,
      }),
    event('SAAScanComplete', {
      'BodyName': 'Lave 2',
      'BodyID': 2,
      'SystemAddress': 7268024264097,
      'ProbesUsed': 5,
      'EfficiencyTarget': 6,
    }),
    event('SellExplorationData', {
      'Systems': ['Lave'],
      'TotalEarnings': 5000,
    }),
    event('Scan', {
      'ScanType': 'Detailed',
      'BodyName': 'Lave 3',
      'BodyID': 3,
      'SystemAddress': 7268024264097,
      'PlanetClass': 'Icy body',
      'MassEM': 0.1,
      'WasDiscovered': true,
    }),
    for (final type in ['Log', 'Analyse', 'Log', 'Sample'])
      event('ScanOrganic', {
        'ScanType': type,
        'Genus_Localised': 'Bacterium',
        'Species_Localised': 'Bacterium Aurasus',
        'SystemAddress': 7268024264097,
        'Body': 3,
      }),
    for (final (id, region) in [(7, 'Orion Spur'), (3, 'Core'), (7, 'Core')])
      event('CodexEntry', {
        'EntryID': id,
        'Name': r'$Codex_Ent_Stratum_07_M_Name;',
        'Name_Localised': 'Stratum Tectonicas - Green',
        'Region_Localised': region,
        'System': 'Lave',
        'SystemAddress': 7268024264097,
        'BodyID': 3,
        'Latitude': 1.5,
        'Longitude': -2.5,
      }),
    event('SellOrganicData', {
      'BioData': [
        {
          'Variant': r'$Codex_Ent_Stratum_07_M_Name;',
          'Value': 1000,
          'Bonus': 4000,
        },
      ],
    }),
    for (final (system, address, state) in [
      ('Lave', 7268024264097, 'Boom'),
      ('Sol', 10477373803, 'Boom'),
      ('Lave', 7268024264097, 'War'),
    ])
      event('FSDJump', {
        'StarSystem': system,
        'SystemAddress': address,
        'StarPos': [0.0, 0.0, 0.0],
        'SystemEconomy_Localised': 'Agriculture',
        'Population': 1000000,
        'Factions': [
          {
            'Name': 'Mother Gaia',
            'FactionState': state,
            'Influence': 0.4,
            'ActiveStates': [
              {'State': state},
            ],
          },
          {'Name': 'Lave Radio', 'FactionState': 'None', 'Influence': 0.1},
        ],
        'Conflicts': [
          {
            'WarType': 'war',
            'Status': 'active',
            'Faction1': {'Name': 'Mother Gaia', 'Stake': '', 'WonDays': 1},
            'Faction2': {'Name': 'Lave Radio', 'Stake': 'X', 'WonDays': 0},
          },
        ],
      }),
    event('Docked', {
      'StationName': 'Lave Station',
      'StationType': 'Coriolis',
      'StarSystem': 'Lave',
      'SystemAddress': 7268024264097,
      'MarketID': 5,
      'StationFaction': {'Name': 'Lave Radio'},
      'StationEconomy_Localised': 'Agriculture',
      'StationServices': ['dock', 'refuel'],
    }),
    event('Outfitting', {
      'MarketID': 5,
      'StationName': 'Lave Station',
      'StarSystem': 'Lave',
      'Items': [
        {'id': 1, 'Name': 'int_hyperdrive_size5_class5', 'BuyPrice': 1000},
      ],
    }),
    event('Shipyard', {
      'MarketID': 5,
      'StationName': 'Lave Station',
      'StarSystem': 'Lave',
      'PriceList': [
        {'id': 1, 'ShipType': 'anaconda', 'ShipPrice': 9000},
      ],
    }),
    event('ShipyardSwap', {
      'MarketID': 5,
      'ShipType': 'adder',
      'ShipID': 4,
      'StoreOldShip': 'Krait_MkII',
      'StoreShipID': 7,
    }),
    event('Loadout', {
      'Ship': 'adder',
      'ShipID': 4,
      'Modules': [
        {'Slot': 'Armour', 'Item': 'adder_armour_grade1', 'On': true},
      ],
    }),
    event('Market', {
      'MarketID': 5,
      'StationName': 'Lave Station',
      'StarSystem': 'Lave',
      'Items': [
        {
          'Name': r'$gold_name;',
          'Name_Localised': 'Gold',
          'Category_Localised': 'Metals',
          'BuyPrice': 0,
          'SellPrice': 10000,
          'MeanPrice': 9500,
          'Stock': 0,
          'Demand': 50,
        },
      ],
    }),
    event('CommunityGoal', {
      'CurrentGoals': [
        for (final id in [726, 727])
          {
            'CGID': id,
            'Title': 'Trade $id',
            'SystemName': 'Lave',
            'Expiry': '2099-01-03T16:00:00Z',
            'IsComplete': false,
            'CurrentTotal': 10062,
            'PlayerContribution': 562,
            'PlayerInTopRank': true,
            'TierReached': 'Tier 3',
            'TopTier': {'Name': 'Tier 8', 'Bonus': ''},
          },
      ],
    }),
    event('CommunityGoalReward', {'CGID': 726, 'Reward': 5}),
    event('Bounty', {
      'Rewards': [
        {'Faction': 'Alpha', 'Reward': 1000},
        {'Faction': 'Beta', 'Reward': 500},
      ],
    }),
    event('FactionKillBond', {'AwardingFaction': 'Gamma', 'Reward': 3000}),
    event('CommitCrime', {
      'CrimeType': 'assault',
      'Victim': 'Bob',
      'Jurisdictions': [
        {'Name': 'Police', 'Type': 'Faction', 'Fine': 400, 'Confirmed': true},
        {
          'Name': 'Aisling Duval',
          'Type': 'Power',
          'Bounty': 900,
          'Confirmed': false,
        },
      ],
    }),
    event('CommitCrime', {
      'CrimeType': 'murder',
      'Faction': 'Police',
      'Bounty': 5000,
    }),
    event('RedeemVoucher', {
      'Type': 'bounty',
      'Factions': [
        {'Faction': 'Alpha', 'Amount': 750},
      ],
      'BrokerPercentage': 25.0,
    }),
    event('MarketSell', {
      'MarketID': 5,
      'Type': 'gold',
      'Type_Localised': 'Gold',
      'Count': 4,
      'TotalSale': 40000,
      'AvgPricePaid': 9000,
    }),
    event('ColonisationConstructionDepot', {
      'MarketID': 6,
      'ConstructionProgress': 0.5,
      'ResourcesRequired': [
        {
          'Name': r'$steel_name;',
          'RequiredAmount': 100,
          'ProvidedAmount': 0,
          'Payment': 500,
        },
        {
          'Name': r'$titanium_name;',
          'RequiredAmount': 100,
          'ProvidedAmount': 0,
          'Payment': 600,
        },
      ],
    }),
    event('ColonisationContribution', {
      'MarketID': 6,
      'Contributions': [
        {'Name': r'$Steel_name;', 'Amount': 3},
        {'Name': r'$Titanium_name;', 'Amount': 2},
      ],
    }),
    // An operation, and the way back from it.
    for (final (mode, credits) in [
      ('Operation', 100000),
      ('MainGame', 600000),
    ]) ...[
      event('Commander', {'FID': fid, 'Name': 'Jameson'}),
      event('LoadGame', {
        'FID': fid,
        'Commander': 'Jameson',
        'Credits': credits,
        'GameMode': 'Group',
        'Group': 'Friends',
      }),
      event('GameModeChange', {'GameMode': mode}),
      event('Missions', {
        'Active': [
          {'MissionID': 9, 'Name': 'Found Adrift', 'Expires': 0},
        ],
        'Failed': <Object?>[],
        'Complete': <Object?>[],
      }),
    ],
    event('Shutdown'),
  ];
}
