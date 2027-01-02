import 'dart:math' as math;

import 'package:edna/edsm/edsm_system_addresses.dart';
import 'package:edna/galaxy_map/spansh_star_class.dart';
import 'package:edna/galaxy_map/system_address.dart';
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord;

/// A star system with its place in the galaxy, in light years from Sol:
/// `x` to the right, `y` up out of the galactic plane, `z` towards the centre
/// of the galaxy - the coordinates of the game.
final class GalaxySystem {
  const GalaxySystem({
    required this.name,
    required this.x,
    required this.y,
    required this.z,
    this.address,
    this._addressKey,
    this.starClass,
    this.visits,
    this.lastVisit,
    this.transport,
    this.carrier,
  });

  final String name;
  final double x;
  final double y;
  final double z;
  final int? address;
  final String? _addressKey;

  /// The full system address, including on clients that use JS numbers.
  String? get addressKey => _addressKey ?? address?.toString();

  /// Journal class (including translated Spansh types) or EDSM type.
  final String? starClass;

  /// How often the player jumped in, if the player was there.
  final int? visits;
  final DateTime? lastVisit;

  /// How the player got there on their [lastVisit]: `ship`, `taxi` or
  /// `carrier`; `null` if not known.
  final String? transport;

  /// The Fleet Carrier which took them there: its name, else its callsign.
  final String? carrier;

  /// The distance to [other] in light years.
  double distanceTo(final GalaxySystem other) {
    final dx = x - other.x;
    final dy = y - other.y;
    final dz = z - other.z;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'x': x,
    'y': y,
    'z': z,
    'address': ?systemAddressJson(address, _addressKey),
    'starClass': ?starClass,
    if (visits != null) 'visits': visits,
    if (lastVisit != null) 'lastVisit': lastVisit!.toIso8601String(),
    // Most visits are by ship, which nobody needs to be told.
    if (transport != 'ship') 'transport': ?transport,
    'carrier': ?carrier,
  };

  static GalaxySystem? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['name'] is! String ||
        json['x'] is! num ||
        json['y'] is! num ||
        json['z'] is! num) {
      return null;
    }
    final address = json['address'];
    return GalaxySystem(
      name: json['name'] as String,
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      z: (json['z'] as num).toDouble(),
      address: parseSystemAddress(address),
      addressKey: address is String ? address : null,
      starClass: json['starClass'] is String
          ? json['starClass'] as String
          : null,
      visits: json['visits'] as int?,
      lastVisit: DateTime.tryParse('${json['lastVisit']}'),
      transport: json['transport'] is String
          ? json['transport'] as String
          : null,
      carrier: json['carrier'] is String ? json['carrier'] as String : null,
    );
  }

  /// A positioned EDSM system, excluding internal systems and placeholders.
  static GalaxySystem? fromEdsm(final Map<String, dynamic> json) {
    final primary = json['primaryStar'];
    final type = primary is Map ? primary['type'] : null;
    return _external(json, type is String && type.isNotEmpty ? type : null);
  }

  /// A record of the Spansh systems dump. Keep the same exclusions as EDSM.
  static GalaxySystem? fromSpansh(final Map<String, dynamic> json) =>
      _external(json, spanshStarClass(json['mainStar']));

  static GalaxySystem? _external(Map<String, dynamic> json, String? starClass) {
    final address = edsmSystemAddress(json['id64']);
    if (edsmExcludedSystemAddresses.contains(address)) return null;
    final name = json['name'];
    final coords = json['coords'];
    if (name is! String || coords is! Map) return null;
    final x = coords['x'], y = coords['y'], z = coords['z'];
    if (x is! num || y is! num || z is! num) return null;
    final atOrigin = x == 0 && y == 0 && z == 0;
    if (atOrigin && name != 'Sol') return null;
    return GalaxySystem(
      name: name,
      x: x.toDouble(),
      y: y.toDouble(),
      z: z.toDouble(),
      address: address,
      starClass: starClass,
    );
  }
}

/// A system the player jumped to, as the journal tells.
final class Jump {
  const Jump(this.system, this.at);
  final GalaxySystem system;
  final DateTime at;
}

/// What the journal says about where the player has been: `FSDJump`,
/// `CarrierJump` and `Location` events carry the name and the position
/// (`StarPos`) of the system.
class JumpLog {
  final List<Jump> _jumps = [];
  int? _currentPopulation;

  /// The jumps of the journal read so far, oldest first.
  List<Jump> get jumps => List.unmodifiable(_jumps);

  /// The system the player is in, `null` while unknown.
  GalaxySystem? get current => _jumps.isEmpty ? null : _jumps.last.system;

  /// The population reported on arrival, or `null` if the journal omitted it.
  int? get currentPopulation => _currentPopulation;

  /// Returns whether the current system or its reported population changed.
  bool apply(final PlayerJournalEventRecord event) {
    if (event.event != 'FSDJump' &&
        event.event != 'CarrierJump' &&
        event.event != 'Location') {
      return false;
    }
    final system = systemOf(event.rawJson);
    if (system == null) return false;
    final population = event.rawJson['Population'];
    // A repeated Location can update the population without adding a jump.
    if (_jumps.isNotEmpty) {
      final last = _jumps.last.system;
      if (last.address != null && system.address != null
          ? last.address == system.address
          : last.name == system.name) {
        if (population is! int || population == _currentPopulation) {
          return false;
        }
        _currentPopulation = population;
        return true;
      }
    }
    _currentPopulation = population is int ? population : null;
    _jumps.add(Jump(system, event.timestamp));
    return true;
  }

  Map<String, Object?> toJson() => {
    'jumps': [
      for (final j in _jumps)
        {'system': j.system.toJson(), 'at': j.at.toIso8601String()},
    ],
    'population': ?_currentPopulation,
  };

  void restore(final Object? json) {
    clear();
    final saved = json! as Map;
    for (final j in (saved['jumps'] as List).cast<Map<Object?, Object?>>()) {
      _jumps.add(
        Jump(
          GalaxySystem.tryFromJson(j['system'])!,
          DateTime.parse(j['at']! as String),
        ),
      );
    }
    _currentPopulation = saved['population'] as int?;
  }

  void clear() {
    _jumps.clear();
    _currentPopulation = null;
  }

  /// Target events tell the destination's star class before the arrival.
  static bool reportsTarget(final Map<String, dynamic> json) =>
      json['event'] == 'FSDTarget' ||
      (json['event'] == 'StartJump' && json['JumpType'] == 'Hyperspace');

  /// The system of a jump (or `Location`) event [json] with its place,
  /// `null` if the event does not tell both.
  static GalaxySystem? systemOf(final Map<String, dynamic> json) {
    final name = json['StarSystem'];
    final pos = json['StarPos'];
    if (name is! String ||
        pos is! List ||
        pos.length != 3 ||
        pos.any((final v) => v is! num)) {
      return null;
    }
    return GalaxySystem(
      name: name,
      x: (pos[0] as num).toDouble(),
      y: (pos[1] as num).toDouble(),
      z: (pos[2] as num).toDouble(),
      address: json['SystemAddress'] is int
          ? json['SystemAddress'] as int
          : null,
      starClass: json['StarClass'] is String
          ? json['StarClass'] as String
          : null,
    );
  }
}

/// Everything the galaxy map shows.
final class GalaxyMap {
  const GalaxyMap({
    this.current,
    this.trail = const [],
    this.visited = const [],
    this.nearby = const [],
    this.importing,
  });

  /// Where the player is.
  final GalaxySystem? current;

  /// The recent jumps, oldest first: the route flown.
  final List<GalaxySystem> trail;

  /// Every system the player has been to - including earlier sessions.
  final List<GalaxySystem> visited;

  /// Systems around [current] which EDSM knows.
  final List<GalaxySystem> nearby;

  /// How far reading the journal of earlier sessions got, while it is read
  /// (see `VisitedSystems.importJournals`); `null` when it is done.
  final ({int done, int files})? importing;

  Map<String, Object?> toJson() => {
    if (current != null) 'current': current!.toJson(),
    'trail': [for (final s in trail) s.toJson()],
    'visited': [for (final s in visited) s.toJson()],
    'nearby': [for (final s in nearby) s.toJson()],
    if (importing case final i?) 'importing': [i.done, i.files],
  };

  static GalaxyMap? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    List<GalaxySystem> list(final Object? v) => [
      if (v is List)
        for (final e in v) ?GalaxySystem.tryFromJson(e),
    ];
    return GalaxyMap(
      current: GalaxySystem.tryFromJson(json['current']),
      trail: list(json['trail']),
      visited: list(json['visited']),
      nearby: list(json['nearby']),
      importing: switch (json['importing']) {
        [final int done, final int files] => (done: done, files: files),
        _ => null,
      },
    );
  }
}

/// Well-known places, to find one's way at the scale of the galaxy.
const List<GalaxySystem> galaxyLandmarks = [
  GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
  GalaxySystem(
    name: 'Sagittarius A*',
    x: 25.21875,
    y: -20.90625,
    z: 25899.96875,
  ),
  GalaxySystem(name: 'Colonia', x: -9530.5, y: -910.28125, z: 19808.125),
  GalaxySystem(name: 'Beagle Point', x: -1111.5625, y: -134.21875, z: 65269.75),
];
