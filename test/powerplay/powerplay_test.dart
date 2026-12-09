import 'package:edna/powerplay/powerplay_tracker.dart';
import 'package:test/test.dart';

Map<String, dynamic> _e(
  final String event,
  final String at, [
  final Map<String, dynamic> fields = const {},
]) => {'timestamp': at, 'event': event, ...fields};

/// Shaped like the jumps of a 4.x journal.
Map<String, dynamic> _jump(final String at) => _e('FSDJump', at, {
  'StarSystem': 'Ross 23',
  'SystemAddress': 1,
  'ControllingPower': 'Jerome Archer',
  'Powers': ['Li Yong-Rui', 'Pranav Antal', 'Jerome Archer'],
  'PowerplayState': 'Fortified',
  'PowerplayStateControlProgress': 0.121538,
  'PowerplayStateReinforcement': 1200,
  'PowerplayStateUndermining': 300,
  'SystemFaction': {'Name': 'Ross 23 Incorporated'},
  'Factions': [
    {
      'Name': 'Ross 23 Free',
      'FactionState': 'None',
      'Government': 'Democracy',
      'Influence': 0.117117,
      'Allegiance': 'Independent',
      'Happiness': r'$Faction_HappinessBand2;',
      'Happiness_Localised': 'Happy',
      'MyReputation': 12.5,
    },
    {
      'Name': 'Ross 23 Incorporated',
      'FactionState': 'CivilWar',
      'Government': 'Corporate',
      'Influence': 0.41,
      'Allegiance': 'Federation',
      'ActiveStates': [
        {'State': 'CivilWar'},
      ],
      'PendingStates': [
        {'State': 'Boom', 'Trend': 0},
      ],
      'MyReputation': 0.0,
    },
  ],
  'Conflicts': [
    {
      'WarType': 'civilwar',
      'Status': 'active',
      'Faction1': {
        'Name': 'Ross 23 Incorporated',
        'Stake': 'Rashid Relay',
        'WonDays': 1,
      },
      'Faction2': {'Name': 'Ross 23 Defence Force', 'Stake': '', 'WonDays': 0},
    },
  ],
});

void main() {
  test('a jump tells the politics of the system', () {
    final t = PowerplayTracker();
    expect(t.apply(_jump('2026-02-12T10:00:00Z')), isTrue);
    final s = t.state.system!;
    expect(s.system, 'Ross 23');
    expect(s.controllingPower, 'Jerome Archer');
    expect(s.powers, hasLength(3));
    expect(s.powerplayState, 'Fortified');
    expect(s.controlProgress, closeTo(0.1215, 0.0001));
    expect((s.reinforcement, s.undermining), (1200, 300));
    expect(s.controllingFaction, 'Ross 23 Incorporated');
    // By influence; "None" is no state.
    expect(s.factions.first.name, 'Ross 23 Incorporated');
    expect(s.factions.first.active, ['CivilWar']);
    expect(s.factions.first.pending, ['Boom']);
    expect(s.factions.last.state, isNull);
    expect(s.factions.last.happiness, 'Happy');
    final c = s.conflicts.single;
    expect((c.type, c.status), ('civilwar', 'active'));
    expect(c.first.stake, 'Rashid Relay');
    expect(c.second.stake, isNull);
  });

  test('an unoccupied system tells how far each power got', () {
    final t = PowerplayTracker()
      ..apply(
        _e('FSDJump', '2026-02-12T10:00:00Z', {
          'StarSystem': 'Nowhere',
          'Powers': ['Aisling Duval', 'Edmund Mahon'],
          'PowerplayState': 'Unoccupied',
          'PowerplayConflictProgress': [
            {'Power': 'Aisling Duval', 'ConflictProgress': 0.42},
            {'Power': 'Edmund Mahon', 'ConflictProgress': 0.1},
          ],
        }),
      );
    final s = t.state.system!;
    expect(s.hasPowerplay, isTrue);
    expect(s.controllingPower, isNull);
    expect(s.conflictProgress, {'Aisling Duval': 0.42, 'Edmund Mahon': 0.1});
  });

  test('merits of the session add up; a new session starts at nothing', () {
    final t = PowerplayTracker()
      ..apply(_e('LoadGame', '2026-02-12T09:00:00Z'))
      ..apply(_jump('2026-02-12T09:10:00Z'));
    for (final m in [30, 12]) {
      t.apply(
        _e('PowerplayMerits', '2026-02-12T09:20:00Z', {
          'Power': 'Aisling Duval',
          'MeritsGained': m,
          'TotalMerits': 150,
        }),
      );
    }
    expect(t.state.sessionMerits, 42);
    expect(t.state.recent.map((g) => g.merits), [12, 30]);
    expect(t.state.recent.first.system, 'Ross 23');
    t.apply(_e('LoadGame', '2026-02-13T09:00:00Z'));
    expect(t.state.sessionMerits, 0);
    // Where the player is stays known.
    expect(t.state.system?.system, 'Ross 23');
  });

  test('the state survives the trip to clients', () {
    final t = PowerplayTracker()
      ..apply(_e('LoadGame', '2026-02-12T09:00:00Z'))
      ..apply(_jump('2026-02-12T09:10:00Z'))
      ..apply(
        _e('PowerplayMerits', '2026-02-12T09:20:00Z', {'MeritsGained': 5}),
      );
    final json = t.state.toJson();
    expect(PowerplayState.tryFromJson(json).toJson(), json);
  });

  test('events without what is needed change nothing', () {
    final t = PowerplayTracker();
    expect(t.apply(_e('FSDJump', '2026-02-12T09:10:00Z')), isFalse);
    expect(t.apply(_e('PowerplayMerits', '2026-02-12T09:10:00Z')), isFalse);
    expect(t.apply({'event': 'LoadGame'}), isFalse);
    expect(t.state.isEmpty, isTrue);
  });
}
