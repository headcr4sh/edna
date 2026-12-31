import 'package:edna/player_state/state_table.dart';

/// A minor faction present in a system, as the jump into it told.
final class SystemFaction {
  const SystemFaction({
    required this.name,
    required this.influence,
    this.state,
    this.government,
    this.allegiance,
    this.happiness,
    this.myReputation,
    this.active = const [],
    this.pending = const [],
    this.recovering = const [],
  });

  final String name;

  /// From 0 to 1.
  final double influence;

  /// The main state, e.g. `Boom`; `null` for none.
  final String? state;
  final String? government;
  final String? allegiance;

  /// E.g. `Happy`.
  final String? happiness;

  /// The commander's standing with the faction, from -100 to 100.
  final double? myReputation;

  final List<String> active;
  final List<String> pending;
  final List<String> recovering;

  Map<String, Object?> toJson() => {
    'name': name,
    'influence': influence,
    'state': ?state,
    'government': ?government,
    'allegiance': ?allegiance,
    'happiness': ?happiness,
    'myReputation': ?myReputation,
    if (active.isNotEmpty) 'active': active,
    if (pending.isNotEmpty) 'pending': pending,
    if (recovering.isNotEmpty) 'recovering': recovering,
  };

  static List<String> _strings(final Object? v) => [
    if (v is List)
      for (final s in v)
        if (s is String) s,
  ];

  static SystemFaction? tryFromJson(final Object? j) {
    if (j is! Map || j['name'] is! String || j['influence'] is! num) {
      return null;
    }
    return SystemFaction(
      name: j['name'] as String,
      influence: (j['influence'] as num).toDouble(),
      state: j['state'] as String?,
      government: j['government'] as String?,
      allegiance: j['allegiance'] as String?,
      happiness: j['happiness'] as String?,
      myReputation: (j['myReputation'] as num?)?.toDouble(),
      active: _strings(j['active']),
      pending: _strings(j['pending']),
      recovering: _strings(j['recovering']),
    );
  }
}

/// One side of a [SystemConflict].
typedef ConflictSide = ({String name, String? stake, int wonDays});

/// A war, civil war or election between two factions of the system.
final class SystemConflict {
  const SystemConflict({
    required this.type,
    required this.status,
    required this.first,
    required this.second,
  });

  /// `war`, `civilwar` or `election`.
  final String type;

  /// `active`, `pending` or empty.
  final String status;
  final ConflictSide first;
  final ConflictSide second;

  Map<String, Object?> toJson() => {
    'type': type,
    'status': status,
    'first': _side(first),
    'second': _side(second),
  };

  static Map<String, Object?> _side(final ConflictSide s) => {
    'name': s.name,
    'stake': ?s.stake,
    'wonDays': s.wonDays,
  };

  static ConflictSide? _sideOf(final Object? j) =>
      j is Map && j['name'] is String
      ? (
          name: j['name'] as String,
          stake: j['stake'] is String && (j['stake'] as String).isNotEmpty
              ? j['stake'] as String
              : null,
          wonDays: j['wonDays'] is num ? (j['wonDays'] as num).toInt() : 0,
        )
      : null;

  static SystemConflict? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    final first = _sideOf(j['first']);
    final second = _sideOf(j['second']);
    if (first == null || second == null) return null;
    return SystemConflict(
      type: '${j['type'] ?? ''}',
      status: '${j['status'] ?? ''}',
      first: first,
      second: second,
    );
  }
}

/// Who holds a system: its Powerplay state and its minor factions, as the
/// last jump into it (`FSDJump`, `Location`, `CarrierJump`) told.
final class SystemPolitics {
  const SystemPolitics({
    required this.system,
    required this.at,
    this.controllingPower,
    this.powers = const [],
    this.powerplayState,
    this.controlProgress,
    this.reinforcement,
    this.undermining,
    this.conflictProgress = const {},
    this.controllingFaction,
    this.factions = const [],
    this.conflicts = const [],
  });

  final String system;
  final DateTime at;

  /// The power holding the system, `null` for none.
  final String? controllingPower;

  /// The powers present in the system.
  final List<String> powers;

  /// Powerplay 2.0: `Unoccupied`, `Exploited`, `Fortified`, `Stronghold`,
  /// or older states in older journals.
  final String? powerplayState;

  /// How far the system is on its way to the next state (or back): a
  /// fraction, which the game also writes below 0 and above 1.
  final double? controlProgress;

  /// The merits of the cycle for and against the controlling power.
  final int? reinforcement;
  final int? undermining;

  /// In a system nobody holds, how far each power is on the way to acquiring
  /// it, by power, as fractions.
  final Map<String, double> conflictProgress;

  final String? controllingFaction;

  /// By influence, highest first.
  final List<SystemFaction> factions;
  final List<SystemConflict> conflicts;

  bool get hasPowerplay =>
      controllingPower != null ||
      powers.isNotEmpty ||
      powerplayState != null ||
      conflictProgress.isNotEmpty;

  Map<String, Object?> toJson() => {
    'system': system,
    'at': at.toUtc().toIso8601String(),
    'controllingPower': ?controllingPower,
    if (powers.isNotEmpty) 'powers': powers,
    'powerplayState': ?powerplayState,
    'controlProgress': ?controlProgress,
    'reinforcement': ?reinforcement,
    'undermining': ?undermining,
    if (conflictProgress.isNotEmpty) 'conflictProgress': conflictProgress,
    'controllingFaction': ?controllingFaction,
    'factions': [for (final f in factions) f.toJson()],
    if (conflicts.isNotEmpty)
      'conflicts': [for (final c in conflicts) c.toJson()],
  };

  static SystemPolitics? tryFromJson(final Object? j) {
    if (j is! Map || j['system'] is! String) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    final powers = j['powers'];
    final progress = j['conflictProgress'];
    final factions = j['factions'];
    final conflicts = j['conflicts'];
    return SystemPolitics(
      system: j['system'] as String,
      at: at,
      controllingPower: j['controllingPower'] as String?,
      powers: [
        if (powers is List)
          for (final p in powers)
            if (p is String) p,
      ],
      powerplayState: j['powerplayState'] as String?,
      controlProgress: (j['controlProgress'] as num?)?.toDouble(),
      reinforcement: (j['reinforcement'] as num?)?.toInt(),
      undermining: (j['undermining'] as num?)?.toInt(),
      conflictProgress: {
        if (progress is Map)
          for (final e in progress.entries)
            if (e.value is num) '${e.key}': (e.value as num).toDouble(),
      },
      controllingFaction: j['controllingFaction'] as String?,
      factions: [
        if (factions is List)
          for (final f in factions) ?SystemFaction.tryFromJson(f),
      ],
      conflicts: [
        if (conflicts is List)
          for (final c in conflicts) ?SystemConflict.tryFromJson(c),
      ],
    );
  }
}

/// The merits the commander earned in this session of the game.
final class MeritsGain {
  const MeritsGain({required this.at, required this.merits, this.system});

  final DateTime at;
  final int merits;

  /// Where the player was when earning them.
  final String? system;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'merits': merits,
    'system': ?system,
  };

  static MeritsGain? tryFromJson(final Object? j) {
    if (j is! Map || j['merits'] is! num) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    return MeritsGain(
      at: at,
      merits: (j['merits'] as num).toInt(),
      system: j['system'] as String?,
    );
  }
}

/// What the Powerplay page shows: the politics of the current system and the
/// merits of the session. The pledge itself is part of the commander, see
/// `PowerplayPledge`.
final class PowerplayState {
  const PowerplayState({
    this.system,
    this.sessionStarted,
    this.sessionMerits = 0,
    this.recent = const [],
  });

  final SystemPolitics? system;

  /// When the session began (`LoadGame`).
  final DateTime? sessionStarted;

  /// Merits earned since [sessionStarted].
  final int sessionMerits;

  /// The latest gains, newest first, at most [PowerplayTracker.keep].
  final List<MeritsGain> recent;

  bool get isEmpty => system == null && sessionMerits == 0 && recent.isEmpty;

  Map<String, Object?> toJson() => {
    if (system != null) 'system': system!.toJson(),
    if (sessionStarted != null)
      'sessionStarted': sessionStarted!.toUtc().toIso8601String(),
    if (sessionMerits != 0) 'sessionMerits': sessionMerits,
    if (recent.isNotEmpty) 'recent': [for (final g in recent) g.toJson()],
  };

  static PowerplayState tryFromJson(final Object? j) {
    if (j is! Map) return const PowerplayState();
    final recent = j['recent'];
    return PowerplayState(
      system: SystemPolitics.tryFromJson(j['system']),
      sessionStarted: DateTime.tryParse('${j['sessionStarted']}'),
      sessionMerits: (j['sessionMerits'] as num?)?.toInt() ?? 0,
      recent: [
        if (recent is List)
          for (final g in recent) ?MeritsGain.tryFromJson(g),
      ],
    );
  }
}

/// Folds `FSDJump`, `Location` and `CarrierJump` (the politics of the system
/// the player is in), `LoadGame` (a new session) and `PowerplayMerits` (the
/// merits earned) into a [PowerplayState].
class PowerplayTracker {
  static const tables = [
    StateTable(
      'commander_politics',
      {
        'system.system': 'system TEXT',
        'system.at': 'at TEXT',
        'system.controllingPower': 'controlling_power TEXT',
        'system.powers': 'powers TEXT_LIST',
        'system.powerplayState': 'powerplay_state TEXT',
        'system.controlProgress': 'control_progress REAL',
        'system.reinforcement': 'reinforcement INTEGER',
        'system.undermining': 'undermining INTEGER',
        'system.controllingFaction': 'controlling_faction TEXT',
        'sessionStarted': 'session_started TEXT',
        'sessionMerits': 'session_merits INTEGER',
      },
      children: [
        StateTable(
          'commander_politics_progress',
          {'#': 'power TEXT', '': 'progress REAL'},
          at: 'system.conflictProgress',
          index: 'position',
        ),
        StateTable(
          'commander_politics_faction',
          {
            'name': 'name TEXT',
            'influence': 'influence REAL',
            'state': 'state TEXT',
            'government': 'government TEXT',
            'allegiance': 'allegiance TEXT',
            'happiness': 'happiness TEXT',
            'myReputation': 'my_reputation REAL',
            'active': 'active TEXT_LIST',
            'pending': 'pending TEXT_LIST',
            'recovering': 'recovering TEXT_LIST',
          },
          at: 'system.factions',
          index: 'position',
        ),
        StateTable(
          'commander_politics_conflict',
          {
            'type': 'type TEXT',
            'status': 'status TEXT',
            'first.name': 'first TEXT',
            'first.stake': 'first_stake TEXT',
            'first.wonDays': 'first_won_days INTEGER',
            'second.name': 'second TEXT',
            'second.stake': 'second_stake TEXT',
            'second.wonDays': 'second_won_days INTEGER',
          },
          at: 'system.conflicts',
          index: 'position',
        ),
        StateTable(
          'commander_merits',
          {
            'at': 'at TEXT',
            'merits': 'merits INTEGER',
            'system': 'system TEXT',
          },
          at: 'recent',
          index: 'position',
        ),
      ],
    ),
  ];

  static const events = {
    'LoadGame',
    'FSDJump',
    'Location',
    'CarrierJump',
    'PowerplayMerits',
  };

  /// How many gains [PowerplayState.recent] keeps.
  static const keep = 20;

  PowerplayState _state = const PowerplayState();
  PowerplayState get state => _state;

  void clear() => _state = const PowerplayState();

  void restore(final Object? json) => _state = PowerplayState.tryFromJson(json);

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;
  static double? _d(final Object? v) => v is num ? v.toDouble() : null;

  /// Takes the journal event [json] into account; returns whether the state
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    if (at == null) return false;
    switch (json['event']) {
      case 'LoadGame':
        _state = PowerplayState(system: _state.system, sessionStarted: at);
        return true;
      case 'FSDJump' || 'Location' || 'CarrierJump':
        final politics = politicsOf(json, at);
        if (politics == null) return false;
        _state = PowerplayState(
          system: politics,
          sessionStarted: _state.sessionStarted,
          sessionMerits: _state.sessionMerits,
          recent: _state.recent,
        );
        return true;
      case 'PowerplayMerits':
        final gained = json['MeritsGained'];
        if (gained is! num || gained == 0) return false;
        _state = PowerplayState(
          system: _state.system,
          sessionStarted: _state.sessionStarted ?? at,
          sessionMerits: _state.sessionMerits + gained.toInt(),
          recent: [
            MeritsGain(
              at: at,
              merits: gained.toInt(),
              system: _state.system?.system,
            ),
            ..._state.recent.take(keep - 1),
          ],
        );
        return true;
    }
    return false;
  }

  /// The politics of the system a jump or location event [json] tells about.
  static SystemPolitics? politicsOf(
    final Map<String, dynamic> json,
    final DateTime at,
  ) {
    final system = _s(json['StarSystem']);
    if (system == null) return null;
    final powers = json['Powers'];
    final progress = json['PowerplayConflictProgress'];
    final factions = json['Factions'];
    final conflicts = json['Conflicts'];
    final faction = json['SystemFaction'];
    return SystemPolitics(
      system: system,
      at: at,
      controllingPower: _s(json['ControllingPower']),
      powers: [
        if (powers is List)
          for (final p in powers) ?_s(p),
      ],
      powerplayState: _s(json['PowerplayState']),
      controlProgress: _d(json['PowerplayStateControlProgress']),
      reinforcement: (json['PowerplayStateReinforcement'] as num?)?.toInt(),
      undermining: (json['PowerplayStateUndermining'] as num?)?.toInt(),
      conflictProgress: {
        if (progress is List)
          for (final p in progress)
            if (p is Map &&
                _s(p['Power']) != null &&
                p['ConflictProgress'] is num)
              p['Power'] as String: (p['ConflictProgress'] as num).toDouble(),
      },
      controllingFaction: faction is Map ? _s(faction['Name']) : null,
      factions: [
        if (factions is List)
          for (final f in factions)
            if (f is Map && _s(f['Name']) != null && f['Influence'] is num)
              SystemFaction(
                name: f['Name'] as String,
                influence: (f['Influence'] as num).toDouble(),
                state: switch (_s(f['FactionState'])) {
                  'None' || null => null,
                  final s => s,
                },
                government: _s(f['Government']),
                allegiance: _s(f['Allegiance']),
                happiness: _s(f['Happiness_Localised']),
                myReputation: _d(f['MyReputation']),
                active: _states(f['ActiveStates']),
                pending: _states(f['PendingStates']),
                recovering: _states(f['RecoveringStates']),
              ),
      ]..sort((a, b) => b.influence.compareTo(a.influence)),
      conflicts: [
        if (conflicts is List)
          for (final c in conflicts)
            if (c is Map)
              if ((_side(c['Faction1']), _side(c['Faction2'])) case (
                final first?,
                final second?,
              ))
                SystemConflict(
                  type: _s(c['WarType']) ?? '',
                  status: _s(c['Status']) ?? '',
                  first: first,
                  second: second,
                ),
      ],
    );
  }

  static List<String> _states(final Object? v) => [
    if (v is List)
      for (final s in v)
        if (s is Map && _s(s['State']) != null) s['State'] as String,
  ];

  static ConflictSide? _side(final Object? v) =>
      v is Map && _s(v['Name']) != null
      ? (
          name: v['Name'] as String,
          stake: _s(v['Stake']),
          wonDays: v['WonDays'] is num ? (v['WonDays'] as num).toInt() : 0,
        )
      : null;
}
