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
    event('Shutdown'),
  ];
}
