import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/nav_route.dart'
    show NavRoute, NavRouteTracker, RouteStop;
import 'package:edna/galaxy_map/nav_route_service.dart' show NavRouteService;
import 'package:edna/network/state_sections.dart' show StateSection;
import 'package:edna/status/session/session_part.dart';

/// The route the player plotted in the game, see [NavRouteTracker]: from the
/// journal and `NavRoute.json`, and from the server on clients.
class RoutePart extends SessionPart {
  RoutePart(super.host, {required this._position});

  /// Where the journal says the player is.
  final GalaxySystem? Function() _position;

  final _tracker = NavRouteTracker();

  /// What `NavRoute.json` said while the journal was still caught up on.
  List<RouteStop>? _pendingFile;

  NavRoute get route => NavRouteService.instance.route.value;

  /// The route as the journal read here tells it.
  NavRoute get tracked => _tracker.route;

  @override
  late final sections = [
    StateSection(
      name: 'route',
      produce: () => route.isEmpty ? null : route.toJson(),
      apply: NavRouteService.instance.applySnapshot,
    ),
  ];

  @override
  void clear() {
    _tracker.clear();
    _pendingFile = null;
    _show();
  }

  @override
  Object? toCheckpoint() => tracked.toJson();

  @override
  void resume(final Object? json) {
    _tracker.restore(json);
    _show();
  }

  bool apply(
    final Map<String, dynamic> json, {
    final Map<String, dynamic>? companion,
  }) {
    if (!_tracker.apply(json, companion: companion)) return false;
    host.publish(this, _show);
    return true;
  }

  bool _show() => NavRouteService.instance.publish(_tracker.route);

  /// Publishes a fresh `NavRoute.json` snapshot, including file removal.
  void setFile(final List<RouteStop> stops) {
    if (host.isLoading) {
      _pendingFile = stops;
    } else if (_applyFile(stops)) {
      host.notifyListeners();
    }
  }

  bool _applyFile(final List<RouteStop> stops) {
    final current = _position();
    _tracker.setStops(stops, address: current?.address, name: current?.name);
    return _show();
  }

  void applyPendingFile() {
    if (_pendingFile case final stops?) {
      _pendingFile = null;
      _applyFile(stops);
    }
  }
}
