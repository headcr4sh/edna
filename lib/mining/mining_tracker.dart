import 'package:edna/mining/edtools_res.dart' show ResKind;
import 'package:edna/mining/res_sightings.dart' show resSignalKinds;
import 'package:edna/player_state/state_table.dart' show StateTable;

/// How much material an asteroid holds, as a prospector limpet tells.
enum AsteroidContent { low, medium, high }

/// What a prospector limpet found in an asteroid (`ProspectedAsteroid`).
final class Prospect {
  const Prospect({
    required this.at,
    this.materials = const [],
    this.content,
    this.remaining,
    this.motherlode,
  });

  final DateTime at;

  /// The materials and their share in per cent, the largest first.
  final List<({String name, double percent})> materials;
  final AsteroidContent? content;

  /// How much of the asteroid is left to mine, in per cent.
  final double? remaining;

  /// The material of a motherlode (core) to crack, `null` if there is none.
  final String? motherlode;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'materials': [
      for (final m in materials) {'name': m.name, 'percent': m.percent},
    ],
    'content': ?content?.name,
    'remaining': ?remaining,
    'motherlode': ?motherlode,
  };

  static Prospect? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    if (at == null) return null;
    final materials = json['materials'];
    return Prospect(
      at: at,
      materials: [
        if (materials is List)
          for (final m in materials)
            if (m is Map && m['name'] is String && m['percent'] is num)
              (
                name: m['name'] as String,
                percent: (m['percent'] as num).toDouble(),
              ),
      ],
      content: AsteroidContent.values
          .where((c) => c.name == json['content'])
          .firstOrNull,
      remaining: json['remaining'] is num
          ? (json['remaining'] as num).toDouble()
          : null,
      motherlode: json['motherlode'] is String
          ? json['motherlode'] as String
          : null,
    );
  }
}

/// What the player mined in this session of the game.
final class MiningSession {
  const MiningSession({
    this.lastProspect,
    this.refined = const {},
    this.started,
    this.lastRefined,
    this.prospectors = 0,
    this.collectors = 0,
    this.prospected = 0,
    this.cracked = 0,
    this.site,
  });

  final Prospect? lastProspect;

  /// Tons refined per commodity.
  final Map<String, int> refined;

  /// The first mining of the session: a limpet, a prospect or a ton refined.
  final DateTime? started;
  final DateTime? lastRefined;

  /// Limpets launched: prospectors and collectors.
  final int prospectors;
  final int collectors;

  /// Asteroids prospected, and cores cracked.
  final int prospected;
  final int cracked;

  /// The Resource Extraction Site the player dropped into, until they leave
  /// it: the game tells which kind in `SupercruiseDestinationDrop`.
  final ResKind? site;

  /// This session in [site] instead.
  MiningSession withSite(final ResKind? site) => MiningSession(
    lastProspect: lastProspect,
    refined: refined,
    started: started,
    lastRefined: lastRefined,
    prospectors: prospectors,
    collectors: collectors,
    prospected: prospected,
    cracked: cracked,
    site: site,
  );

  int get totalRefined => refined.values.fold(0, (a, b) => a + b);

  bool get isEmpty =>
      lastProspect == null &&
      refined.isEmpty &&
      prospectors == 0 &&
      collectors == 0 &&
      cracked == 0;

  /// Tons refined per hour, from [started] to the last ton; `null` before
  /// five minutes of mining, which tell nothing yet.
  double? get tonsPerHour {
    final from = started, to = lastRefined;
    if (from == null || to == null) return null;
    final span = to.difference(from);
    if (span < const Duration(minutes: 5)) return null;
    return totalRefined / (span.inSeconds / 3600);
  }

  Map<String, Object?> toJson() => {
    if (lastProspect != null) 'prospect': lastProspect!.toJson(),
    if (refined.isNotEmpty) 'refined': refined,
    if (started != null) 'started': started!.toUtc().toIso8601String(),
    if (lastRefined != null)
      'lastRefined': lastRefined!.toUtc().toIso8601String(),
    if (prospectors > 0) 'prospectors': prospectors,
    if (collectors > 0) 'collectors': collectors,
    if (prospected > 0) 'prospected': prospected,
    if (cracked > 0) 'cracked': cracked,
    if (site != null) 'site': site!.name,
  };

  static MiningSession? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    int count(final String key) => json[key] is int ? json[key] as int : 0;
    final refined = json['refined'];
    return MiningSession(
      lastProspect: Prospect.tryFromJson(json['prospect']),
      refined: {
        if (refined is Map)
          for (final e in refined.entries)
            if (e.value is int) '${e.key}': e.value as int,
      },
      started: DateTime.tryParse('${json['started']}'),
      lastRefined: DateTime.tryParse('${json['lastRefined']}'),
      prospectors: count('prospectors'),
      collectors: count('collectors'),
      prospected: count('prospected'),
      cracked: count('cracked'),
      site: ResKind.values.asNameMap()[json['site']],
    );
  }
}

/// Folds the journal into the [MiningSession]: `ProspectedAsteroid`,
/// `MiningRefined`, `AsteroidCracked`, `LaunchDrone`, and the RES the player
/// is in (`SupercruiseDestinationDrop`, left with supercruise, a jump or a
/// death). A new session of the game (`LoadGame`) starts a new tally.
class MiningTracker {
  static const tables = [
    StateTable(
      'commander_mining',
      {
        'site': 'site TEXT',
        'started': 'started TEXT',
        'lastRefined': 'last_refined TEXT',
        'prospectors': 'prospectors INTEGER',
        'collectors': 'collectors INTEGER',
        'prospected': 'prospected INTEGER',
        'cracked': 'cracked INTEGER',
        'prospect.at': 'prospect_at TEXT',
        'prospect.content': 'prospect_content TEXT',
        'prospect.remaining': 'prospect_remaining REAL',
        'prospect.motherlode': 'prospect_motherlode TEXT',
      },
      children: [
        StateTable(
          'commander_mining_refined',
          {'#': 'name TEXT', '': 'tons INTEGER'},
          at: 'refined',
          index: 'position',
        ),
        StateTable(
          'commander_mining_prospect',
          {'name': 'name TEXT', 'percent': 'percent REAL'},
          at: 'prospect.materials',
          index: 'position',
        ),
      ],
    ),
  ];

  static const events = {
    'LoadGame',
    'SupercruiseDestinationDrop',
    'SupercruiseEntry',
    'FSDJump',
    'CarrierJump',
    'Location',
    'Died',
    'ProspectedAsteroid',
    'MiningRefined',
    'AsteroidCracked',
    'LaunchDrone',
  };

  MiningSession _session = const MiningSession();
  MiningSession get session => _session;

  void clear() => _session = const MiningSession();

  /// `null` without any mining.
  Object? toJson() =>
      _session.isEmpty && _session.site == null ? null : _session.toJson();

  void restore(final Object? json) =>
      _session = MiningSession.tryFromJson(json) ?? const MiningSession();

  /// Takes the journal event [json] into account; returns whether the
  /// session changed.
  bool apply(final Map<String, dynamic> json) {
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    final s = _session;
    MiningSession next({
      final Prospect? lastProspect,
      final Map<String, int>? refined,
      final DateTime? lastRefined,
      final int? prospectors,
      final int? collectors,
      final int? prospected,
      final int? cracked,
    }) => MiningSession(
      lastProspect: lastProspect ?? s.lastProspect,
      refined: refined ?? s.refined,
      started: s.started ?? at,
      lastRefined: lastRefined ?? s.lastRefined,
      prospectors: prospectors ?? s.prospectors,
      collectors: collectors ?? s.collectors,
      prospected: prospected ?? s.prospected,
      cracked: cracked ?? s.cracked,
      site: s.site,
    );
    switch (json['event']) {
      case 'LoadGame':
        if (s.isEmpty && s.site == null) return false;
        _session = const MiningSession();
        return true;
      case 'SupercruiseDestinationDrop':
        final site = resSignalKinds[json['Type']];
        if (site == s.site) return false;
        _session = s.withSite(site);
        return true;
      case 'SupercruiseEntry' ||
          'FSDJump' ||
          'CarrierJump' ||
          'Location' ||
          'Died':
        if (s.site == null) return false;
        _session = s.withSite(null);
        return true;
      case 'ProspectedAsteroid':
        if (at == null) return false;
        final materials = json['Materials'];
        final list = [
          if (materials is List)
            for (final m in materials)
              if (m is Map && m['Proportion'] is num)
                if (_name(m, 'Name') case final name?)
                  (name: name, percent: (m['Proportion'] as num).toDouble()),
        ]..sort((a, b) => b.percent.compareTo(a.percent));
        _session = next(
          lastProspect: Prospect(
            at: at,
            materials: list,
            content: _content(json['Content']),
            remaining: json['Remaining'] is num
                ? (json['Remaining'] as num).toDouble()
                : null,
            motherlode: _name(json, 'MotherlodeMaterial'),
          ),
          prospected: s.prospected + 1,
        );
        return true;
      case 'MiningRefined':
        final type = _name(json, 'Type');
        if (type == null || at == null) return false;
        _session = next(
          refined: {...s.refined, type: (s.refined[type] ?? 0) + 1},
          lastRefined: at,
        );
        return true;
      case 'AsteroidCracked':
        _session = next(cracked: s.cracked + 1);
        return true;
      case 'LaunchDrone':
        switch (json['Type']) {
          case 'Prospector':
            _session = next(prospectors: s.prospectors + 1);
            return true;
          case 'Collection':
            _session = next(collectors: s.collectors + 1);
            return true;
        }
    }
    return false;
  }

  /// `$AsteroidMaterialContent_High;` and the like.
  static AsteroidContent? _content(final Object? symbol) {
    if (symbol is! String) return null;
    final s = symbol.toLowerCase();
    if (s.contains('high')) return AsteroidContent.high;
    if (s.contains('medium')) return AsteroidContent.medium;
    if (s.contains('low')) return AsteroidContent.low;
    return null;
  }

  /// A material name: localised if the journal has it, else the symbol made
  /// readable (`$painite_name;` → `Painite`, `LowTemperatureDiamond` stays).
  static String? _name(final Map<dynamic, dynamic> json, final String key) {
    final localised = json['${key}_Localised'];
    if (localised is String && localised.isNotEmpty) return localised;
    final v = json[key];
    if (v is! String || v.isEmpty) return null;
    var name = v;
    if (name.startsWith(r'$') && name.endsWith('_name;')) {
      name = name.substring(1, name.length - '_name;'.length);
    }
    return name[0].toUpperCase() + name.substring(1);
  }
}
