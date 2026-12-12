import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalStartJumpEventRecord;

/// The course of a hyperspace jump, as far as the journal and galaxy map tell.
class HyperspaceLeg {
  const HyperspaceLeg({
    required this.startedAt,
    required this.destination,
    this.origin,
    this.distanceLy,
    this.starClass,
    this.taxi = false,
  });

  /// Resolves the jump distance from the plotted route or known coordinates.
  static HyperspaceLeg? fromJournal(
    final PlayerJournalStartJumpEventRecord jump, {
    required final NavRoute route,
    final String? origin,
    final GalaxySystem? current,
    final GalaxyMap? galaxy,
  }) {
    final destination = jump.starSystem;
    if (destination == null || destination.isEmpty) return null;
    final fromName = origin ?? current?.name ?? galaxy?.current?.name;
    final target = route.stops.where((s) {
      final address = jump.systemAddress;
      return address != null && s.address != null
          ? s.address == address
          : s.system == destination;
    }).firstOrNull;
    final from = current != null && current.name == fromName
        ? current
        : _positionOf(
                route.stops.where((s) => s.system == fromName).firstOrNull,
              ) ??
              _knownPosition(fromName, galaxy);
    final to = _positionOf(target) ?? _knownPosition(destination, galaxy);
    final distance = from == null || to == null ? null : from.distanceTo(to);
    final starClass = (jump.starClass ?? target?.starClass)?.trim();
    return HyperspaceLeg(
      startedAt: jump.timestamp,
      origin: fromName,
      destination: destination,
      distanceLy: distance?.isFinite == true ? distance : null,
      starClass: starClass?.isNotEmpty == true ? starClass : null,
      taxi: jump.taxi == true,
    );
  }

  /// The start of the FSD countdown, as recorded by the journal.
  final DateTime startedAt;

  /// The system the jump started from, if known.
  final String? origin;

  /// The destination of this jump, as given by `StartJump`.
  final String destination;

  /// The straight-line distance between the systems, if both positions are known.
  final double? distanceLy;

  /// The arrival star's class as written by the game.
  final String? starClass;

  /// Whether this trip is in a taxi.
  final bool taxi;

  /// Whether the arrival star can be scooped, if its class is known.
  bool? get scoopable =>
      starClass == null ? null : isScoopableStarClass(starClass);

  /// The active jump sent to clients.
  Map<String, Object?> toJson() => {
    'startedAt': startedAt.toIso8601String(),
    'origin': ?origin,
    'destination': destination,
    'distanceLy': ?distanceLy,
    'starClass': ?starClass,
    if (taxi) 'taxi': true,
  };

  /// Restores an active jump sent by the server.
  static HyperspaceLeg? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['startedAt'] is! String ||
        json['destination'] is! String) {
      return null;
    }
    final startedAt = DateTime.tryParse(json['startedAt'] as String);
    if (startedAt == null) return null;
    final distance = json['distanceLy'];
    return HyperspaceLeg(
      startedAt: startedAt,
      origin: json['origin'] is String ? json['origin'] as String : null,
      destination: json['destination'] as String,
      distanceLy: distance is num && distance.isFinite
          ? distance.toDouble()
          : null,
      starClass: json['starClass'] is String
          ? json['starClass'] as String
          : null,
      taxi: json['taxi'] == true,
    );
  }

  static GalaxySystem? _positionOf(final RouteStop? stop) {
    if (stop == null || !stop.hasPosition) return null;
    return GalaxySystem(name: stop.system, x: stop.x!, y: stop.y!, z: stop.z!);
  }

  static GalaxySystem? _knownPosition(
    final String? name,
    final GalaxyMap? map,
  ) {
    if (name == null || map == null) return null;
    if (map.current?.name == name) return map.current;
    return map.nearby.where((s) => s.name == name).firstOrNull ??
        map.trail.where((s) => s.name == name).firstOrNull ??
        map.visited.where((s) => s.name == name).firstOrNull;
  }
}
