/// The ships and stored modules of the commander: what the journal (see
/// `FleetManifest`) and the Frontier Companion API say, combined.
library;

import 'package:edna/fleet/fleet_manifest.dart';
import 'package:edna/fleet/sourced.dart';
import 'package:edna/frontier/capi_model.dart' show CapiShip;

bool _sameText(final String a, final String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// Where a ship is: flown by the commander, or stored in a system.
final class ShipPlace {
  const ShipPlace({
    this.system,
    this.station,
    this.address,
    this.current = false,
  });

  final String? system;

  /// Not told by the journal for ships stored elsewhere.
  final String? station;
  final String? address;

  /// Whether the commander flies it.
  final bool current;

  /// Whether both tell the same, as far as both tell something.
  static bool same(final ShipPlace a, final ShipPlace b) {
    if (a.current || b.current) return a.current == b.current;
    bool agree(final String? a, final String? b) =>
        a == null || b == null || _sameText(a, b);
    return agree(a.system, b.system) && agree(a.station, b.station);
  }

  Map<String, Object?> toJson() => {
    'system': ?system,
    'station': ?station,
    'address': ?address,
    if (current) 'current': true,
  };

  static ShipPlace? tryFromJson(final Object? json) => json is Map
      ? ShipPlace(
          system: json['system'] as String?,
          station: json['station'] as String?,
          address: json['address'] as String?,
          current: json['current'] == true,
        )
      : null;
}

/// One ship of the commander, as both sources tell.
final class OwnedShip {
  const OwnedShip({
    required this.id,
    required this.type,
    this.name = const Sourced(),
    this.ident,
    this.place = const Sourced(),
    this.value = const Sourced(),
    this.current = false,
    this.hot = false,
    this.transferSeconds,
    this.inTransit = false,
    this.arrives,
    this.unlistedAt,
    this.fitted = false,
  });

  final int id;

  /// The game's name of the type, see `shipTypeName`.
  final String type;
  final Sourced<String> name;
  final String? ident;
  final Sourced<ShipPlace> place;

  /// The two count differently (Frontier with the cargo, for one): shown is
  /// the newer, but that they differ is no contradiction.
  final Sourced<int> value;

  /// Whether the commander flies it.
  final bool current;

  /// Whether there are bounties on it; only the journal tells.
  final bool hot;

  /// How long it takes to be brought to the shipyard visited last.
  final int? transferSeconds;

  /// On its way, without the journal telling until when.
  final bool inTransit;

  /// When it arrives at [place], or did.
  final DateTime? arrives;

  /// When Frontier did not list the ship although the journal, before that,
  /// had it: sold on another machine, for one.
  final DateTime? unlistedAt;

  /// Whether the journal told its modules, see `ShipTracker.loadoutOf`.
  final bool fitted;

  bool travelling(final DateTime now) =>
      arrives == null ? inTransit : arrives!.isAfter(now);

  String? get system => place.shown?.system;

  /// The station; of the other source if the newer names only the system.
  String? get station => _fill((p) => p.station);
  String? get address => _fill((p) => p.address);

  String? _fill(final String? Function(ShipPlace place) of) {
    final shown = place.shown;
    if (shown == null) return null;
    for (final p in [shown, ?place.journal, ?place.frontier]) {
      if (p.system case final system?
          when shown.system != null && _sameText(system, shown.system!)) {
        if (of(p) case final value?) return value;
      }
    }
    return null;
  }

  /// What the journal says otherwise than Frontier's newer answer.
  String? get contradictedName => name.contradicted(_sameText);
  ShipPlace? get contradictedPlace => place.contradicted(ShipPlace.same);

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'name': name.toJson((v) => v),
    'ident': ?ident,
    'place': place.toJson((v) => v.toJson()),
    'value': value.toJson((v) => v),
    if (current) 'current': true,
    if (hot) 'hot': true,
    'transferSeconds': ?transferSeconds,
    if (inTransit) 'inTransit': true,
    'arrives': ?arrives?.toUtc().toIso8601String(),
    'unlistedAt': ?unlistedAt?.toUtc().toIso8601String(),
    if (fitted) 'fitted': true,
  };

  static OwnedShip? tryFromJson(final Object? json) {
    if (json is! Map || json['id'] is! int || json['type'] is! String) {
      return null;
    }
    return OwnedShip(
      id: json['id'] as int,
      type: json['type'] as String,
      name: Sourced.fromJson(json['name'], (v) => v is String ? v : null),
      ident: json['ident'] as String?,
      place: Sourced.fromJson(json['place'], ShipPlace.tryFromJson),
      value: Sourced.fromJson(json['value'], (v) => v is int ? v : null),
      current: json['current'] == true,
      hot: json['hot'] == true,
      transferSeconds: json['transferSeconds'] as int?,
      inTransit: json['inTransit'] == true,
      arrives: DateTime.tryParse('${json['arrives']}'),
      unlistedAt: DateTime.tryParse('${json['unlistedAt']}'),
      fitted: json['fitted'] == true,
    );
  }
}

/// A module in storage; only the journal tells.
final class StoredModule {
  const StoredModule({
    required this.name,
    this.system,
    this.station,
    this.value,
    this.hot = false,
    this.engineered = false,
    this.inTransit = false,
  });

  final String name;
  final String? system;
  final String? station;
  final int? value;
  final bool hot;
  final bool engineered;
  final bool inTransit;

  Map<String, dynamic> toJson() => {
    'name': name,
    'system': ?system,
    'station': ?station,
    'value': ?value,
    if (hot) 'hot': true,
    if (engineered) 'engineered': true,
    if (inTransit) 'inTransit': true,
  };

  static StoredModule? tryFromJson(final Object? j) {
    if (j is! Map || j['name'] is! String) return null;
    return StoredModule(
      name: j['name'] as String,
      system: j['system'] as String?,
      station: j['station'] as String?,
      value: (j['value'] as num?)?.toInt(),
      hot: j['hot'] == true,
      engineered: j['engineered'] == true,
      inTransit: j['inTransit'] == true,
    );
  }
}

/// Everything the commander owns of it - the `fleet` state section.
final class Fleet {
  const Fleet({this.ships = const [], this.modules = const []});

  /// The ship flown first, then by value.
  final List<OwnedShip> ships;
  final List<StoredModule> modules;

  bool get isEmpty => ships.isEmpty && modules.isEmpty;

  /// The [journal] and what Frontier answered at [frontierAt], both of the
  /// same commander. The modules of the ships [fitted] are known.
  factory Fleet.combine({
    final FleetManifest? journal,
    final List<CapiShip> frontier = const [],
    final DateTime? frontierAt,
    final Set<int> fitted = const {},
  }) {
    final told = {
      for (final s in journal?.ships ?? const <JournalShip>[]) s.id: s,
    };
    final listed = {for (final s in frontier) s.id: s};
    // An answer without any ship is none: every commander has one.
    final at = listed.isEmpty ? null : frontierAt;
    final active = journal?.active;
    final flown = listed.values.where((s) => s.current).firstOrNull;
    // Frontier's, unless the journal told since that the commander flies
    // another one or stored it.
    final stored = told[flown?.id];
    final current =
        flown != null &&
            (active == null || Sourced.isNewer(at, active.at)) &&
            (stored == null || Sourced.isNewer(at, journal!.placedAt(stored)))
        ? flown.id
        : active?.id;

    final ships = <OwnedShip>[];
    for (final id in {...told.keys, ...listed.keys}) {
      final j = told[id];
      final f = listed[id];
      if (j == null && journal != null && journal.goneSince(id, at)) continue;
      final type = f?.type ?? j!.type;
      if (type.isEmpty) continue;
      // Aboard the own carrier, for both: only its position counts, which
      // Frontier may tell as of when the ship was put there.
      final aboard =
          j != null &&
          f?.station != null &&
          journal!.isAboard(j) &&
          journal.isCallsign(f!.station!);
      ships.add(
        OwnedShip(
          id: id,
          type: type,
          name: Sourced(
            journal: j?.name,
            journalAt: j?.at,
            frontier: f?.name,
            frontierAt: at,
          ),
          ident: j?.ident ?? f?.ident,
          place: Sourced(
            journal: j == null ? null : journal!.placeOf(j),
            journalAt: j == null ? null : journal!.placedAt(j),
            frontier:
                f == null ||
                    aboard ||
                    f.system == null && !(f.current && id == current)
                ? null
                : ShipPlace(
                    system: f.system,
                    station: f.station,
                    // Flown then, but the journal knows of another since.
                    current: f.current && id == current,
                  ),
            frontierAt: at,
          ),
          value: Sourced(
            journal: j?.value,
            journalAt: j?.at,
            frontier: f?.value,
            frontierAt: at,
          ),
          current: id == current,
          hot: j?.hot ?? false,
          transferSeconds: j?.transferSeconds,
          inTransit: j?.inTransit ?? false,
          arrives: j?.arrives,
          fitted: fitted.contains(id),
          unlistedAt: j != null && f == null && Sourced.isNewer(at, j.at)
              ? at
              : null,
        ),
      );
    }
    ships.sort((a, b) {
      if (a.current != b.current) return a.current ? -1 : 1;
      final byValue = (b.value.shown ?? 0).compareTo(a.value.shown ?? 0);
      return byValue != 0 ? byValue : a.id.compareTo(b.id);
    });
    return Fleet(ships: ships, modules: journal?.modules ?? const []);
  }

  Map<String, dynamic> toJson() => {
    'ships': [for (final s in ships) s.toJson()],
    'modules': [for (final m in modules) m.toJson()],
  };

  static Fleet? tryFromJson(final Object? j) {
    if (j is! Map) return null;
    return Fleet(
      ships: [
        if (j['ships'] case final List<Object?> ships)
          for (final s in ships) ?OwnedShip.tryFromJson(s),
      ],
      modules: [
        if (j['modules'] case final List<Object?> modules)
          for (final m in modules) ?StoredModule.tryFromJson(m),
      ],
    );
  }
}
