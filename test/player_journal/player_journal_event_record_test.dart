import 'dart:io' show File;

import 'package:edna/player_journal/player_journal.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

/// The records of the sample log with one line per dedicated event, in order.
List<PlayerJournalEventRecord> _samples() {
  final file = File(
    path.join(
      'test',
      'player_journal',
      'testdata',
      'events',
      'Dedicated',
      'Journal.2024-11-01T120000.01.log',
    ),
  );
  return [
    for (final line in file.readAsLinesSync())
      if (line.trim().isNotEmpty) PlayerJournalEventRecord.fromString(line),
  ];
}

/// The [index]th sample record of type [T] (counted from 0).
T _sample<T extends PlayerJournalEventRecord>([final int index = 0]) =>
    _samples().whereType<T>().elementAt(index);

void main() {
  group('PlayerJournalEventRecord', () {
    test('.fromString(<<Fileheader>>)', () {
      final eventRecord =
          PlayerJournalEventRecord.fromString(
                r'{ "timestamp":"2021-04-30T09:01:00Z", "event":"Fileheader", "part":1, "language":"English\\UK", "gameversion":"Fleet Carriers Update - Patch 11", "build":"r254828/r0 " }',
              )
              as PlayerJournalFileheaderEventRecord;
      expect(eventRecord.event, PlayerJournalFileheaderEventRecord.type);
      expect(eventRecord.part, 1);
      expect(eventRecord.language, 'English\\UK');
      expect(eventRecord.gameVersion, 'Fleet Carriers Update - Patch 11');
      expect(eventRecord.build, 'r254828/r0');
    });

    test('EngineerCraft and Synthesis read materials of both formats', () {
      final craft =
          PlayerJournalEventRecord.fromString(
                '{"timestamp":"2024-11-01T12:00:00Z", "event":"EngineerCraft", '
                '"Slot":"PowerDistributor", "Module":"int_powerdistributor_size7_class5", '
                '"Ingredients":[{"Name":"hybridcapacitors", "Name_Localised":"Hybrid Capacitors", "Count":1}, '
                '{"Name":"industrialfirmware", "Count":2}], '
                '"Engineer":"The Dweller", "EngineerID":300180, '
                '"BlueprintName":"PowerDistributor_HighFrequency", "Level":1}',
              )
              as PlayerJournalEngineerCraftEventRecord;
      expect(craft.ingredients, {
        'hybridcapacitors': 1,
        'industrialfirmware': 2,
      });
      expect(craft.level, 1);

      final old =
          PlayerJournalEventRecord.fromString(
                '{"timestamp":"2017-03-12T15:07:39Z", "event":"EngineerCraft", '
                '"Engineer":"Felicity Farseer", "Blueprint":"Weapon_Efficient", '
                '"Level":5, "Ingredients":{"emissiondata":1, "cadmium":2}}',
              )
              as PlayerJournalEngineerCraftEventRecord;
      expect(old.ingredients, {'emissiondata': 1, 'cadmium': 2});

      final synthesis =
          PlayerJournalEventRecord.fromString(
                '{"timestamp":"2024-11-01T12:00:00Z", "event":"Synthesis", '
                '"Name":"FSD Basic", "Materials":[{"Name":"vanadium", "Count":1}, '
                '{"Name":"germanium", "Count":1}]}',
              )
              as PlayerJournalSynthesisEventRecord;
      expect(synthesis.materials, {'vanadium': 1, 'germanium': 1});
    });

    test('every sample line gets its dedicated record', () {
      final samples = _samples();
      final generic = samples.where(
        (r) =>
            r is PlayerJournalGenericEventRecord ||
            r is PlayerJournalUnknownEventRecord,
      );
      expect(generic.map((r) => r.event), isEmpty);
      for (final record in samples) {
        expect(record.isKnown, isTrue, reason: record.event);
        expect(record.rawJson['event'], record.event);
      }
    });

    test('LoadGame', () {
      final r = _sample<PlayerJournalLoadGameEventRecord>();
      expect(r.timestamp, DateTime.utc(2024, 11, 1, 12, 0, 5));
      expect(r.commander, 'Jameson');
      expect(r.fid, 'F1234567');
      expect(r.odyssey, isTrue);
      expect(r.ship, 'Krait_MkII');
      expect(r.shipLocalised, 'Krait Mk II');
      expect(r.shipId, 12);
      expect(r.fuelCapacity, 32.0);
      expect(r.gameMode, 'Group');
      expect(r.group, 'Mobius');
      expect(r.credits, 123456789);
      expect(r.loan, 0);
      expect(r.gameVersion, '4.0.0.1904');
      expect(r.eventCategory, JournalEventCategory.startup);
    });

    test('Rank and Progress read the Odyssey ranks', () {
      final rank = _sample<PlayerJournalRankEventRecord>();
      expect(rank.combat, 5);
      expect(rank.soldier, 1);
      expect(rank.exobiologist, 3);
      final progress = _sample<PlayerJournalProgressEventRecord>();
      expect(progress.trade, 100);
      expect(progress.exobiologist, 64);
    });

    test('Rank without Odyssey ranks still parses', () {
      final rank =
          PlayerJournalEventRecord.fromString(
                '{ "timestamp":"2021-04-30T09:05:42Z", "event":"Rank", "Combat":2, "Trade":7, "Explore":7, "Empire":0, "Federation":7, "CQC":0 }',
              )
              as PlayerJournalRankEventRecord;
      expect(rank.trade, 7);
      expect(rank.soldier, isNull);
    });

    test('Reputation, Powerplay, SquadronStartup, Promotion', () {
      final reputation = _sample<PlayerJournalReputationEventRecord>();
      expect(reputation.federation, -12.5);
      expect(reputation.alliance, 100.0);
      final powerplay = _sample<PlayerJournalPowerplayEventRecord>();
      expect(powerplay.power, 'Edmund Mahon');
      expect(powerplay.merits, 12345);
      expect(powerplay.votes, isNull);
      final squadron = _sample<PlayerJournalSquadronStartupEventRecord>();
      expect(squadron.squadronName, 'THE DARK WHEEL');
      expect(squadron.currentRank, 3);
      final promotion = _sample<PlayerJournalPromotionEventRecord>();
      expect(promotion.exobiologist, 4);
      expect(promotion.combat, isNull);
      expect(promotion.promoted, ('Exobiologist', 4));
    });

    test('Missions', () {
      final r = _sample<PlayerJournalMissionsEventRecord>();
      expect(r.active.single.missionId, 101);
      expect(r.active.single.name, 'Mission_Courier_name');
      expect(r.active.single.expires, 86400);
      expect(r.failed, isEmpty);
      expect(r.complete.single.missionId, 99);
    });

    test('Loadout', () {
      final r = _sample<PlayerJournalLoadoutEventRecord>();
      expect(r.ship, 'krait_mkii');
      expect(r.hullHealth, 0.95);
      expect(r.cargoCapacity, 64);
      expect(r.mainFuelCapacity, 32.0);
      expect(r.rebuy, 6100000);
      expect(r.modules, hasLength(2));
      expect(r.modules.first.slot, 'MainEngines');
      expect(r.modules.first.engineering?['Level'], 5);
      expect(r.modules.last.item, 'hpt_pulselaser_gimbal_large');
      expect(r.modules.last.engineering, isNull);
    });

    test('Materials, with localised names falling back to the raw name', () {
      final r = _sample<PlayerJournalMaterialsEventRecord>();
      expect(r.raw.map((m) => m.name), ['carbon', 'nickel']);
      expect(r.raw.first.nameLocalised, 'carbon');
      expect(r.manufactured.single.nameLocalised, 'Shield Emitters');
      expect(r.encoded.single.count, 20);
    });

    test('ShipyardSwap', () {
      final r = _sample<PlayerJournalShipyardSwapEventRecord>();
      expect(r.shipType, 'federation_corvette');
      expect(r.shipTypeLocalised, 'Federal Corvette');
      expect(r.storeOldShip, 'Krait_MkII');
      expect(r.storeShipId, 12);
      expect(r.sellOldShip, isNull);
    });

    test('Mission events', () {
      final courier = _sample<PlayerJournalMissionAcceptedEventRecord>();
      expect(courier.missionId, 102);
      expect(courier.title, 'Courier job');
      expect(courier.expiry, DateTime.utc(2024, 11, 2, 12, 2));
      expect(courier.destinationStation, 'Abraham Lincoln');
      expect(courier.reward, 250000);
      expect(courier.wing, isFalse);

      final delivery = _sample<PlayerJournalMissionAcceptedEventRecord>(1);
      // No `LocalisedName`: the title falls back to the internal name.
      expect(delivery.title, 'Mission_Delivery');
      expect(delivery.commodity, r'$Gold_Name;');
      expect(delivery.commodityLocalised, r'$Gold_Name;');
      expect(delivery.count, 20);

      final completed = _sample<PlayerJournalMissionCompletedEventRecord>();
      expect(completed.missionId, 102);
      expect(completed.reward, 250000);
      expect(completed.materialsReward.single.nameLocalised, 'Niobium');
      expect(completed.factionEffects, isEmpty);

      final failed = _sample<PlayerJournalMissionFailedEventRecord>();
      expect(failed.fine, 50000);
      expect(failed.title, 'Deliver gold');

      final abandoned = _sample<PlayerJournalMissionAbandonedEventRecord>();
      expect(abandoned.missionId, 104);
      expect(abandoned.fine, isNull);
      expect(abandoned.title, 'Mission_Massacre_name');
    });

    test('Bounty, for ships and for skimmers', () {
      final ship = _sample<PlayerJournalBountyEventRecord>();
      expect(ship.targetLocalised, 'Anaconda');
      expect(ship.victimFactionLocalised, 'Pirates');
      expect(ship.rewards.map((r) => r.reward), [120000, 30000]);
      expect(ship.amount, 150000);
      final skimmer = _sample<PlayerJournalBountyEventRecord>(1);
      expect(skimmer.rewards, isEmpty);
      expect(skimmer.targetLocalised, 'Skimmer');
      expect(skimmer.amount, 5000);
      expect(skimmer.eventCategory, JournalEventCategory.combat);
    });

    test('CommitCrime', () {
      final r = _sample<PlayerJournalCommitCrimeEventRecord>();
      expect(r.crimeType, 'assault');
      expect(r.victimLocalised, 'Jameson Jr');
      expect(r.bounty, 400);
      expect(r.fine, isNull);
    });

    test('NavRoute reads the route of the line or of the companion file', () {
      final r = _sample<PlayerJournalNavRouteEventRecord>();
      expect(r.route.map((e) => e.starSystem), ['Sol', 'Alpha Centauri']);
      expect(r.route.last.starPos, [3.03125, -0.09375, 3.15625]);
      expect(r.route.last.starClass, 'G');

      final empty =
          PlayerJournalEventRecord.fromString(
                '{ "timestamp":"2024-11-01T12:06:00Z", "event":"NavRoute" }',
              )
              as PlayerJournalNavRouteEventRecord;
      expect(empty.route, isEmpty);
      empty.companion = {
        'timestamp': '2024-11-01T12:06:00Z',
        'event': 'NavRoute',
        'Route': [
          {'StarSystem': 'Sol', 'SystemAddress': 10477373803},
        ],
      };
      expect(empty.route.single.systemAddress, 10477373803);
      expect(empty.rawJson.containsKey('Route'), isFalse);
    });

    test('MarketBuy and MarketSell', () {
      final buy = _sample<PlayerJournalMarketBuyEventRecord>();
      expect(buy.commodity, 'gold');
      expect(buy.commodityLocalised, 'Gold');
      expect(buy.totalCost, 940000);
      final sell = _sample<PlayerJournalMarketSellEventRecord>();
      expect(sell.commodityLocalised, 'tritium');
      expect(sell.avgPricePaid, 45000);
      expect(sell.stolenGoods, isFalse);
      expect(sell.illegalGoods, isNull);
    });

    test('MaterialCollected', () {
      final r = _sample<PlayerJournalMaterialCollectedEventRecord>();
      expect(r.category, 'Manufactured');
      expect(r.nameLocalised, 'Shield Emitters');
      expect(r.count, 3);
    });

    test('travel events', () {
      final target = _sample<PlayerJournalFSDTargetEventRecord>();
      expect(target.name, 'Alpha Centauri');
      expect(target.remainingJumpsInRoute, 1);
      final jump = _sample<PlayerJournalStartJumpEventRecord>();
      expect(jump.jumpType, 'Hyperspace');
      expect(jump.starClass, 'G');
      final entry = _sample<PlayerJournalSupercruiseEntryEventRecord>();
      expect(entry.systemAddress, 1458376315610);
      final exit = _sample<PlayerJournalSupercruiseExitEventRecord>();
      expect(exit.body, 'Alpha Centauri A 1');
      expect(exit.bodyType, 'Planet');
      final approach = _sample<PlayerJournalApproachBodyEventRecord>();
      expect(approach.bodyId, 4);
      final touchdown = _sample<PlayerJournalTouchdownEventRecord>();
      expect(touchdown.latitude, -12.345678);
      expect(
        touchdown.nearestDestinationLocalised,
        'Surface signal: Geological (3)',
      );
      final liftoff = _sample<PlayerJournalLiftoffEventRecord>();
      expect(liftoff.nearestDestinationLocalised, 'Hutton Orbital');
      expect(liftoff.onPlanet, isTrue);
      expect(liftoff.eventCategory, JournalEventCategory.travel);
    });

    test('combat events', () {
      final interdicted = _sample<PlayerJournalInterdictedEventRecord>();
      expect(interdicted.submitted, isFalse);
      expect(interdicted.interdictorLocalised, 'Kurt Wolff');
      expect(interdicted.combatRank, 6);
      final shield = _sample<PlayerJournalShieldStateEventRecord>();
      expect(shield.shieldsUp, isFalse);
      final hull = _sample<PlayerJournalHullDamageEventRecord>();
      expect(hull.health, 0.795);
      expect(hull.playerPilot, isTrue);
      final died = _sample<PlayerJournalDiedEventRecord>();
      expect(died.killerNameLocalised, 'Kurt Wolff');
      expect(died.killers, isEmpty);
      final diedToWing = _sample<PlayerJournalDiedEventRecord>(1);
      expect(diedToWing.killerName, isNull);
      expect(diedToWing.killers.map((k) => k.name), [
        'Cmdr Hunter',
        'Cmdr Gunner',
      ]);
      final resurrect = _sample<PlayerJournalResurrectEventRecord>();
      expect(resurrect.option, 'rebuy');
      expect(resurrect.cost, 6100000);
    });

    test('ship services', () {
      final scoop = _sample<PlayerJournalFuelScoopEventRecord>();
      expect(scoop.scooped, 5.0);
      expect(scoop.total, 27.5);
      final refuel = _sample<PlayerJournalRefuelAllEventRecord>();
      expect(refuel.cost, 356);
      expect(refuel.amount, 7.115);
      final repairItems = _sample<PlayerJournalRepairEventRecord>();
      expect(repairItems.items, hasLength(2));
      expect(repairItems.item, isNull);
      final repairItem = _sample<PlayerJournalRepairEventRecord>(1);
      expect(repairItem.itemLocalised, 'Thrusters');
      expect(repairItem.cost, 800);
    });

    test('Scan reads material percentages in both journal formats', () {
      PlayerJournalScanEventRecord scan([Object? materials]) =>
          PlayerJournalEventRecord.fromJson({
                'timestamp': '2026-12-14T09:22:23Z',
                'event': 'Scan',
                'BodyName': 'Test 1',
                'Materials': ?materials,
              })
              as PlayerJournalScanEventRecord;
      const entries = [
        {'Name': 'iron', 'Percent': 21.164713},
        {'Name': 'nickel', 'Percent': 17},
      ];
      const percentages = {'iron': 21.164713, 'nickel': 17};
      final current = scan(entries);
      expect(current.materials, percentages);
      expect(current.rawJson['Materials'], same(entries));
      expect(scan(percentages).materials, percentages);
      expect(scan().materials, isNull);
      expect(scan([]).materials, isEmpty);
      expect(
        scan([
          null,
          {'Name': 'iron'},
          entries.last,
        ]).materials,
        {'nickel': 17},
      );
    });

    test('oddly typed fields read as null instead of failing', () {
      final r =
          PlayerJournalEventRecord.fromString(
                '{ "timestamp":"2024-11-01T12:00:00Z", "event":"MarketBuy", "Type":42, "Count":"many", "BuyPrice":47000.0 }',
              )
              as PlayerJournalMarketBuyEventRecord;
      expect(r.commodity, isNull);
      expect(r.count, isNull);
      expect(r.buyPrice, 47000);
    });
  });

  group('generic records', () {
    test('a catalogued event without a class of its own', () {
      final r = PlayerJournalEventRecord.fromString(
        r'{ "timestamp":"2024-11-01T12:00:00Z", "event":"FSSSignalDiscovered", "SystemAddress":10477373803, "SignalName":"$MULTIPLAYER_SCENARIO42_TITLE;", "SignalName_Localised":"Nav Beacon", "SignalType":"NavBeacon", "IsStation":false, "USSThreat":2.0, "Distance":12.5 }',
      );
      expect(r, isA<PlayerJournalGenericEventRecord>());
      final generic = r as PlayerJournalGenericEventRecord;
      expect(generic.definition.name, 'FSSSignalDiscovered');
      expect(generic.eventCategory, JournalEventCategory.exploration);
      expect(r.isKnown, isTrue);
      expect(r.integer('SystemAddress'), 10477373803);
      expect(r.localised('SignalName'), 'Nav Beacon');
      expect(r.localised('SignalType'), 'NavBeacon');
      expect(r.string('SignalType'), 'NavBeacon');
      expect(r.boolean('IsStation'), isFalse);
      expect(r.integer('USSThreat'), 2);
      expect(r.decimal('Distance'), 12.5);
      expect(r.integer('Distance'), isNull);
      expect(r.string('Missing'), isNull);
      expect(r.list('SystemAddress'), isNull);
    });

    test('a dedicated event that cannot be built falls back to generic', () {
      // `Commander` requires a name.
      final r = PlayerJournalEventRecord.fromString(
        '{ "timestamp":"2024-11-01T12:00:00Z", "event":"Commander", "FID":"F1" }',
      );
      expect(r, isA<PlayerJournalGenericEventRecord>());
      expect(r.isKnown, isTrue);
      expect(r.string('FID'), 'F1');
    });
  });

  group('unknown events', () {
    late List<String> reports;
    late void Function(String) originalReport;

    setUp(() {
      reports = [];
      originalReport = PlayerJournalEventRecord.reportProblem;
      PlayerJournalEventRecord.reportProblem = reports.add;
      PlayerJournalEventRecord.resetReports();
    });

    tearDown(() {
      PlayerJournalEventRecord.reportProblem = originalReport;
      PlayerJournalEventRecord.resetReports();
    });

    test('parse, are flagged as unknown and are reported once per name', () {
      PlayerJournalEventRecord parse(
        final String event,
      ) => PlayerJournalEventRecord.fromString(
        '{ "timestamp":"2030-01-01T00:00:00Z", "event":"$event", "Foo_Localised":"Bar", "Foo":"$event" }',
      );
      final first = parse('BrandNewEvent');
      final second = parse('BrandNewEvent');
      final other = parse('AnotherNewEvent');
      for (final r in [first, second, other]) {
        expect(r, isA<PlayerJournalUnknownEventRecord>());
        expect(r.isKnown, isFalse);
        expect(r.definition, isNull);
        expect(r.eventCategory, isNull);
        expect(r.localised('Foo'), 'Bar');
      }
      expect(first.event, 'BrandNewEvent');
      expect(first.timestamp, DateTime.utc(2030));
      expect(reports, hasLength(2));
      expect(reports.first, contains('BrandNewEvent'));
      expect(reports.last, contains('AnotherNewEvent'));
    });

    test('a line without timestamp or event still parses', () {
      final r = PlayerJournalEventRecord.fromString('{ "Foo":1 }');
      expect(r, isA<PlayerJournalUnknownEventRecord>());
      expect(r.event, 'Unknown');
      expect(r.integer('Foo'), 1);
    });
  });

  group('malformed lines', () {
    test('tryParse returns null instead of throwing', () {
      expect(PlayerJournalEventRecord.tryParse(''), isNull);
      expect(PlayerJournalEventRecord.tryParse('   '), isNull);
      expect(
        PlayerJournalEventRecord.tryParse(
          '{ "timestamp":"2023-01-01T00:00:01Z", ]',
        ),
        isNull,
      );
      expect(
        PlayerJournalEventRecord.tryParse('{ "timestamp":"2023-01-01T00:'),
        isNull,
      );
      expect(PlayerJournalEventRecord.tryParse('[1, 2]'), isNull);
      expect(
        PlayerJournalEventRecord.tryParse(
          '{ "timestamp":"2023-01-01T00:00:01Z", "event":"Shutdown" }',
        ),
        isA<PlayerJournalShutdownEventRecord>(),
      );
    });

    test('fromString throws a FormatException', () {
      expect(
        () => PlayerJournalEventRecord.fromString('[1]'),
        throwsFormatException,
      );
      expect(
        () => PlayerJournalEventRecord.fromString('{ "a": '),
        throwsFormatException,
      );
    });

    test('malformed lines of a journal are no records', () {
      final lines = File(
        path.join(
          'test',
          'player_journal',
          'testdata',
          'broken',
          'Journal.2023-01-01T000000.01.log',
        ),
      ).readAsLinesSync();
      final records = [
        for (final line in [
          ...lines,
          '{ "timestamp":"2023-01-01T00:00:02Z", "event":"Shutdown" }',
        ])
          ?PlayerJournalEventRecord.tryParse(line),
      ];
      expect(records.map((r) => r.event), ['Fileheader', 'Shutdown']);
    });
  });
}
