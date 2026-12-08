import 'package:edna/galaxy_map/planned_route.dart';
import 'package:edna/galaxy_map/planner_commands.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Plots a neutron route at Spansh, shows how far the player came and puts
/// the next waypoint on the clipboard of the game PC.
class PlannerPanel extends StatefulWidget {
  const PlannerPanel({
    super.key,
    required this.route,
    this.busy = false,
    this.error,
    this.jumpRange,
    this.run,
  });

  final PlannedRoute route;
  final bool busy;
  final String? error;

  /// The jump range of the ship, offered as the default.
  final double? jumpRange;

  /// Sends a request, see [PlannerCommands.run].
  final Future<void> Function(PlannerOp op, Map<String, Object?> params)? run;

  /// The panel with what [SessionStorage] knows.
  static Widget fromSession() => ListenableBuilder(
    listenable: SessionStorage(),
    builder: (final context, _) {
      final s = SessionStorage();
      return PlannerPanel(
        route: s.plannedRoute,
        busy: s.plannerBusy,
        error: s.plannerError,
        jumpRange: s.ship?.maxJumpRange,
      );
    },
  );

  @override
  State<PlannerPanel> createState() => _PlannerPanelState();
}

class _PlannerPanelState extends State<PlannerPanel> {
  final _to = TextEditingController();
  late final TextEditingController _range = TextEditingController(
    text: widget.jumpRange?.toStringAsFixed(1) ?? '',
  );
  final _efficiency = TextEditingController(text: '60');

  @override
  void dispose() {
    _to.dispose();
    _range.dispose();
    _efficiency.dispose();
    super.dispose();
  }

  Future<void> _run(
    final PlannerOp op, [
    final Map<String, Object?> p = const {},
  ]) async {
    try {
      await (widget.run ?? PlannerCommands.instance.run)(op, p);
      if (op == PlannerOp.copyNext && mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                tr('{system} is on the clipboard of the game PC.', {
                  'system': widget.route.next?.system ?? '',
                }),
              ),
            ),
          );
      }
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(final BuildContext context) {
    final r = widget.route;
    final next = r.next;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Route plotter (neutron)').toUpperCase(),
              style: TextStyle(
                color: EdnaTheme.orange,
                letterSpacing: 2,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('planner-to'),
              controller: _to,
              decoration: InputDecoration(
                labelText: tr('Destination system'),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('planner-range'),
                    controller: _range,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tr('Jump range (ly)'),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('planner-efficiency'),
                    controller: _efficiency,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tr('Efficiency (%)'),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  key: const ValueKey('planner-plot'),
                  onPressed: widget.busy
                      ? null
                      : () => _run(PlannerOp.plot, {
                          'to': _to.text.trim(),
                          'range': double.tryParse(_range.text.trim()),
                          'efficiency': int.tryParse(_efficiency.text.trim()),
                        }),
                  child: Text(widget.busy ? tr('Plotting…') : tr('Plot')),
                ),
                if (next != null)
                  OutlinedButton.icon(
                    key: const ValueKey('planner-copy'),
                    icon: const Icon(Icons.content_copy),
                    label: Text(tr('Copy next waypoint')),
                    onPressed: () => _run(PlannerOp.copyNext),
                  ),
                if (!r.isEmpty)
                  TextButton(
                    key: const ValueKey('planner-clear'),
                    onPressed: () => _run(PlannerOp.clear),
                    child: Text(tr('Clear')),
                  ),
              ],
            ),
            if (widget.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr(widget.error!),
                  key: const ValueKey('planner-error'),
                  style: TextStyle(color: EdnaTheme.danger),
                ),
              ),
            if (!r.isEmpty) ...[
              const Divider(),
              Text(
                r.arrived
                    ? tr('You arrived at {system}.', {
                        'system': r.destination!.system,
                      })
                    : tr('Next: {system} · {jumps} jumps left', {
                        'system': next!.system,
                        'jumps': formatNumber(r.jumpsLeft),
                      }),
                key: const ValueKey('planner-summary'),
              ),
              if (r.deviated)
                Text(
                  tr(
                    'You left the route: the next waypoint is still the one ahead.',
                  ),
                  key: const ValueKey('planner-deviated'),
                  style: TextStyle(color: EdnaTheme.warn),
                ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < r.waypoints.length; i++)
                      ListTile(
                        key: ValueKey('waypoint-$i'),
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: Icon(
                          i <= r.position
                              ? Icons.check_circle_outline
                              : (i == r.position + 1
                                    ? Icons.arrow_circle_right_outlined
                                    : Icons.circle_outlined),
                          color: i == r.position + 1 ? EdnaTheme.orange : null,
                        ),
                        title: Text(r.waypoints[i].system),
                        subtitle: Text(
                          [
                            if (r.waypoints[i].neutron) tr('neutron star'),
                            if (r.waypoints[i].jumps > 0)
                              tr('{n} jumps', {'n': r.waypoints[i].jumps}),
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
