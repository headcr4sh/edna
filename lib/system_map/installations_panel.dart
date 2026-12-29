import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_warnings.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// Facilities, colony plans and the current visit’s carrier sightings.
class InstallationsPanel extends StatelessWidget {
  const InstallationsPanel({
    super.key,
    required this.stations,
    required this.carriers,
    this.sites = const [],
    required this.manageColony,
    this.demolitions = const {},
    this.hovered,
    this.onHover,
    this.onDragging,
    this.selectedSite,
    this.destinationId,
    required this.selectedCarrier,
    required this.onCarrier,
    this.onSite,
    required this.selected,
    required this.onSelected,
  });

  final List<SystemStation> stations;
  final List<MapCarrier> carriers;
  final List<ConstructionDepot> sites;
  final bool manageColony;
  final Set<int> demolitions;
  final int? hovered;
  final void Function(int, bool)? onHover;
  final ValueChanged<bool>? onDragging;
  final int? selectedSite;
  final int? destinationId;
  final MapCarrier? selectedCarrier;
  final ValueChanged<MapCarrier> onCarrier;
  final ValueChanged<ConstructionDepot>? onSite;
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
    final existing = <SystemStation>[];
    final planned = <SystemStation>[];
    for (final station in stations) {
      if (station.planId != null) {
        planned.add(station);
        continue;
      }
      existing.add(station);
      (groups[station.group] ??= []).add(station);
    }
    planned.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    Widget row(SystemStation station) => Builder(
      key: ValueKey(station.marketId),
      builder: (context) => _stationRow(context, station, existing),
    );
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
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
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
                  for (final station in entries) row(station),
                ],
              if (sites.isNotEmpty) ...[
                _heading('Construction Sites'),
                for (final site in sites)
                  _FacilityRow(
                    key: ValueKey(('site', site.marketId)),
                    drag: FacilityDrag(
                      key,
                      site: site,
                      demolition: demolitions.contains(site.marketId),
                    ),
                    onDragging: onDragging,
                    name: site.siteName ?? tr(site.siteType),
                    warnings: siteWarnings(site, manageColony: manageColony),
                    icon: StationGlyph.site(
                      site,
                      size: 20,
                      demolition: demolitions.contains(site.marketId),
                      tint:
                          selectedSite == site.marketId ||
                              hovered == site.marketId
                          ? Colors.white
                          : null,
                    ),
                    hovered: hovered == site.marketId,
                    onHover: (value) => onHover?.call(site.marketId, value),
                    selected: selectedSite == site.marketId,
                    destination: destinationId == site.marketId,
                    onTap: () => onSite!(site),
                  ),
              ],
              if (planned.isNotEmpty) ...[
                _heading('Planned facilities'),
                for (final station in planned) row(station),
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

  Widget _stationRow(
    BuildContext context,
    SystemStation station,
    List<SystemStation> existing,
  ) {
    final planned = station.planId != null;
    final demolition = demolitions.contains(station.marketId);
    final parent = station.parentId;
    final active = selected?.marketId == station.marketId;
    final over =
        hovered == station.marketId ||
        station.surface &&
            parent != null &&
            BodyDetailsOverlay.isBodyActive(context, parent);
    return _FacilityRow(
      drag: FacilityDrag(key, station: station, demolition: demolition),
      onDragging: planned ? null : onDragging,
      name: station.name,
      warnings: planned
          ? const []
          : stationWarnings(station, existing, manageColony: manageColony),
      hovered: over,
      onHover: (value) => onHover?.call(station.marketId, value),
      icon: StationGlyph(
        station,
        size: 20,
        demolition: demolition,
        tint: active || over ? Colors.white : null,
      ),
      selected: active,
      destination: destinationId == station.marketId,
      onTap: () => onSelected(station),
    );
  }

  Widget _carrierRow(MapCarrier signal) {
    final id = signal.marketId;
    final active = selectedCarrier == signal;
    final over = id != null && id == hovered;
    return _FacilityRow(
      carrier: signal,
      name: signal.name,
      callsign: signal.callsign,
      selected: active,
      destination: id != null && id == destinationId,
      hovered: over,
      onHover: id == null ? null : (v) => onHover?.call(id, v),
      onTap: () => onCarrier(signal),
      icon: Tooltip(
        message: tr(signal.kind.label),
        child: Icon(
          signal.kind == SystemSignalKind.squadronCarrier
              ? IcarusIcons.fleetCarrierLg
              : IcarusIcons.fleetCarrier,
          color: active || over ? Colors.white : StationGlyph.normal,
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
    this.carrier,
    this.warnings = const [],
    this.selected = false,
    this.destination = false,
    this.hovered = false,
    this.onHover,
    this.onTap,
    this.drag,
    this.onDragging,
  });

  final String name;
  final Widget icon;
  final String? callsign;
  final MapCarrier? carrier;
  final List<String> warnings;
  final bool selected, hovered, destination;
  final ValueChanged<bool>? onHover;
  final VoidCallback? onTap;
  final FacilityDrag? drag;
  final ValueChanged<bool>? onDragging;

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
          Flexible(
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
          if (destination)
            Icon(Icons.gps_fixed, size: 16, color: EdnaTheme.orange),
          if (warnings.isNotEmpty)
            Tooltip(
              message: warnings.join('\n\n'),
              constraints: const BoxConstraints(maxWidth: 320),
              child: Icon(Icons.warning_amber, size: 16, color: EdnaTheme.warn),
            ),
        ],
      ),
    );
    final target = drag;
    final entry = FacilityContextMenu(
      carrier: carrier,
      station: target?.station,
      site: target?.site,
      child: Semantics(
        selected: selected,
        button: true,
        child: Ink(
          color: selected
              ? EdnaTheme.orange.withValues(alpha: .16)
              : hovered
              ? Colors.white.withValues(alpha: .12)
              : null,
          child: InkWell(
            onHover: onHover,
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
              child: target?.station?.planId != null
                  ? Opacity(opacity: StationGlyph.plannedOpacity, child: row)
                  : row,
            ),
          ),
        ),
      ),
    );
    if (target == null || onDragging == null) return entry;
    return Draggable<FacilityDrag>(
      data: drag,
      affinity: Axis.horizontal,
      maxSimultaneousDrags: 1,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () => onDragging!(true),
      onDragCompleted: () => onDragging!(false),
      onDraggableCanceled: (_, _) => onDragging!(false),
      feedback: Transform.translate(offset: const Offset(12, -32), child: icon),
      child: entry,
    );
  }
}
