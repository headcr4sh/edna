import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// Permanent facilities and the current visit’s carrier sightings.
class InstallationsPanel extends StatelessWidget {
  const InstallationsPanel({
    super.key,
    required this.stations,
    required this.carriers,
    required this.selected,
    required this.onSelected,
  });

  final List<SystemStation> stations;
  final List<SurveySystemSignal> carriers;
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

    final ordered = [...carriers]
      ..sort(
        (a, b) => (a.name ?? a.id).toLowerCase().compareTo(
          (b.name ?? b.id).toLowerCase(),
        ),
      );
    return Material(
      color: EdnaTheme.panelBg,
      shape: Border(left: EdnaTheme.frameSide()),
      child: IntrinsicWidth(
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final group in StationGroup.values)
                if (groups[group] case final entries?) ...[
                  _heading(group.label),
                  for (final station in entries)
                    _FacilityRow(
                      key: ValueKey(station.marketId),
                      name: station.name,
                      icon: StationGlyph(station, size: 20),
                      selected: selected?.marketId == station.marketId,
                      onTap: () => onSelected(station),
                    ),
                ],
              for (final (kind, label) in const [
                (SystemSignalKind.squadronCarrier, 'Squadron Carriers'),
                (SystemSignalKind.fleetCarrier, 'Fleet Carriers'),
              ])
                if (ordered.any((signal) => signal.kind == kind)) ...[
                  _heading(label),
                  for (final signal in ordered.where(
                    (signal) => signal.kind == kind,
                  ))
                    _carrierRow(signal),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _carrierRow(SurveySystemSignal signal) {
    final (:name, :callsign) = signal.carrierLabel;
    return _FacilityRow(
      name: name,
      callsign: callsign,
      icon: Tooltip(
        message: signal.label,
        child: Icon(
          signal.kind == SystemSignalKind.squadronCarrier
              ? IcarusIcons.fleetCarrierLg
              : IcarusIcons.fleetCarrier,
          color: EdnaTheme.orange,
          size: 20,
        ),
      ),
    );
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
    child: EdnaHeading(tr(label), level: HeadingLevel.sub),
  );
}

class _FacilityRow extends StatelessWidget {
  const _FacilityRow({
    super.key,
    required this.name,
    required this.icon,
    this.callsign,
    this.selected = false,
    this.onTap,
  });

  final String name;
  final Widget icon;
  final String? callsign;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final titleStyle = style?.copyWith(
      color: selected ? EdnaTheme.orange : EdnaTheme.textHighEmphasis,
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        spacing: 9,
        children: [
          SizedBox(width: 20, child: Center(child: icon)),
          Expanded(
            child: callsign == null
                ? Text(name, style: titleStyle)
                : Text.rich(
                    TextSpan(
                      text: name,
                      children: [
                        if (name.isNotEmpty) const TextSpan(text: ' '),
                        TextSpan(
                          text: callsign,
                          style: TextStyle(
                            fontSize: (style?.fontSize ?? 14) * .7,
                            color: EdnaTheme.textMediumEmphasis,
                          ),
                        ),
                      ],
                    ),
                    style: titleStyle,
                  ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      selected: selected,
      button: true,
      child: Ink(
        color: selected ? EdnaTheme.orange.withValues(alpha: .16) : null,
        child: InkWell(
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: selected
                  ? Border(
                      left: BorderSide(
                        width: EdnaTheme.stripe,
                        color: EdnaTheme.orange,
                      ),
                    )
                  : null,
            ),
            child: row,
          ),
        ),
      ),
    );
  }
}
