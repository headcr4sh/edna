import 'package:edna/colonisation/colony_stats.dart';
import 'package:edna/colonisation/facility_editor.dart' show facilityLabel;
import 'package:edna/galaxy_map/system_lookup.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:flutter/rendering.dart'
    show RenderCustomSingleChildLayoutBox, BoxParentData;
import 'package:material_ui/material_ui.dart';

class SystemInfoDialog extends StatefulWidget {
  const SystemInfoDialog({
    super.key,
    required this.map,
    required this.colonising,
    required this.onClose,
    required this.onStation,
    this.detailsWidth = 0,
  });
  final double detailsWidth;
  final SystemMap map;
  final bool colonising;
  final VoidCallback onClose;
  final ValueChanged<SystemStation> onStation;

  @override
  State<SystemInfoDialog> createState() => _SystemInfoDialogState();
}

class _SystemInfoDialogState extends State<SystemInfoDialog> {
  Offset? _position;
  late Offset _dragAnchor;
  Future<SystemDetails?>? _lookup;

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    final news = SessionStorage().localNews;
    final journal = [?news.current, ...news.history]
        .where(
          (b) =>
              (b.systemAddress != null && map.addressKey != null
                  ? b.systemAddress.toString() == map.addressKey
                  : b.system.toLowerCase() == map.name.toLowerCase()) &&
              (b.population != null ||
                  b.security != null ||
                  b.economy != null ||
                  b.government != null),
        )
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: CustomSingleChildLayout(
        delegate: _DialogPosition(_position, widget.detailsWidth),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          elevation: 8,
          shape: EdnaTheme.panelShape(),
          child: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: MouseRegion(
                          cursor: SystemMouseCursors.move,
                          child: Builder(
                            builder: (header) => GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanDown: (event) {
                                final box = header
                                    .findAncestorRenderObjectOfType<
                                      RenderCustomSingleChildLayoutBox
                                    >()!;
                                final offset =
                                    (box.child!.parentData! as BoxParentData)
                                        .offset;
                                _dragAnchor = event.globalPosition - offset;
                              },
                              onPanUpdate: (event) {
                                // Several pointer events can share the same layout frame.
                                setState(
                                  () => _position =
                                      event.globalPosition - _dragAnchor,
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: EdnaHeading(map.name),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Close'),
                        icon: const Icon(Icons.close),
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      children: [
                        FutureBuilder<SystemDetails?>(
                          future: journal == null
                              ? (_lookup ??= SystemLookup().details(map.name))
                              : null,
                          builder: (context, snapshot) {
                            final d = journal == null ? snapshot.data : null;
                            final population =
                                journal?.population ?? d?.population;
                            final unknown = tr('Unknown');
                            return EdnaPanel(
                              title: tr('System information'),
                              children: [
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting)
                                  const LinearProgressIndicator()
                                else ...[
                                  _row(
                                    tr('Population'),
                                    population == null
                                        ? unknown
                                        : formatNumber(population),
                                  ),
                                  _row(
                                    tr('Government'),
                                    journal?.government ??
                                        d?.government ??
                                        unknown,
                                  ),
                                  _row(
                                    tr('Security level'),
                                    journal?.security ?? d?.security ?? unknown,
                                  ),
                                  _row(
                                    tr('Primary economy'),
                                    journal?.economy ?? d?.economy ?? unknown,
                                  ),
                                  _row(
                                    tr('Secondary economy'),
                                    journal?.secondEconomy ??
                                        d?.secondEconomy ??
                                        unknown,
                                  ),
                                  if (journal?.allegiance ?? d?.allegiance
                                      case final value?)
                                    _row(tr('Allegiance'), value),
                                  if (journal?.systemFaction ?? d?.faction
                                      case final value?)
                                    _row(tr('Controlled by'), value),
                                  if (journal?.power case final power?)
                                    _row(tr('Power'), power),
                                ],
                                if (map.reserveLevel case final level?)
                                  _row(tr('Resource reserves'), tr(level)),
                                if (d != null)
                                  Text(
                                    'EDSM',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                              ],
                            );
                          },
                        ),
                        if (widget.colonising)
                          ColonyStatsPanel(map, onStation: widget.onStation),
                      ],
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
}

class _DialogPosition extends SingleChildLayoutDelegate {
  const _DialogPosition(this.position, this.detailsWidth);
  final double detailsWidth;
  final Offset? position;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth - detailsWidth,
        maxHeight: constraints.maxHeight,
      );
  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final space = size - childSize as Offset;
    final desired = position ?? space / 2;
    // The outer padding already supplies the 10 px gap. Preserve the
    // preferred position so it returns when the details slide back out.
    final rightmost = (space.dx - detailsWidth).clamp(0.0, space.dx);
    return Offset(
      desired.dx.clamp(0, rightmost).toDouble(),
      desired.dy.clamp(0, space.dy).toDouble(),
    );
  }

  @override
  bool shouldRelayout(_DialogPosition oldDelegate) =>
      position != oldDelegate.position ||
      detailsWidth != oldDelegate.detailsWidth;
}

Widget _row(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(
    children: [
      Expanded(
        child: Text(label, style: TextStyle(color: EdnaTheme.orange)),
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(value, textAlign: TextAlign.end)),
    ],
  ),
);

class ColonyStatsPanel extends StatelessWidget {
  const ColonyStatsPanel(this.map, {super.key, required this.onStation});
  final ValueChanged<SystemStation> onStation;
  final SystemMap map;

  @override
  Widget build(BuildContext context) {
    final stats = ColonyStats(map.stations);
    return EdnaPanel(
      title: tr('Estimated colony stats'),
      children: [
        if (stats.missing.length < map.stations.length)
          for (final stat in ColonyStat.values)
            _StatRow(stat, stats, onStation: onStation)
        else
          Text(tr('No classified facilities.')),
        if (stats.missing.isNotEmpty)
          Text(
            tr('Missing type or subtype. Excluded: {names}', {
              'names': stats.missing.map((s) => s.name).join(', '),
            }),
            style: TextStyle(color: EdnaTheme.warn),
          ),
      ],
    );
  }
}

class StationContributions extends StatelessWidget {
  const StationContributions(this.station, {super.key});
  final SystemStation station;

  @override
  Widget build(BuildContext context) {
    final stats = ColonyStats([station]);
    if (stats.missing.isNotEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        EdnaHeading(tr('Estimated contribution'), level: HeadingLevel.sub),
        for (final stat in ColonyStat.values)
          if (stats.rows[stat]!.isNotEmpty)
            _StatRow(stat, stats, onStation: null),
      ],
    );
  }
}

class _StatRow extends StatefulWidget {
  const _StatRow(this.stat, this.stats, {required this.onStation});
  final ValueChanged<SystemStation>? onStation;
  final ColonyStat stat;
  final ColonyStats stats;
  @override
  State<_StatRow> createState() => _StatRowState();
}

class _StatRowState extends State<_StatRow> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final rows = widget.stats.rows[widget.stat]!;
    final expandable =
        rows.isNotEmpty &&
        (widget.onStation != null ||
            rows.single.amount != rows.single.normalAmount);
    return Column(
      children: [
        InkWell(
          onTap: !expandable
              ? null
              : () => setState(() => expanded = !expanded),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: !expandable
                    ? null
                    : Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        size: 18,
                      ),
              ),
              Expanded(
                child: _row(
                  tr(widget.stat.label),
                  formatDecimal(widget.stats.total(widget.stat)),
                ),
              ),
            ],
          ),
        ),
        if (expanded && expandable)
          for (final r in rows)
            if (widget.onStation == null) ...[
              _line(
                [
                  facilityLabel(r.type),
                  if (r.subtype.isNotEmpty) facilityLabel(r.subtype),
                ].join(' · '),
                formatDecimal(r.normalAmount / 100),
              ),
              _signedLine(
                r.amount > r.normalAmount
                    ? tr('Primary Port bonus')
                    : tr('Primary Port penalty'),
                r.amount - r.normalAmount,
              ),
            ] else
              InkWell(
                onTap: () => widget.onStation!(r.station),
                child: _signedLine(r.station.name, r.amount),
              ),
      ],
    );
  }

  Widget _signedLine(String name, int amount) => _line(
    name,
    '${amount > 0 ? '+' : ''}${formatDecimal(amount / 100)}',
    color: amount > 0 ? EdnaTheme.ok : EdnaTheme.danger,
  );

  Widget _line(String name, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.only(left: 22, top: 3, bottom: 3),
    child: Row(
      children: [
        Expanded(child: Text(name)),
        const SizedBox(width: 8),
        Text(value, style: TextStyle(color: color)),
      ],
    ),
  );
}
