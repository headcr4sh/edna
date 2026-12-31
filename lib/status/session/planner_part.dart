import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/planned_route.dart';
import 'package:edna/network/protocol.dart'
    show DataKind, PlannerRequestMessage;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/status/session/session_part.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

/// The route plotted at Spansh, advanced by the jumps of the player, see
/// [PlannedRouteTracker]. Kept where the journal is read; from the server on
/// clients.
class PlannerPart extends SessionPart {
  PlannerPart(super.host, {required this.here, required this.jumpRange});

  /// The system the player is in, and how far their ship jumps.
  final String? Function() here;
  final double? Function() jumpRange;

  final _tracker = PlannedRouteTracker();
  PlannedRoute get route => _block.value.route;

  /// Whether a route is being plotted, and why the last plot failed.
  bool get busy => _block.value.busy;
  String? get error => _block.value.error;

  final _block = SharedBlock<({PlannedRoute route, bool busy, String? error})>(
    'plannedRoute',
    (route: const PlannedRoute(), busy: false, error: null),
    (v) => {
      'route': v.route.toJson(),
      if (v.busy) 'busy': true,
      'error': ?v.error,
    },
    (json) {
      final m = json is Map ? json : const {};
      return (
        route: PlannedRoute.tryFromJson(m['route']) ?? const PlannedRoute(),
        busy: m['busy'] == true,
        error: m['error'] is String ? m['error'] as String : null,
      );
    },
    isEmpty: (v) => v.route.isEmpty && !v.busy && v.error == null,
  );

  @override
  late final sections = [_block.section];

  @override
  void clear() {
    _tracker.clear();
    _block.clear();
  }

  /// Takes an event of the journal, returns whether the route went on.
  bool apply(final Map<String, dynamic> json) {
    if (!_tracker.apply(json)) return false;
    host.publish(this, () => _set(_tracker.route, error: error));
    return true;
  }

  void _set(
    final PlannedRoute route, {
    final bool busy = false,
    final String? error,
  }) => _block.update((route: route, busy: busy, error: error));

  /// Does what a request about the planned route asks, see `PlannerCommands`.
  Future<void> handle(final PlannerRequestMessage request) async {
    final p = request.params;
    switch (request.op) {
      case PlannerOp.clear:
        _tracker.clear();
        _set(const PlannedRoute());
      case PlannerOp.copyNext:
        final next = _tracker.route.next?.system;
        if (next != null) await Clipboard.setData(ClipboardData(text: next));
        return;
      case PlannerOp.plot:
        final to = '${p['to'] ?? ''}'.trim();
        final from = '${p['from'] ?? here() ?? ''}'.trim();
        final range = (p['range'] as num?)?.toDouble() ?? jumpRange();
        final efficiency = ((p['efficiency'] as num?)?.toInt() ?? 60).clamp(
          1,
          100,
        );
        final old = _tracker.route;
        if (to.isEmpty || from.isEmpty || range == null || range <= 0) {
          _set(
            old,
            error: to.isEmpty
                ? 'No destination.'
                : from.isEmpty
                ? 'The current system is not known.'
                : 'The jump range is not known.',
          );
          host.notifyListeners();
          return;
        }
        _set(old, busy: true);
        host.notifyListeners();
        try {
          final result = await RemoteData.instance.get(DataKind.spanshRoute, {
            'route': 'neutron',
            'form': {
              'from': from,
              'to': to,
              'range': range,
              'efficiency': efficiency,
            },
          });
          final route = PlannedRoute.fromSpansh(
            result,
            range: range,
            efficiency: efficiency,
          );
          if (route == null || route.isEmpty) {
            _set(old, error: 'Spansh found no route.');
          } else {
            _tracker.set(route);
            _set(route);
          }
        } on Object catch (error) {
          _set(old, error: '$error');
        }
    }
    host.notifyListeners();
  }
}
