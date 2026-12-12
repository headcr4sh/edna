import 'dart:async';
import 'dart:convert';

import 'package:edna/commander/commander.dart';
import 'package:edna/commander/statistics.dart';
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _e(final String event, [final Map<String, dynamic>? f]) =>
    {'timestamp': '2026-02-12T09:39:20Z', 'event': event, ...?f};

/// The start of a session, as the game writes it.
final startup = <Map<String, dynamic>>[
  _e('Commander', {'FID': 'F1861072', 'Name': 'Jameson'}),
  _e('LoadGame', {
    'FID': 'F1861072',
    'Commander': 'Jameson',
    'Horizons': true,
    'Odyssey': true,
    'Ship': 'CobraMkIII',
    'Ship_Localised': 'Cobra Mk III',
    'ShipID': 29,
    'ShipName': 'Lucky',
    'ShipIdent': 'HE-17C',
    'FuelLevel': 12.5,
    'FuelCapacity': 16.0,
    'GameMode': 'Group',
    'Group': 'Mobius',
    'Credits': 1000000,
    'Loan': 0,
  }),
  _e('Rank', {
    'Combat': 3,
    'Trade': 7,
    'Explore': 8,
    'Soldier': 1,
    'Exobiologist': 1,
    'Empire': 4,
    'Federation': 7,
    'CQC': 0,
  }),
  _e('Progress', {
    'Combat': 54,
    'Trade': 5,
    'Explore': 8,
    'Soldier': 43,
    'Exobiologist': 81,
    'Empire': 9,
    'Federation': 87,
    'CQC': 44,
  }),
  _e('Reputation', {
    'Empire': 75.0,
    'Federation': 96.5,
    'Independent': 0.0,
    'Alliance': -40.0,
  }),
  _e('EngineerProgress', {
    'Engineers': [
      {
        'Engineer': 'Hera Tani',
        'EngineerID': 300090,
        'Progress': 'Unlocked',
        'RankProgress': 0,
        'Rank': 5,
      },
      {
        'Engineer': 'Felicity Farseer',
        'EngineerID': 300100,
        'Progress': 'Unlocked',
        'RankProgress': 40,
        'Rank': 3,
      },
      {
        'Engineer': 'Tiana Fortune',
        'EngineerID': 300270,
        'Progress': 'Invited',
      },
      {'Engineer': 'Hero Ferrari', 'EngineerID': 400003, 'Progress': 'Known'},
    ],
  }),
  _e('SquadronStartup', {
    'SquadronName': 'Mobius Guard',
    'SquadronID': 42,
    'CurrentRank': 2,
    'CurrentRankName': 'Officer',
  }),
  _e('Powerplay', {
    'Power': 'Aisling Duval',
    'Rank': 3,
    'Merits': 120,
    'TimePledged': 90061,
  }),
  _e('Statistics', {
    'Bank_Account': {'Current_Wealth': 52000000, 'Spent_On_Ships': 1000},
    'Exploration': {'Time_Played': 90061, 'Total_Hyperspace_Distance': 1234.4},
  }),
];

CommanderTracker _fold(final Iterable<Map<String, dynamic>> events) {
  final tracker = CommanderTracker();
  for (final e in events) {
    tracker.apply(e);
  }
  return tracker;
}

class _Source extends PlayerJournalEventRecordSource {
  final controller = StreamController<PlayerJournalEventRecord>();

  @override
  Stream<PlayerJournalEventRecord> stream() => controller.stream;
}

void main() {
  test('nothing is known before the journal tells', () {
    final tracker = CommanderTracker();
    expect(tracker.commander, isNull);
    expect(tracker.apply(_e('Music', {'MusicTrack': 'x'})), isFalse);
    expect(tracker.commander, isNull);
  });

  test('the start of a session tells who the commander is', () {
    final cmdr = _fold(startup).commander!;
    expect(cmdr.name, 'Jameson');
    expect(cmdr.fid, 'F1861072');
    expect((cmdr.gameMode, cmdr.group), ('Group', 'Mobius'));
    expect((cmdr.credits, cmdr.loan, cmdr.wealth), (1000000, 0, 52000000));
    final ship = cmdr.ship!;
    expect(ship.displayType, 'Cobra Mk III');
    expect((ship.name, ship.ident), ('Lucky', 'HE-17C'));
    expect((ship.fuelLevel, ship.fuelCapacity), (12.5, 16.0));

    final ranks = cmdr.ranks;
    expect(ranks, hasLength(8));
    expect(ranks[RankKind.combat]!.name, 'Competent');
    expect(ranks[RankKind.combat]!.progress, 54);
    expect(ranks[RankKind.trade]!.name, 'Tycoon');
    expect(ranks[RankKind.exploration]!.name, 'Elite');
    expect(ranks[RankKind.mercenary]!.name, 'Mostly Defenceless');
    expect(ranks[RankKind.exobiologist]!.name, 'Mostly Directionless');
    expect(ranks[RankKind.exobiologist]!.progress, 81);
    expect(ranks[RankKind.empire]!.name, 'Squire');
    expect(ranks[RankKind.federation]!.name, 'Ensign');
    expect(ranks[RankKind.cqc]!.name, 'Helpless');

    expect(cmdr.reputation[Superpower.federation], 96.5);
    expect(
      ReputationLevel.of(cmdr.reputation[Superpower.federation]!),
      ReputationLevel.allied,
    );
    expect(
      ReputationLevel.of(cmdr.reputation[Superpower.alliance]!),
      ReputationLevel.unfriendly,
    );
    expect(ReputationLevel.of(0), ReputationLevel.neutral);
    expect(ReputationLevel.of(75), ReputationLevel.friendly);
    expect(ReputationLevel.of(-95), ReputationLevel.hostile);
    expect(ReputationLevel.of(10), ReputationLevel.cordial);

    final pledge = cmdr.powerplay!;
    expect(
      (pledge.power, pledge.rank, pledge.merits),
      ('Aisling Duval', 3, 120),
    );
    expect(pledge.timePledged, const Duration(seconds: 90061));

    final squadron = cmdr.squadron!;
    expect(
      (squadron.name, squadron.id, squadron.rank, squadron.rankName),
      ('Mobius Guard', 42, 2, 'Officer'),
    );

    expect(cmdr.engineers, hasLength(4));
    expect(cmdr.unlockedEngineers, 2);
    expect(cmdr.invitedEngineers, 1);
  });

  test('Odyssey on foot names the suit, not the ship', () {
    final tracker = _fold(startup);
    tracker.apply(
      _e('LoadGame', {
        'FID': 'F1861072',
        'Commander': 'Jameson',
        'Ship': 'TacticalSuit_Class3',
        'Ship_Localised': r'$TacticalSuit_Class1_Name;',
        'GameMode': 'Open',
        'Credits': 2000000,
      }),
    );
    final cmdr = tracker.commander!;
    expect(cmdr.ship!.type, 'CobraMkIII');
    expect(cmdr.credits, 2000000);
    expect((cmdr.gameMode, cmdr.group), ('Open', null));
  });

  test('promotions raise the rank and start its progress anew', () {
    final tracker = _fold(startup);
    expect(tracker.apply(_e('Promotion', {'Combat': 4})), isTrue);
    expect(tracker.apply(_e('Promotion', {'Soldier': 3})), isTrue);
    expect(tracker.apply(_e('Promotion', {'Federation': 8})), isTrue);
    final ranks = tracker.commander!.ranks;
    expect(ranks[RankKind.combat]!.name, 'Expert');
    expect(ranks[RankKind.combat]!.progress, 0);
    expect(ranks[RankKind.mercenary]!.name, 'Soldier');
    expect(ranks[RankKind.federation]!.name, 'Lieutenant');
    // The others stay.
    expect(ranks[RankKind.trade]!.progress, 5);
  });

  test('Powerplay, squadron and engineers follow their events', () {
    final tracker = _fold(startup)
      ..apply(_e('PowerplayRank', {'Power': 'Aisling Duval', 'Rank': 4}))
      ..apply(
        _e('PowerplayMerits', {
          'Power': 'Aisling Duval',
          'MeritsGained': 30,
          'TotalMerits': 150,
        }),
      )
      ..apply(
        _e('SquadronPromotion', {
          'SquadronName': 'Mobius Guard',
          'OldRank': 2,
          'NewRank': 3,
        }),
      )
      ..apply(
        _e('EngineerProgress', {
          'Engineer': 'Tiana Fortune',
          'EngineerID': 300270,
          'Progress': 'Unlocked',
        }),
      )
      ..apply(
        _e('EngineerProgress', {
          'Engineer': 'Tiana Fortune',
          'EngineerID': 300270,
          'Rank': 1,
          'RankProgress': 0,
        }),
      );
    var cmdr = tracker.commander!;
    expect((cmdr.powerplay!.rank, cmdr.powerplay!.merits), (4, 150));
    expect((cmdr.squadron!.name, cmdr.squadron!.rank), ('Mobius Guard', 3));
    final tiana = cmdr.engineers.firstWhere((e) => e.name == 'Tiana Fortune');
    expect((tiana.stage, tiana.rank), (EngineerStage.unlocked, 1));
    expect(cmdr.unlockedEngineers, 3);

    tracker
      ..apply(_e('LeftSquadron', {'SquadronName': 'Mobius Guard'}))
      ..apply(_e('PowerplayLeave', {'Power': 'Aisling Duval'}));
    cmdr = tracker.commander!;
    expect(cmdr.squadron, isNull);
    expect(cmdr.powerplay, isNull);

    tracker
      ..apply(_e('JoinedSquadron', {'SquadronName': 'New Dawn'}))
      ..apply(_e('PowerplayJoin', {'Power': 'Edmund Mahon'}));
    cmdr = tracker.commander!;
    expect((cmdr.squadron!.name, cmdr.squadron!.rank), ('New Dawn', 0));
    expect(cmdr.powerplay!.power, 'Edmund Mahon');
  });

  test('credits follow what is bought and earned', () {
    final tracker = _fold(startup)
      ..apply(_e('MarketBuy', {'Type': 'gold', 'Count': 2, 'TotalCost': 20000}))
      ..apply(_e('MarketSell', {'Type': 'gold', 'TotalSale': 25000}))
      ..apply(_e('RefuelAll', {'Cost': 100, 'Amount': 3.5}))
      ..apply(_e('ModuleBuy', {'BuyPrice': 5000, 'SellPrice': 1000}))
      ..apply(_e('MissionCompleted', {'Reward': 50000}))
      ..apply(
        _e('SellOrganicData', {
          'BioData': [
            {'Value': 1000, 'Bonus': 4000},
          ],
        }),
      );
    final cmdr = tracker.commander!;
    expect(cmdr.credits, 1000000 - 20000 + 25000 - 100 - 4000 + 50000 + 5000);
    expect(cmdr.ship!.fuelLevel, 16.0);
    tracker.apply(_e('CarrierBankTransfer', {'PlayerBalance': 7}));
    expect(tracker.commander!.credits, 7);
  });

  test('another commander starts afresh', () {
    final tracker = _fold(startup)
      ..apply(_e('Commander', {'FID': 'F2', 'Name': 'Other'}));
    final cmdr = tracker.commander!;
    expect(cmdr.name, 'Other');
    expect(cmdr.ranks, isEmpty);
    expect(cmdr.credits, isNull);
  });

  test('the commander survives a JSON round trip', () {
    final cmdr = _fold(startup).commander!;
    final json = jsonDecode(jsonEncode(cmdr.toJson()));
    final back = Commander.tryFromJson(json)!;
    expect(jsonEncode(back.toJson()), jsonEncode(cmdr.toJson()));
    expect(back.ranks[RankKind.combat]!.name, 'Competent');
    expect(back.powerplay!.timePledged, const Duration(seconds: 90061));
    expect(Commander.tryFromJson('nonsense'), isNull);
  });

  test('the commander travels to clients in the game state', () async {
    final session = SessionStorage()..clear();
    addTearDown(session.clear);
    final source = _Source();
    session.listenTo(source);
    for (final e in startup) {
      source.controller.add(PlayerJournalEventRecord.fromJson(e));
    }
    // The last event the source caught up on: then the session is known.
    source.controller.add(
      PlayerJournalEventRecord.fromJson(_e('Promotion', {'Trade': 8}))
        ..endsReplay = true,
    );
    await pumpEventQueue();
    final cmdr = session.cmdr!;
    expect(cmdr.ranks[RankKind.trade]!.name, 'Elite');

    final state = GameStateMessage.tryDecode(
      GameStateMessage(
        loading: false,
        running: true,
        status: PlayerJournal().status,
        journal: {for (final r in session.stateRecords) r.event: r.rawJson},
        cmdr: cmdr.toJson(),
      ).encode(),
    )!;
    await source.controller.close();

    session.applyServerState(state);
    expect(session.cmdr!.name, 'Jameson');
    expect(session.cmdr!.ranks[RankKind.trade]!.name, 'Elite');
    expect(session.cmdr!.squadron!.name, 'Mobius Guard');
    expect(jsonEncode(session.cmdr!.toJson()), jsonEncode(cmdr.toJson()));
  });

  group('statistics', () {
    test('read as credits, durations and distances', () {
      expect(formatStatistic('Current_Wealth', 52000000), '52,000,000 CR');
      expect(formatStatistic('Time_Played', 90061), '1d 1h 1m');
      expect(formatStatistic('Total_Hyperspace_Distance', 1234.4), '1,234 ly');
      expect(formatStatistic('CQC_KD', 1.5), '1.50');
      expect(formatStatistic('Unheard_Of', 12345), '12,345');
      expect(statisticLabel('Spent_On_Ships'), 'Spent on ships');
      expect(statisticLabel('Unheard_Of'), 'Unheard Of');
    });

    test('nested values are left out', () {
      final stats = statisticsOf({
        'Systems_Visited': 3,
        'Nested': {'a': 1},
      });
      expect(stats.map((s) => s.key), ['Systems_Visited']);
    });
  });
}
