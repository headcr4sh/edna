import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/hostile_panel.dart' show hostileReasonText;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// The commanders noticed in the current system, see [NearbyCommander]: the
/// hostile ones in red. Tapping one opens their details with [open].
class NearbyCommandersList extends StatelessWidget {
  const NearbyCommandersList({
    super.key,
    required this.report,
    required this.open,
  });

  final HostileReport report;
  final void Function(String name) open;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: EdnaHeading(
            tr('Nearby commanders'),
            icon: Icons.people_outline,
            trailing: report.nearby.isEmpty
                ? null
                : Text(
                    '${report.nearby.length}',
                    style: EdnaTheme.numbers(color: EdnaTheme.orange),
                  ),
          ),
        ),
        if (report.nearby.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Text(
              tr(
                'No commander noticed in this system yet. Commanders are '
                'listed when you target them or they write in the local '
                'chat, interdict or attack you.',
              ),
              key: const ValueKey('nearby-empty'),
              style: small,
            ),
          )
        else
          Expanded(
            child: ListView(
              key: const PageStorageKey('nearby-commanders'),
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                for (final n in report.nearby)
                  _entry(n, report.hostile(n.name)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _entry(final NearbyCommander n, final HostileCommander? hostile) {
    final tile = ListTile(
      key: ValueKey('nearby-${commanderKey(n.name)}'),
      dense: true,
      leading: Icon(
        hostile == null ? Icons.person_outline : Icons.gpp_maybe,
        color: hostile == null ? EdnaTheme.orange : EdnaTheme.danger,
      ),
      title: Text(
        tr('CMDR {name}', {'name': n.name}),
        overflow: TextOverflow.ellipsis,
        style: hostile == null
            ? null
            : TextStyle(color: EdnaTheme.danger, fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        [
          if (hostile != null) tr('Hostile commander'),
          ?n.ship,
          ?n.rank,
          tr('noticed {time}', {'time': formatClock(n.seen)}),
        ].join(' · '),
      ),
      onTap: () => open(n.name),
    );
    return hostile == null
        ? tile
        : Tooltip(message: hostileReasonText(hostile.reason), child: tile);
  }
}
