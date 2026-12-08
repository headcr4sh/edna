import 'dart:math' as math;

/// One system of a plotted route.
final class RouteStop {
  const RouteStop({
    required this.system,
    this.address,
    this.x,
    this.y,
    this.z,
    this.starClass,
  });

  final String system;
  final int? address;
  final double? x;
  final double? y;
  final double? z;

  /// The class of the main star as the game names it: `K`, `M`, `DA`, `N`,
  /// `TTS`, `M_RedGiant`, ...
  final String? starClass;

  bool get hasPosition => x != null && y != null && z != null;

  /// Whether fuel can be scooped at the main star: classes K, G, B, F, O, A
  /// and M, giants and supergiants of them included ("KGBFOAM").
  bool get scoopable => isScoopableStarClass(starClass);

  /// The distance to [other] in light years, `null` without positions.
  double? distanceTo(final RouteStop other) {
    if (!hasPosition || !other.hasPosition) return null;
    final dx = x! - other.x!, dy = y! - other.y!, dz = z! - other.z!;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  Map<String, Object?> toJson() => {
    'system': system,
    'address': ?address,
    if (hasPosition) 'pos': [x, y, z],
    'class': ?starClass,
  };

  static RouteStop? tryFromJson(final Object? json) {
    if (json is! Map || json['system'] is! String) return null;
    final pos = json['pos'];
    final xyz = pos is List && pos.length == 3 && pos.every((v) => v is num)
        ? [for (final v in pos) (v as num).toDouble()]
        : null;
    return RouteStop(
      system: json['system'] as String,
      address: json['address'] is int ? json['address'] as int : null,
      x: xyz?[0],
      y: xyz?[1],
      z: xyz?[2],
      starClass: json['class'] is String ? json['class'] as String : null,
    );
  }

  /// A stop of `NavRoute.json` (or the `Route` of the `NavRoute` event).
  static RouteStop? fromJournal(final Object? json) {
    if (json is! Map || json['StarSystem'] is! String) return null;
    final pos = json['StarPos'];
    final xyz = pos is List && pos.length == 3 && pos.every((v) => v is num)
        ? [for (final v in pos) (v as num).toDouble()]
        : null;
    return RouteStop(
      system: json['StarSystem'] as String,
      address: json['SystemAddress'] is int
          ? json['SystemAddress'] as int
          : null,
      x: xyz?[0],
      y: xyz?[1],
      z: xyz?[2],
      starClass: json['StarClass'] is String
          ? json['StarClass'] as String
          : null,
    );
  }
}

/// Whether fuel can be scooped at a main star of [starClass], see
/// [RouteStop.scoopable].
bool isScoopableStarClass(final String? starClass) {
  if (starClass == null || starClass.isEmpty) return false;
  const scoopable = 'KGBFOAM';
  final first = starClass[0];
  if (!scoopable.contains(first)) return false;
  // `K`, or `K_OrangeGiant` - not `AEBE` (Herbig Ae/Be) and the like.
  return starClass.length == 1 || starClass[1] == '_';
}

/// The route the player plotted, and where on it they are.
final class NavRoute {
  const NavRoute({this.stops = const [], this.position = 0});

  /// The systems of the route, the one it was plotted from first.
  final List<RouteStop> stops;

  /// The index in [stops] of the system the player is in; `-1` if they left
  /// the route.
  final int position;

  bool get isEmpty => stops.length < 2;

  /// Whether the player reached the end of the route.
  bool get arrived => !isEmpty && position == stops.length - 1;

  /// The systems still ahead, the next first.
  List<RouteStop> get ahead =>
      position < 0 ? stops.sublist(1) : stops.sublist(position + 1);

  int get jumpsLeft => ahead.length;

  RouteStop? get destination => isEmpty ? null : stops.last;

  /// The light years still ahead along the route, `null` if a position is
  /// unknown.
  double? get distanceLeft {
    var from = position < 0 ? null : stops[position];
    var sum = 0.0;
    for (final stop in ahead) {
      if (from != null) {
        final d = from.distanceTo(stop);
        if (d == null) return null;
        sum += d;
      }
      from = stop;
    }
    return sum;
  }

  /// How many of the next jumps come before a star to scoop at: `0` if the
  /// next system has one, [jumpsLeft] if none ahead has.
  int get jumpsToScoopable {
    final next = ahead;
    final i = next.indexWhere((s) => s.scoopable);
    return i < 0 ? next.length : i;
  }

  Map<String, Object?> toJson() => {
    'stops': [for (final s in stops) s.toJson()],
    'position': position,
  };

  static NavRoute? tryFromJson(final Object? json) {
    if (json is! Map || json['stops'] is! List) return null;
    final stops = [
      for (final s in json['stops'] as List) ?RouteStop.tryFromJson(s),
    ];
    final position = json['position'] is int ? json['position'] as int : 0;
    return NavRoute(
      stops: stops,
      position: position.clamp(-1, stops.isEmpty ? 0 : stops.length - 1),
    );
  }
}

/// Folds the journal into the [NavRoute]: `NavRoute` (with `NavRoute.json`)
/// plots it, `NavRouteClear` clears it, jumps move the player along it.
class NavRouteTracker {
  NavRoute _route = const NavRoute();
  NavRoute get route => _route;

  void clear() => _route = const NavRoute();

  /// Takes the journal event [json] (with the content of its companion file)
  /// into account; returns whether the route changed.
  bool apply(
    final Map<String, dynamic> json, {
    final Map<String, dynamic>? companion,
  }) {
    switch (json['event']) {
      case 'NavRoute':
        // The route is in `NavRoute.json`; newer games put it into the event
        // as well.
        final raw = json['Route'] is List
            ? json['Route'] as List
            : companion?['Route'] is List
            ? companion!['Route'] as List
            : null;
        if (raw == null) return false;
        final stops = [for (final s in raw) ?RouteStop.fromJournal(s)];
        _route = NavRoute(stops: stops);
        return true;
      case 'NavRouteClear':
        if (_route.stops.isEmpty) return false;
        _route = const NavRoute();
        return true;
      case 'FSDJump' || 'CarrierJump' || 'Location':
        if (_route.isEmpty) return false;
        final address = json['SystemAddress'];
        final name = json['StarSystem'];
        final index = _route.stops.indexWhere(
          (s) => address is int && s.address != null
              ? s.address == address
              : s.system == name,
        );
        if (index == _route.position) return false;
        _route = NavRoute(stops: _route.stops, position: index);
        return true;
    }
    return false;
  }
}
