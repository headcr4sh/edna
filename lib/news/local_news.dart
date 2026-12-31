import 'package:edna/player_state/state_table.dart';

/// A faction of a system as the journal reports it on arrival.
class LocalFaction {
  const LocalFaction({
    required this.name,
    this.state,
    this.influence,
    this.government,
    this.allegiance,
    this.happiness,
    this.active = const [],
    this.pending = const [],
    this.recovering = const [],
  });

  final String name;
  final String? state;

  /// 0 to 1.
  final double? influence;
  final String? government;
  final String? allegiance;
  final String? happiness;
  final List<String> active;
  final List<String> pending;
  final List<String> recovering;

  Map<String, Object?> toJson() => {
    'name': name,
    'state': ?state,
    'influence': ?influence,
    'government': ?government,
    'allegiance': ?allegiance,
    'happiness': ?happiness,
    if (active.isNotEmpty) 'active': active,
    if (pending.isNotEmpty) 'pending': pending,
    if (recovering.isNotEmpty) 'recovering': recovering,
  };

  static LocalFaction? tryFromJson(final Object? json) {
    if (json is! Map || json['name'] is! String) return null;
    List<String> strings(final Object? v) => [
      if (v is List) ...v.whereType<String>(),
    ];
    return LocalFaction(
      name: json['name'] as String,
      state: json['state'] as String?,
      influence: (json['influence'] as num?)?.toDouble(),
      government: json['government'] as String?,
      allegiance: json['allegiance'] as String?,
      happiness: json['happiness'] as String?,
      active: strings(json['active']),
      pending: strings(json['pending']),
      recovering: strings(json['recovering']),
    );
  }
}

/// A conflict between two factions of a system.
class LocalConflict {
  const LocalConflict({
    required this.type,
    required this.status,
    required this.faction1,
    required this.faction2,
    this.won1,
    this.won2,
    this.stake1,
    this.stake2,
  });

  /// `war`, `civilwar` or `election`.
  final String type;

  /// `pending`, `active` or `recovering`... as the journal says.
  final String status;
  final String faction1;
  final String faction2;
  final int? won1;
  final int? won2;
  final String? stake1;
  final String? stake2;

  Map<String, Object?> toJson() => {
    'type': type,
    'status': status,
    'f1': faction1,
    'f2': faction2,
    'w1': ?won1,
    'w2': ?won2,
    'a1': ?stake1,
    'a2': ?stake2,
  };

  static LocalConflict? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['type'] is! String ||
        json['status'] is! String ||
        json['f1'] is! String ||
        json['f2'] is! String) {
      return null;
    }
    return LocalConflict(
      type: json['type'] as String,
      status: json['status'] as String,
      faction1: json['f1'] as String,
      faction2: json['f2'] as String,
      won1: (json['w1'] as num?)?.toInt(),
      won2: (json['w2'] as num?)?.toInt(),
      stake1: json['a1'] as String?,
      stake2: json['a2'] as String?,
    );
  }
}

/// What the journal tells about the place the player is at: the system and,
/// while docked, the station. The game's own "local news" is not in the
/// journal, so this is the bulletin which can be told from it.
class LocalBulletin {
  const LocalBulletin({
    required this.at,
    required this.system,
    this.systemAddress,
    this.systemFaction,
    this.systemFactionState,
    this.allegiance,
    this.economy,
    this.secondEconomy,
    this.government,
    this.security,
    this.population,
    this.power,
    this.powerState,
    this.factions = const [],
    this.conflicts = const [],
    this.station,
    this.stationType,
    this.stationFaction,
    this.stationFactionState,
    this.stationEconomy,
    this.stationGovernment,
    this.stationServices = const [],
    this.dockedAt,
  });

  final DateTime at;
  final String system;

  /// The `SystemAddress` of the journal.
  final int? systemAddress;
  final String? systemFaction;
  final String? systemFactionState;
  final String? allegiance;
  final String? economy;
  final String? secondEconomy;
  final String? government;
  final String? security;
  final int? population;
  final String? power;
  final String? powerState;
  final List<LocalFaction> factions;
  final List<LocalConflict> conflicts;
  final String? station;
  final String? stationType;
  final String? stationFaction;
  final String? stationFactionState;
  final String? stationEconomy;
  final String? stationGovernment;
  final List<String> stationServices;
  final DateTime? dockedAt;

  LocalBulletin withStation({
    required final DateTime dockedAt,
    required final String station,
    final String? type,
    final String? faction,
    final String? factionState,
    final String? economy,
    final String? government,
    final List<String> services = const [],
  }) => LocalBulletin(
    at: at,
    system: system,
    systemAddress: systemAddress,
    systemFaction: systemFaction,
    systemFactionState: systemFactionState,
    allegiance: allegiance,
    economy: this.economy,
    secondEconomy: secondEconomy,
    government: this.government,
    security: security,
    population: population,
    power: power,
    powerState: powerState,
    factions: factions,
    conflicts: conflicts,
    station: station,
    stationType: type,
    stationFaction: faction,
    stationFactionState: factionState,
    stationEconomy: economy,
    stationGovernment: government,
    stationServices: services,
    dockedAt: dockedAt,
  );

  LocalBulletin withoutStation() => LocalBulletin(
    at: at,
    system: system,
    systemAddress: systemAddress,
    systemFaction: systemFaction,
    systemFactionState: systemFactionState,
    allegiance: allegiance,
    economy: economy,
    secondEconomy: secondEconomy,
    government: government,
    security: security,
    population: population,
    power: power,
    powerState: powerState,
    factions: factions,
    conflicts: conflicts,
  );

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'system': system,
    'systemAddress': ?systemAddress,
    'systemFaction': ?systemFaction,
    'systemFactionState': ?systemFactionState,
    'allegiance': ?allegiance,
    'economy': ?economy,
    'secondEconomy': ?secondEconomy,
    'government': ?government,
    'security': ?security,
    'population': ?population,
    'power': ?power,
    'powerState': ?powerState,
    if (factions.isNotEmpty) 'factions': [for (final f in factions) f.toJson()],
    if (conflicts.isNotEmpty)
      'conflicts': [for (final c in conflicts) c.toJson()],
    'station': ?station,
    'stationType': ?stationType,
    'stationFaction': ?stationFaction,
    'stationFactionState': ?stationFactionState,
    'stationEconomy': ?stationEconomy,
    'stationGovernment': ?stationGovernment,
    if (stationServices.isNotEmpty) 'stationServices': stationServices,
    if (dockedAt != null) 'dockedAt': dockedAt!.toUtc().toIso8601String(),
  };

  static LocalBulletin? tryFromJson(final Object? json) {
    if (json is! Map || json['system'] is! String) return null;
    final at = DateTime.tryParse('${json['at']}');
    if (at == null) return null;
    String? s(final String k) => json[k] is String ? json[k] as String : null;
    return LocalBulletin(
      at: at,
      system: json['system'] as String,
      systemAddress: json['systemAddress'] is num
          ? (json['systemAddress'] as num).toInt()
          : null,
      systemFaction: s('systemFaction'),
      systemFactionState: s('systemFactionState'),
      allegiance: s('allegiance'),
      economy: s('economy'),
      secondEconomy: s('secondEconomy'),
      government: s('government'),
      security: s('security'),
      population: (json['population'] as num?)?.toInt(),
      power: s('power'),
      powerState: s('powerState'),
      factions: [
        if (json['factions'] is List)
          for (final f in json['factions'] as List)
            ?LocalFaction.tryFromJson(f),
      ],
      conflicts: [
        if (json['conflicts'] is List)
          for (final c in json['conflicts'] as List)
            ?LocalConflict.tryFromJson(c),
      ],
      station: s('station'),
      stationType: s('stationType'),
      stationFaction: s('stationFaction'),
      stationFactionState: s('stationFactionState'),
      stationEconomy: s('stationEconomy'),
      stationGovernment: s('stationGovernment'),
      stationServices: [
        if (json['stationServices'] is List)
          ...(json['stationServices'] as List).whereType<String>(),
      ],
      dockedAt: DateTime.tryParse('${json['dockedAt']}'),
    );
  }
}

/// The local news: the bulletin of where the player is, and the ones of the
/// places before. Folded from the journal, so replaying the journal on start
/// restores the history.
class LocalNewsState {
  const LocalNewsState({this.current, this.history = const []});

  final LocalBulletin? current;

  /// Earlier places, the newest first.
  final List<LocalBulletin> history;

  bool get isEmpty => current == null && history.isEmpty;

  Map<String, Object?> toJson() => {
    if (current != null) 'current': current!.toJson(),
    'history': [for (final b in history) b.toJson()],
  };

  static LocalNewsState? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    return LocalNewsState(
      current: LocalBulletin.tryFromJson(json['current']),
      history: [
        if (json['history'] is List)
          for (final b in json['history'] as List)
            ?LocalBulletin.tryFromJson(b),
      ],
    );
  }
}

/// Makes `CivilWar` into "Civil War".
String readableState(final String state) =>
    state.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ').trim();

/// Builds [LocalNewsState] from the events `FSDJump`, `CarrierJump`,
/// `Location`, `Docked` and `Undocked`.
class LocalNewsTracker {
  /// How many earlier places are kept.
  static const int maxHistory = 30;

  static const tables = [
    StateTable(
      'commander_bulletin',
      {
        'at': 'at TEXT',
        'system': 'system TEXT',
        'systemAddress': 'system_address INTEGER',
        'systemFaction': 'system_faction TEXT',
        'systemFactionState': 'system_faction_state TEXT',
        'allegiance': 'allegiance TEXT',
        'economy': 'economy TEXT',
        'secondEconomy': 'second_economy TEXT',
        'government': 'government TEXT',
        'security': 'security TEXT',
        'population': 'population INTEGER',
        'power': 'power TEXT',
        'powerState': 'power_state TEXT',
        'station': 'station TEXT',
        'stationType': 'station_type TEXT',
        'stationFaction': 'station_faction TEXT',
        'stationFactionState': 'station_faction_state TEXT',
        'stationEconomy': 'station_economy TEXT',
        'stationGovernment': 'station_government TEXT',
        'stationServices': 'station_services TEXT_LIST',
        'dockedAt': 'docked_at TEXT',
      },
      index: 'position',
      children: [
        StateTable(
          'commander_bulletin_faction',
          {
            'name': 'name TEXT',
            'state': 'state TEXT',
            'influence': 'influence REAL',
            'government': 'government TEXT',
            'allegiance': 'allegiance TEXT',
            'happiness': 'happiness TEXT',
            'active': 'active TEXT_LIST',
            'pending': 'pending TEXT_LIST',
            'recovering': 'recovering TEXT_LIST',
          },
          at: 'factions',
          index: 'faction',
        ),
        StateTable(
          'commander_bulletin_conflict',
          {
            'type': 'type TEXT',
            'status': 'status TEXT',
            'f1': 'faction_1 TEXT',
            'f2': 'faction_2 TEXT',
            'w1': 'won_days_1 INTEGER',
            'w2': 'won_days_2 INTEGER',
            'a1': 'stake_1 TEXT',
            'a2': 'stake_2 TEXT',
          },
          at: 'conflicts',
          index: 'conflict',
        ),
      ],
    ),
  ];

  static const events = {
    'FSDJump',
    'CarrierJump',
    'Location',
    'Docked',
    'Undocked',
  };

  /// The current bulletin and those before it, newest first.
  List<Object?> toJson() => [
    if (_current case final current?)
      for (final b in [current, ..._history]) b.toJson(),
  ];

  void restore(final Object? json) {
    clear();
    if (json is! List) return;
    final bulletins = [for (final b in json) ?LocalBulletin.tryFromJson(b)];
    if (bulletins.isEmpty) return;
    _current = bulletins.first;
    _history.addAll(bulletins.skip(1));
  }

  LocalBulletin? _current;
  final List<LocalBulletin> _history = [];

  LocalNewsState get state =>
      LocalNewsState(current: _current, history: List.unmodifiable(_history));

  void clear() {
    _current = null;
    _history.clear();
  }

  static String? _s(final Object? v) => v is String && v.isNotEmpty ? v : null;

  /// The localised text of `Field` if the journal gave it, else `Field`
  /// without the `$..;` wrapper.
  static String? _loc(final Map<String, dynamic> j, final String key) {
    final localised = _s(j['${key}_Localised']);
    if (localised != null) return localised;
    final raw = _s(j[key]);
    if (raw == null) return null;
    final m = RegExp(r'^\$(?:\w+?_)?(\w+);$').firstMatch(raw);
    return m == null ? raw : m.group(1);
  }

  static List<String> _states(final Object? v) => [
    if (v is List)
      for (final e in v)
        if (e is Map && e['State'] is String) e['State'] as String,
  ];

  static int? _address(final Object? v) => v is num ? v.toInt() : null;

  static String? _name(final Object? v) =>
      v is String && v.isNotEmpty ? v : null;

  /// Takes the journal event [json] into account, returns whether the news
  /// changed.
  bool apply(final Map<String, dynamic> json) {
    final at = DateTime.tryParse('${json['timestamp']}') ?? DateTime.now();
    switch (json['event']) {
      case 'FSDJump' || 'CarrierJump' || 'Location':
        final system = _s(json['StarSystem']);
        if (system == null) return false;
        final old = _current;
        // Location after a restart of the game names the same place again.
        if (old != null &&
            !(old.system == system && json['event'] == 'Location')) {
          _history.insert(0, old);
          if (_history.length > maxHistory) _history.removeLast();
        }
        final factions = [
          if (json['Factions'] is List)
            for (final f in json['Factions'] as List)
              if (f is Map && _name(f['Name']) != null)
                LocalFaction(
                  name: f['Name'] as String,
                  state: _s(f['FactionState']),
                  influence: (f['Influence'] as num?)?.toDouble(),
                  government: _s(f['Government']),
                  allegiance: _s(f['Allegiance']),
                  happiness: _s(f['Happiness_Localised']) ?? _s(f['Happiness']),
                  active: _states(f['ActiveStates']),
                  pending: _states(f['PendingStates']),
                  recovering: _states(f['RecoveringStates']),
                ),
        ];
        final conflicts = [
          if (json['Conflicts'] is List)
            for (final c in json['Conflicts'] as List)
              if (c is Map &&
                  c['Faction1'] is Map &&
                  c['Faction2'] is Map &&
                  _name((c['Faction1'] as Map)['Name']) != null &&
                  _name((c['Faction2'] as Map)['Name']) != null)
                LocalConflict(
                  type: '${c['WarType']}',
                  status: '${c['Status']}',
                  faction1: (c['Faction1'] as Map)['Name'] as String,
                  faction2: (c['Faction2'] as Map)['Name'] as String,
                  won1: ((c['Faction1'] as Map)['WonDays'] as num?)?.toInt(),
                  won2: ((c['Faction2'] as Map)['WonDays'] as num?)?.toInt(),
                  stake1: _s((c['Faction1'] as Map)['Stake']),
                  stake2: _s((c['Faction2'] as Map)['Stake']),
                ),
        ];
        final powers = json['Powers'];
        _current = LocalBulletin(
          at: at,
          system: system,
          systemAddress: _address(json['SystemAddress']),
          systemFaction: _name(
            json['SystemFaction'] is Map
                ? (json['SystemFaction'] as Map)['Name']
                : json['SystemFaction'] ?? json['Faction'],
          ),
          systemFactionState: json['SystemFaction'] is Map
              ? _s((json['SystemFaction'] as Map)['FactionState'])
              : _s(json['FactionState']),
          allegiance: _s(json['SystemAllegiance']) ?? _s(json['Allegiance']),
          economy: _loc(json, 'SystemEconomy') ?? _loc(json, 'Economy'),
          secondEconomy: _loc(json, 'SystemSecondEconomy'),
          government:
              _loc(json, 'SystemGovernment') ?? _loc(json, 'Government'),
          security: _loc(json, 'SystemSecurity') ?? _loc(json, 'Security'),
          population: (json['Population'] as num?)?.toInt(),
          power: powers is List && powers.isNotEmpty
              ? powers.whereType<String>().join(', ')
              : null,
          powerState: _s(json['PowerplayState']),
          factions: factions,
          conflicts: conflicts,
        );
        if (json['Docked'] == true) _dock(json, at);
        return true;
      case 'Docked':
        return _dock(json, at);
      case 'Undocked':
        if (_current?.station == null) return false;
        _current = _current!.withoutStation();
        return true;
    }
    return false;
  }

  bool _dock(final Map<String, dynamic> json, final DateTime at) {
    final station =
        _s(json['StationName_Localised']) ?? _s(json['StationName']);
    final system = _s(json['StarSystem']);
    if (station == null) return false;
    final current = _current;
    // Docked in a system the news do not know (the journal began there):
    // what the event tells is all there is.
    final base = current != null && (system == null || current.system == system)
        ? current
        : LocalBulletin(
            at: at,
            system: system ?? '?',
            systemAddress: _address(json['SystemAddress']),
            economy: _loc(json, 'Economy'),
            government: _loc(json, 'Government'),
            security: _loc(json, 'Security'),
            allegiance: _s(json['Allegiance']),
          );
    final factionRaw = json['StationFaction'];
    final faction = factionRaw is Map
        ? _name(factionRaw['Name_Localised']) ?? _name(factionRaw['Name'])
        : _name(factionRaw) ?? _name(json['Faction']);
    final state = factionRaw is Map
        ? _s(factionRaw['FactionState'])
        : _s(json['FactionState']);
    _current = base.withStation(
      dockedAt: at,
      station: station,
      type: _s(json['StationType']),
      faction: faction,
      factionState: state,
      economy: _loc(json, 'StationEconomy') ?? _loc(json, 'Economy'),
      government: _loc(json, 'StationGovernment') ?? _loc(json, 'Government'),
      services: [
        if (json['StationServices'] is List)
          ...(json['StationServices'] as List).whereType<String>(),
      ],
    );
    return true;
  }
}
