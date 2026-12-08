import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> problems;

  setUp(() {
    problems = [];
    PlayerJournalEventRecord.reportProblem = problems.add;
  });

  // Current journals write the factions of systems and stations as objects.
  const systemFaction = {'Name': 'Sol Workers', 'FactionState': 'Boom'};
  const stationFaction = {'Name': 'Mother Gaia', 'FactionState': 'None'};

  test('Docked with a faction object', () {
    final r = PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      'event': 'Docked',
      'StationName': 'Abraham Lincoln',
      'StarSystem': 'Sol',
      'MarketID': 128016640,
      'StationFaction': stationFaction,
      'LandingPads': {'Small': 4, 'Medium': 4, 'Large': 2},
      'DistFromStarLS': 506.3,
    });
    expect(problems, isEmpty);
    expect(r, isA<PlayerJournalDockedEventRecord>());
    final d = r as PlayerJournalDockedEventRecord;
    expect(d.stationname, 'Abraham Lincoln');
    expect(d.faction, 'Mother Gaia');
    expect(d.factionstate, 'None');
  });

  test('FSDJump and Location with faction objects', () {
    final jump = PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      'event': 'FSDJump',
      'StarSystem': 'Sol',
      'SystemAddress': 10477373803,
      'StarPos': [0.0, 0.0, 0.0],
      'SystemFaction': systemFaction,
      'JumpDist': 8.5,
      'Population': 22780919531,
    });
    final location = PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      'event': 'Location',
      'Docked': true,
      'StarSystem': 'Sol',
      'StationName': 'Abraham Lincoln',
      'StationFaction': stationFaction,
      'SystemFaction': systemFaction,
    });
    expect(problems, isEmpty);
    expect((jump as PlayerJournalFSDJumpEventRecord).faction, 'Sol Workers');
    expect(jump.factionstate, 'Boom');
    expect(jump.starsystem, 'Sol');
    final l = location as PlayerJournalLocationEventRecord;
    expect(l.stationfaction, 'Mother Gaia');
    expect(l.docked, isTrue);
  });

  test('old journals with faction names as strings still parse', () {
    final r = PlayerJournalEventRecord.fromJson({
      'timestamp': '2017-01-01T12:00:00Z',
      'event': 'Docked',
      'StationName': 'Abraham Lincoln',
      'Faction': 'Mother Gaia',
      'FactionState': 'Boom',
      'StationFaction': 'Mother Gaia',
    });
    expect(problems, isEmpty);
    final d = r as PlayerJournalDockedEventRecord;
    expect(d.faction, 'Mother Gaia');
    expect(d.factionstate, 'Boom');
  });
}
