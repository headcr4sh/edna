import 'dart:convert' show jsonEncode;

import 'package:edna/galaxy_map/nav_route.dart' show NavRoute;
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

/// Publishes the active route in this process. The journal and paired or
/// overlay connections feed the same signal.
final class NavRouteService {
  NavRouteService._();

  static final instance = NavRouteService._();

  final _route = ValueNotifier(const NavRoute());
  String _json = jsonEncode(const NavRoute().toJson());

  ValueListenable<NavRoute> get route => _route;

  /// Publishes a new plot or progress along it. Returns whether it changed.
  bool publish(final NavRoute route) {
    final json = jsonEncode(route.toJson());
    if (json == _json) return false;
    _json = json;
    _route.value = route;
    return true;
  }

  /// Takes the latest snapshot from another process. A null clears the route.
  void applySnapshot(final Object? json) =>
      publish(NavRoute.tryFromJson(json) ?? const NavRoute());
}
