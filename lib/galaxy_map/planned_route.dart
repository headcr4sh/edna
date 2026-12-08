/// A stop of a route plotted at Spansh.
class PlannedWaypoint {
  const PlannedWaypoint({
    required this.system,
    this.jumps = 0,
    this.neutron = false,
    this.distanceLeft,
  });

  final String system;

  /// How many jumps it takes from the waypoint before.
  final int jumps;

  /// Whether the waypoint is a neutron star to supercharge at.
  final bool neutron;
  final double? distanceLeft;

  Map<String, Object?> toJson() => {
    's': system,
    if (jumps != 0) 'j': jumps,
    if (neutron) 'n': true,
    'd': ?distanceLeft,
  };

  static PlannedWaypoint? tryFromJson(final Object? json) {
    if (json is! Map || json['s'] is! String) return null;
    return PlannedWaypoint(
      system: json['s'] as String,
      jumps: (json['j'] as num?)?.toInt() ?? 0,
      neutron: json['n'] == true,
      distanceLeft: (json['d'] as num?)?.toDouble(),
    );
  }
}

/// A route plotted at Spansh and how far the player came along it.
class PlannedRoute {
  const PlannedRoute({
    this.waypoints = const [],
    this.position = 0,
    this.deviated = false,
    this.range,
    this.efficiency,
    this.totalJumps,
  });

  /// The waypoints, the system the route starts at first.
  final List<PlannedWaypoint> waypoints;

  /// The index of the last waypoint the player reached.
  final int position;

  /// Whether the player is in a system which is not on the route; the next
  /// waypoint is still the one after [position].
  final bool deviated;
  final double? range;
  final int? efficiency;

  /// The jumps of the whole route.
  final int? totalJumps;

  bool get isEmpty => waypoints.length < 2;
  bool get arrived => !isEmpty && position >= waypoints.length - 1;

  /// The waypoint to head for, `null` if there is none or it was reached.
  PlannedWaypoint? get next =>
      isEmpty || arrived ? null : waypoints[position + 1];

  PlannedWaypoint? get destination => isEmpty ? null : waypoints.last;

  /// The waypoints still ahead, the next first.
  List<PlannedWaypoint> get ahead =>
      isEmpty ? const [] : waypoints.sublist(position + 1);

  int get jumpsLeft => ahead.fold(0, (a, w) => a + w.jumps);

  PlannedRoute moved(final int position, {required final bool deviated}) =>
      PlannedRoute(
        waypoints: waypoints,
        position: position,
        deviated: deviated,
        range: range,
        efficiency: efficiency,
        totalJumps: totalJumps,
      );

  Map<String, Object?> toJson() => {
    'w': [for (final w in waypoints) w.toJson()],
    'p': position,
    if (deviated) 'v': true,
    'r': ?range,
    'e': ?efficiency,
    't': ?totalJumps,
  };

  static PlannedRoute? tryFromJson(final Object? json) {
    if (json is! Map || json['w'] is! List) return null;
    return PlannedRoute(
      waypoints: [
        for (final w in json['w'] as List)
          if (PlannedWaypoint.tryFromJson(w) case final x?) x,
      ],
      position: (json['p'] as num?)?.toInt() ?? 0,
      deviated: json['v'] == true,
      range: (json['r'] as num?)?.toDouble(),
      efficiency: (json['e'] as num?)?.toInt(),
      totalJumps: (json['t'] as num?)?.toInt(),
    );
  }

  /// The route of the answer of Spansh's neutron plotter (its `result`).
  static PlannedRoute? fromSpansh(
    final Object? result, {
    final double? range,
    final int? efficiency,
  }) {
    if (result is! Map || result['system_jumps'] is! List) return null;
    final waypoints = [
      for (final j in result['system_jumps'] as List)
        if (j is Map && j['system'] is String)
          PlannedWaypoint(
            system: j['system'] as String,
            jumps: (j['jumps'] as num?)?.toInt() ?? 0,
            neutron: j['neutron_star'] == true,
            distanceLeft: (j['distance_left'] as num?)?.toDouble(),
          ),
    ];
    return PlannedRoute(
      waypoints: waypoints,
      range: range,
      efficiency: efficiency,
      totalJumps: (result['total_jumps'] as num?)?.toInt(),
    );
  }
}

/// Keeps the plotted route and moves along it with the player's jumps.
class PlannedRouteTracker {
  PlannedRoute _route = const PlannedRoute();
  PlannedRoute get route => _route;

  void clear() => _route = const PlannedRoute();

  void set(final PlannedRoute route) => _route = route;

  /// Takes the journal event [json] into account, returns whether the route
  /// changed. Jumping to a waypoint ahead - also past some - moves on to it;
  /// jumping back to one before moves back; any other system is a deviation.
  bool apply(final Map<String, dynamic> json) {
    final event = json['event'];
    if (_route.isEmpty ||
        (event != 'FSDJump' && event != 'CarrierJump' && event != 'Location')) {
      return false;
    }
    final system = json['StarSystem'];
    if (system is! String) return false;
    final list = _route.waypoints;
    // The waypoint nearest ahead of the position wins when a system is on
    // the route twice.
    var found = -1;
    for (var i = _route.position; i < list.length; i++) {
      if (list[i].system == system) {
        found = i;
        break;
      }
    }
    if (found < 0) {
      found = list.indexWhere((w) => w.system == system);
    }
    final next = found >= 0
        ? _route.moved(found, deviated: false)
        : _route.moved(_route.position, deviated: true);
    final changed =
        next.position != _route.position || next.deviated != _route.deviated;
    _route = next;
    return changed;
  }
}

/// A request to the server about the planned route.
enum PlannerOp {
  /// Plot a route, params `to`, optionally `from`, `range`, `efficiency`.
  plot,

  /// Forget the plotted route.
  clear,

  /// Put the next waypoint on the clipboard of the machine the server runs on.
  copyNext,
}
