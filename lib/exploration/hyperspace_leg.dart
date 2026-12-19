import 'package:edna/carrier/carrier_tracker.dart' show CarrierJumpPlan;
import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/system_address.dart';
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalStartJumpEventRecord;

/// The FSD countdown that starts with the `StartJump` journal event.
const Duration hyperspaceCountdownDuration = Duration(seconds: 5);

/// The estimated time from `StartJump` to arrival, including the countdown.
const Duration hyperspaceJumpDuration = Duration(seconds: 18);

/// The course of a hyperspace jump, as far as the journal and galaxy map tell.
class HyperspaceLeg {
  const HyperspaceLeg({
    required this.startedAt,
    required this.destination,
    this.destinationAddress,
    this._destinationAddressKey,
    this.origin,
    this.originStarClass,
    this.distanceLy,
    this.starClass,
    this.taxi = false,
    this.carrier,
    this.itinerary = const [],
    this.nextDistanceLy,
    this.nextScoopable,
  });

  /// CarrierLocation names the target but has no coordinates. Only use
  /// the ship's plotted route for an exact match, never as the itinerary.
  factory HyperspaceLeg.aboard(
    DateTime at,
    CarrierJumpPlan plan,
    CarrierTransit carrier, {
    required NavRoute route,
    GalaxySystem? current,
    String? origin,
  }) {
    final address = parseSystemAddress(plan.address);
    final target = address == null
        ? null
        : route.stops.where((s) => s.address == address).firstOrNull;
    final to = target?.galaxySystem;
    return HyperspaceLeg(
      startedAt: at,
      destination: plan.system,
      destinationAddress: address,
      origin: current?.name ?? origin,
      distanceLy: address != null && address == current?.address
          ? 0
          : to == null
          ? null
          : current?.distanceTo(to),
      carrier: carrier,
    );
  }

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
    bool matchesTarget(final RouteStop stop) {
      final address = jump.systemAddress;
      return address != null && stop.address != null
          ? stop.address == address
          : stop.system == destination;
    }

    final stops = route.stops;
    final position = route.position;
    final originIndex =
        position >= 0 &&
            position < stops.length &&
            (fromName == null || stops[position].system == fromName)
        ? position
        : stops.indexWhere((stop) => stop.system == fromName);
    final arrivalIndex = originIndex + 1;
    final onRoute =
        arrivalIndex < stops.length && matchesTarget(stops[arrivalIndex]);
    final target = onRoute
        ? stops[arrivalIndex]
        : stops.where(matchesTarget).firstOrNull;
    final departure = originIndex < 0 ? null : stops[originIndex];
    final next = onRoute && arrivalIndex + 1 < stops.length
        ? stops[arrivalIndex + 1]
        : null;
    final from = current != null && current.name == fromName
        ? current
        : departure?.galaxySystem ?? _knownPosition(fromName, galaxy);
    final to = target?.galaxySystem ?? _knownPosition(destination, galaxy);
    final distance = from == null || to == null ? null : from.distanceTo(to);
    final starClass =
        _knownClass(jump.starClass) ?? _knownClass(target?.starClass);
    final nextPosition =
        next?.galaxySystem ?? _knownPosition(next?.system, galaxy);
    final nextDistance = to == null || nextPosition == null
        ? null
        : to.distanceTo(nextPosition);
    final nextClass = _knownClass(next?.starClass);
    return HyperspaceLeg(
      startedAt: jump.timestamp,
      origin: fromName ?? departure?.system,
      originStarClass: departure?.starClass,
      destination: destination,
      destinationAddress: jump.systemAddress ?? target?.address,
      distanceLy: distance?.isFinite == true ? distance : null,
      starClass: starClass,
      taxi: jump.taxi == true,
      itinerary: [if (onRoute) ...stops.skip(arrivalIndex)],
      nextDistanceLy: nextDistance?.isFinite == true ? nextDistance : null,
      nextScoopable: nextClass == null ? null : isScoopableStarClass(nextClass),
    );
  }

  /// The start of the FSD countdown, as recorded by the journal.
  final DateTime startedAt;

  /// The time left until a ship's jump arrives by [now], estimated with
  /// [hyperspaceJumpDuration]; zero once overdue.
  Duration timeLeft(final DateTime now) {
    final left = hyperspaceJumpDuration - now.difference(startedAt);
    return left.isNegative ? Duration.zero : left;
  }

  /// The system the jump started from, if known.
  final String? origin;

  /// The departure system's main star, if the plotted route names its class.
  final String? originStarClass;

  /// The destination of this jump, as given by `StartJump`.
  final String destination;

  /// Identifies the target even when it has been renamed or has a namesake.
  final int? destinationAddress;
  final String? _destinationAddressKey;
  String? get destinationAddressKey =>
      _destinationAddressKey ?? destinationAddress?.toString();

  /// The straight-line distance between the systems, if both positions are known.
  final double? distanceLy;

  /// The arrival star's class as written by the game.
  final String? starClass;

  static String? _knownClass(String? value) {
    final code = value?.trim();
    return code == null || code.isEmpty || code == 'Unknown' ? null : code;
  }

  /// The route may supply a stellar class missing from StartJump.
  String? get arrivalStarClass =>
      _knownClass(starClass) ?? _knownClass(itinerary.firstOrNull?.starClass);

  /// Whether this trip is in a taxi.
  final bool taxi;

  /// Present only during a confirmed ride on the commander's carrier.
  final CarrierTransit? carrier;

  /// The rest of the plotted route, starting at this jump's arrival system.
  final List<RouteStop> itinerary;

  /// Distance and fuel scoop availability on the leg after this one.
  final double? nextDistanceLy;
  final bool? nextScoopable;

  /// Whether the arrival star can be scooped, if its class is known.
  bool? get scoopable {
    final code = arrivalStarClass;
    return code == null ? null : isScoopableStarClass(code);
  }

  /// The active jump sent to clients.
  Map<String, Object?> toJson() => {
    'startedAt': startedAt.toIso8601String(),
    'origin': ?origin,
    'originStarClass': ?originStarClass,
    'destination': destination,
    'destinationAddress': ?systemAddressJson(
      destinationAddress,
      _destinationAddressKey,
    ),
    'distanceLy': ?distanceLy,
    'starClass': ?starClass,
    if (taxi) 'taxi': true,
    'carrier': ?carrier?.toJson(),
    if (itinerary.isNotEmpty)
      'itinerary': [for (final stop in itinerary) stop.toJson()],
    'nextDistanceLy': ?nextDistanceLy,
    'nextScoopable': ?nextScoopable,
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
    final nextDistance = json['nextDistanceLy'];
    final itinerary = json['itinerary'];
    final address = json['destinationAddress'];
    return HyperspaceLeg(
      startedAt: startedAt,
      origin: json['origin'] is String ? json['origin'] as String : null,
      originStarClass: json['originStarClass'] is String
          ? json['originStarClass'] as String
          : null,
      destination: json['destination'] as String,
      destinationAddress: parseSystemAddress(address),
      destinationAddressKey: address is String ? address : null,
      distanceLy: distance is num && distance.isFinite
          ? distance.toDouble()
          : null,
      starClass: json['starClass'] is String
          ? json['starClass'] as String
          : null,
      taxi: json['taxi'] == true,
      carrier: CarrierTransit.tryFromJson(json['carrier']),
      itinerary: [
        if (itinerary is List)
          for (final stop in itinerary)
            if (stop is String)
              RouteStop(system: stop)
            else
              ?RouteStop.tryFromJson(stop),
      ],
      nextDistanceLy: nextDistance is num && nextDistance.isFinite
          ? nextDistance.toDouble()
          : null,
      nextScoopable: json['nextScoopable'] is bool
          ? json['nextScoopable'] as bool
          : null,
    );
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
