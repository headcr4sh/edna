import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// Permanent facilities share one list across both map projections.
class InstallationsPanel extends StatelessWidget {
  const InstallationsPanel({
    super.key,
    required this.stations,
    required this.selected,
    required this.onSelected,
  });

  final List<SystemStation> stations;
  final SystemStation? selected;
  final ValueChanged<SystemStation> onSelected;

  // Keep settlements with larger confirmed pads first under one heading.
  static int _padOrder(SystemStation station) {
    if ((station.large ?? 0) > 0) return 0;
    if ((station.medium ?? 0) > 0) return 1;
    if ((station.small ?? 0) > 0) return 2;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    final groups = <StationGroup, List<SystemStation>>{};
    for (final station in stations) {
      (groups[station.group] ??= []).add(station);
    }
    for (final group in groups.entries) {
      group.value.sort((a, b) {
        if (group.key == StationGroup.settlements) {
          final order = _padOrder(a).compareTo(_padOrder(b));
          if (order != 0) return order;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }

    return Material(
      color: EdnaTheme.panelBg,
      shape: Border(left: EdnaTheme.frameSide()),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: EdnaHeading(tr('Installations')),
                    ),
                  ),
                  Text('${stations.length}', style: EdnaTheme.panelHeading),
                ],
              ),
            ),
            Divider(height: 1, color: EdnaTheme.headingRule),
            Expanded(
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final group in StationGroup.values)
                      if (groups[group] case final entries?) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
                          child: EdnaHeading(
                            tr(group.label),
                            level: HeadingLevel.sub,
                          ),
                        ),
                        for (final station in entries)
                          _StationRow(
                            key: ValueKey(station.marketId),
                            station: station,
                            selected: selected?.marketId == station.marketId,
                            onTap: () => onSelected(station),
                          ),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StationRow extends StatelessWidget {
  const _StationRow({
    super.key,
    required this.station,
    required this.selected,
    required this.onTap,
  });

  final SystemStation station;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Ink(
      decoration: BoxDecoration(
        color: selected ? EdnaTheme.orange.withValues(alpha: .16) : null,
        border: Border(
          left: BorderSide(
            width: EdnaTheme.stripe,
            color: selected ? EdnaTheme.orange : Colors.transparent,
          ),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
          child: Row(
            spacing: 9,
            children: [
              StationGlyph(station, size: 20),
              Expanded(
                child: Text(
                  station.name,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: selected
                        ? EdnaTheme.orange
                        : EdnaTheme.textHighEmphasis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
