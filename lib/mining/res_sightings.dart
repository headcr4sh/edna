import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem, JumpLog;
import 'package:edna/mining/edtools_res.dart' show ResKind, ResList, ResSystem;

/// The kinds of RES by the symbol the game names their signals with, e.g.
/// `Resource Extraction Site [High]`.
const resSignalKinds = {
  r'$MULTIPLAYER_SCENARIO14_TITLE;': ResKind.medium,
  r'$MULTIPLAYER_SCENARIO77_TITLE;': ResKind.low,
  r'$MULTIPLAYER_SCENARIO78_TITLE;': ResKind.high,
  r'$MULTIPLAYER_SCENARIO79_TITLE;': ResKind.hazardous,
};

/// A RES the journal told of: its signal in a system (`FSSSignalDiscovered`)
/// or - once the player dropped into it - its ring (`SupercruiseExit`).
final class ResSighting {
  const ResSighting({
    required this.address,
    required this.kind,
    required this.seen,
    this.ring,
    this.name,
    this.x,
    this.y,
    this.z,
  });

  final int address;
  final ResKind kind;

  /// The ring the RES is in, as the game names it (`Kuang 4 A Ring`); `null`
  /// while the player has not been there.
  final String? ring;

  /// The system's name and place, once a jump into it told them.
  final String? name;
  final double? x, y, z;

  /// When the journal told of it last.
  final DateTime seen;

  /// What tells one sighting from another.
  (int, ResKind, String) get key => (address, kind, ring ?? '');

  /// Where the system is, `null` while not known.
  GalaxySystem? get system =>
      name == null || x == null || y == null || z == null
      ? null
      : GalaxySystem(name: name!, x: x!, y: y!, z: z!, address: address);

  /// The ring without the name of the system: `4 A Ring`.
  String? get shortRing {
    final r = ring, n = name;
    if (r == null || n == null || !r.startsWith('$n ')) return r;
    return r.substring(n.length + 1);
  }

  ResSighting copyWith({final DateTime? seen, final GalaxySystem? system}) =>
      ResSighting(
        address: address,
        kind: kind,
        ring: ring,
        name: system?.name ?? name,
        x: system?.x ?? x,
        y: system?.y ?? y,
        z: system?.z ?? z,
        seen: seen ?? this.seen,
      );

  Map<String, Object?> toJson() => {
    'address': address,
    'kind': kind.name,
    'ring': ?ring,
    'name': ?name,
    'x': ?x,
    'y': ?y,
    'z': ?z,
    'seen': seen.toUtc().toIso8601String(),
  };

  static ResSighting? tryFromJson(final Object? j) {
    if (j is! Map || j['address'] is! int) return null;
    final kind = ResKind.values.asNameMap()[j['kind']];
    final seen = DateTime.tryParse('${j['seen']}');
    if (kind == null || seen == null) return null;
    double? d(final Object? v) => v is num ? v.toDouble() : null;
    return ResSighting(
      address: j['address'] as int,
      kind: kind,
      ring: j['ring'] is String ? j['ring'] as String : null,
      name: j['name'] is String ? j['name'] as String : null,
      x: d(j['x']),
      y: d(j['y']),
      z: d(j['z']),
      seen: seen,
    );
  }
}

/// Collects the RES the journal tells of. The signals of a system can be
/// written before the jump into it: what they lack - the name and place of
/// the system - the jump adds when it comes.
class ResSightingTracker {
  final Map<(int, ResKind, String), ResSighting> _known = {};

  /// The systems the player jumped to, by address: where they are.
  final Map<int, GalaxySystem> _systems = {};

  /// The kind of RES the player dropped into, until `SupercruiseExit` tells
  /// its ring. The journal import keeps it with its place in the journal: a
  /// drop and its exit may be read in different passes.
  ResKind? dropped;

  List<ResSighting> get sightings => List.unmodifiable(_known.values);

  /// Adds what a database remembers: the later time of the two, and the
  /// system from whichever knows it.
  void load(final Iterable<ResSighting> sightings) {
    for (final s in sightings) {
      final mine = _known[s.key];
      _known[s.key] = mine == null
          ? s
          : mine.copyWith(
              seen: mine.seen.isBefore(s.seen) ? s.seen : mine.seen,
              system: mine.system ?? s.system,
            );
    }
  }

  /// What the sightings of the database do not tell.
  Map<String, Object?> toJson() => {
    'dropped': ?dropped?.name,
    'systems': [for (final s in _systems.values) s.toJson()],
  };

  void restore(final Object? json) {
    final saved = json! as Map;
    dropped = ResKind.values.asNameMap()[saved['dropped']];
    _systems.clear();
    for (final s in saved['systems'] as List) {
      final system = GalaxySystem.tryFromJson(s)!;
      _systems[system.address!] = system;
    }
  }

  void clear() {
    _known.clear();
    _systems.clear();
    dropped = null;
  }

  /// Takes the journal event [json] into account; returns the sightings it
  /// added or changed.
  List<ResSighting> apply(final Map<String, dynamic> json) {
    late final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    switch (json['event']) {
      case 'FSDJump' || 'CarrierJump' || 'Location':
        final system = JumpLog.systemOf(json);
        if (system?.address case final address?) {
          _systems[address] = system!;
          return [
            for (final s in _known.values.toList())
              if (s.address == address && s.system == null)
                _put(s.copyWith(system: system)),
          ];
        }
      case 'FSSSignalDiscovered':
        final kind = resSignalKinds[json['SignalName']];
        final address = json['SystemAddress'];
        if (kind == null || address is! int || at == null) break;
        return [_see(address, kind, null, json['StarSystem'], at)];
      case 'SupercruiseDestinationDrop':
        dropped = resSignalKinds[json['Type']];
      case 'SupercruiseExit':
        final kind = dropped;
        dropped = null;
        final address = json['SystemAddress'];
        final ring = json['Body'];
        if (kind == null ||
            address is! int ||
            at == null ||
            json['BodyType'] != 'PlanetaryRing' ||
            ring is! String) {
          break;
        }
        return [_see(address, kind, ring, json['StarSystem'], at)];
      case 'SupercruiseEntry':
        dropped = null;
    }
    return const [];
  }

  ResSighting _see(
    final int address,
    final ResKind kind,
    final String? ring,
    final Object? name,
    final DateTime at,
  ) {
    final system = _systems[address];
    final old = _known[(address, kind, ring ?? '')];
    return _put(
      ResSighting(
        address: address,
        kind: kind,
        ring: ring,
        name: system?.name ?? (name is String ? name : old?.name),
        x: system?.x ?? old?.x,
        y: system?.y ?? old?.y,
        z: system?.z ?? old?.z,
        seen: old != null && old.seen.isAfter(at) ? old.seen : at,
      ),
    );
  }

  ResSighting _put(final ResSighting s) => _known[s.key] = s;
}

/// [list] with what the journal told: in a system the journal knows RES of,
/// those are its RES - the list's notes stay - and systems the list lacks
/// are added, once their place is known.
ResList withSightings(final ResList list, final List<ResSighting> sightings) {
  final byAddress = <int, List<ResSighting>>{};
  for (final s in sightings) {
    (byAddress[s.address] ??= []).add(s);
  }
  final journal = <String, ResSystem>{};
  for (final seen in byAddress.values) {
    final at = seen.map((s) => s.system).nonNulls.firstOrNull;
    if (at == null) continue;
    final sites = <ResKind, List<(String, int?)>>{};
    for (final s in seen) {
      final rings = sites[s.kind] ??= [];
      if (s.shortRing case final ring?) rings.add((ring, null));
    }
    for (final rings in sites.values) {
      rings.sort((a, b) => a.$1.compareTo(b.$1));
    }
    journal[at.name.toLowerCase()] = ResSystem(
      name: at.name,
      x: at.x,
      y: at.y,
      z: at.z,
      sites: {for (final kind in ResKind.values) kind: ?sites[kind]},
      fromJournal: true,
    );
  }
  if (journal.isEmpty) return list;
  return ResList(
    updated: list.updated,
    systems: [
      for (final s in list.systems)
        if (journal.remove(s.name.toLowerCase()) case final mine?)
          ResSystem(
            name: mine.name,
            x: mine.x,
            y: mine.y,
            z: mine.z,
            sites: mine.sites,
            notes: s.notes,
            fromJournal: true,
          )
        else
          s,
      ...journal.values,
    ],
  );
}
