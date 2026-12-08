import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/status/planner_panel.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// How many jumps without a star to scoop at are worth a warning.
const int scoopWarningJumps = 3;

/// The route the player plotted: jumps left, the stars on the way, where
/// fuel can be scooped. See `NavRouteTracker`.
class RoutePage extends StatelessWidget {
  const RoutePage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => Column(
          children: [
            PlannerPanel.fromSession(),
            Expanded(
              child: RouteView(
                route: session.navRoute,
                onShowSystem: showSystemOnGalaxyMap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RouteView extends StatelessWidget {
  const RouteView({super.key, required this.route, this.onShowSystem});

  final NavRoute route;
  final void Function(String system)? onShowSystem;

  @override
  Widget build(final BuildContext context) {
    final r = route;
    if (r.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          tr(
            'No route plotted. Plot one on the galaxy map of the game: it '
            'shows here, jump by jump.',
          ),
          key: const ValueKey('route-empty'),
          style: TextStyle(color: EdnaTheme.label),
        ),
      );
    }
    final ahead = r.ahead;
    final distance = r.distanceLeft;
    final toScoop = r.jumpsToScoopable;
    return ListView(
      key: const PageStorageKey('route'),
      padding: const EdgeInsets.all(12),
      children: [
        EdnaPanel(
          key: const ValueKey('route-summary'),
          title: tr('To {system}', {'system': r.destination!.system}),
          trailing: Text(
            r.arrived
                ? tr('Arrived')
                : [
                    tr('{n} jumps', {'n': formatNumber(r.jumpsLeft)}),
                    if (distance != null)
                      '${formatNumber(distance.round())} ly',
                  ].join(' · '),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          children: [
            if (r.position < 0)
              Text(
                tr('You left the route.'),
                key: const ValueKey('route-off'),
                style: TextStyle(color: EdnaTheme.warn),
              ),
            if (!r.arrived && toScoop >= scoopWarningJumps)
              Row(
                key: const ValueKey('route-scoop-warning'),
                children: [
                  Icon(Icons.local_gas_station, color: EdnaTheme.warn),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      toScoop >= ahead.length
                          ? tr(
                              'No star to scoop fuel at on the rest of the '
                              'route.',
                            )
                          : tr(
                              'No star to scoop fuel at for the next {n} '
                              'jumps.',
                              {'n': '$toScoop'},
                            ),
                      style: TextStyle(color: EdnaTheme.warn),
                    ),
                  ),
                ],
              ),
          ],
        ),
        EdnaPanel(
          title: tr('Jumps'),
          children: [
            for (final (i, stop) in r.stops.indexed)
              _StopTile(
                stop: stop,
                passed: r.position >= 0 && i < r.position,
                here: i == r.position,
                onTap: onShowSystem == null
                    ? null
                    : () => onShowSystem!(stop.system),
              ),
          ],
        ),
      ],
    );
  }
}

class _StopTile extends StatelessWidget {
  const _StopTile({
    required this.stop,
    required this.passed,
    required this.here,
    this.onTap,
  });

  final RouteStop stop;
  final bool passed;
  final bool here;
  final VoidCallback? onTap;

  @override
  Widget build(final BuildContext context) {
    final colour = passed ? EdnaTheme.label : null;
    return ListTile(
      key: ValueKey('route-stop-${stop.system}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        here
            ? Icons.my_location
            : passed
            ? Icons.check
            : Icons.circle_outlined,
        color: here ? EdnaTheme.orange : colour,
        size: 20,
      ),
      title: Text(
        stop.system,
        style: TextStyle(
          color: colour,
          fontWeight: here ? FontWeight.bold : null,
        ),
      ),
      subtitle: stop.starClass == null
          ? null
          : Text(
              tr('Class {class}', {'class': stop.starClass!}),
              style: TextStyle(color: colour),
            ),
      trailing: stop.scoopable
          ? Tooltip(
              message: tr('Fuel can be scooped'),
              child: Icon(
                Icons.local_gas_station,
                key: ValueKey('route-scoop-${stop.system}'),
                color: passed ? EdnaTheme.label : EdnaTheme.ok,
                size: 20,
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}
