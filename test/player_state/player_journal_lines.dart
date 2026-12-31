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
    event('Undocked', {'StationName': 'Abraham Lincoln'}),
    event('MaterialCollected', {'Category': 'Raw', 'Name': 'iron', 'Count': 3}),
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
