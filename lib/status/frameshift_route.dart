import 'dart:math' as math;

import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/system_body.dart' show BodyKind, starClassName;
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

const _starSize = 24.0;

/// The current hyperspace jump and the remaining plotted systems.
class FrameshiftRoute extends StatelessWidget {
  const FrameshiftRoute({super.key, required this.leg, this.jumpRange});

  final HyperspaceLeg leg;
  final double? jumpRange;

  static double _rowHeight(final TextScaler scale) =>
      math.max(29, scale.scale(16) + 13);

  static double _titleHeight(final TextScaler scale) => scale.scale(14) + 25;

  /// Room for departure, arrival, the summary and the final system.
  double minimumHeight(final BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return _titleHeight(scale) +
        _rowHeight(scale) *
            math.min(4, leg.itinerary.length + (leg.origin == null ? 0 : 1));
  }

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (final context, final bounds) {
      final theme = Theme.of(context).textTheme;
      final scale = MediaQuery.textScalerOf(context);
      final rowHeight = _rowHeight(scale);
      final titleHeight = _titleHeight(scale);
      final budget = math.max(
        4,
        ((bounds.maxHeight - titleHeight) / rowHeight).floor(),
      );
      final route = [
        if (leg.origin case final origin?)
          RouteStop(system: origin, starClass: leg.originStarClass),
        ...leg.itinerary,
      ];
      final hidden = route.length > budget ? route.length - budget + 1 : 0;
      final shown = hidden == 0 ? route.length : budget - 2;
      final accent = EdnaTheme.orange;
      final range = jumpRange;
      final jumps = leg.itinerary.length;

      Widget stopRow(final int index) {
        final stop = route[index];
        final legIndex = leg.origin == null ? index + 1 : index;
        final arrival = legIndex == 1;
        final starClass = arrival ? leg.arrivalStarClass : stop.starClass;
        final following = index + 1 < route.length ? route[index + 1] : null;
        final distance = switch (legIndex) {
          0 => leg.distanceLy,
          1 when leg.nextDistanceLy != null => leg.nextDistanceLy,
          _ => following == null ? null : stop.distanceTo(following),
        };
        final destination = index == route.length - 1;
        final label = switch (legIndex) {
          0 => tr('Departure'),
          1 => tr('Arrival'),
          _ when destination => tr('Destination system'),
          _ => null,
        };
        return _RouteRow(
          name: stop.system,
          label: label,
          starClass: starClass,
          color: arrival
              ? accent
              : index == 0 || destination
              ? EdnaTheme.textHighEmphasis
              : EdnaTheme.textMediumEmphasis,
          prominent: arrival || destination,
          supercharge:
              range != null &&
              range.isFinite &&
              range > 0 &&
              distance != null &&
              distance.isFinite &&
              distance > range,
        );
      }

      final rows = [
        for (var index = 0; index < shown; index++) stopRow(index),
        if (hidden > 0) ...[
          _RouteRow(
            name: tr('… {count} more jumps …', {'count': formatNumber(hidden)}),
            omitted: true,
          ),
          stopRow(route.length - 1),
        ],
      ];
      return SingleChildScrollView(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: const Color(0xE808101C),
            shape: EdnaTheme.panelShape(
              color: accent.withValues(alpha: 0.42),
              holo: false,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: titleHeight - 8,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      jumps == 1
                          ? tr('1 jump left')
                          : tr('{count} jumps left', {
                              'count': formatNumber(jumps),
                            }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.labelLarge?.copyWith(color: accent),
                    ),
                  ),
                ),
                Stack(
                  children: [
                    for (var index = 0; index < rows.length - 1; index++)
                      PositionedDirectional(
                        start: 0,
                        top: rowHeight * (index + 0.5),
                        width: _starSize,
                        height: rowHeight,
                        child: Center(
                          child: index == 0 && leg.origin != null
                              ? Icon(
                                  Icons.arrow_downward,
                                  size: 15,
                                  color: accent,
                                )
                              : SizedBox(
                                  width: 1,
                                  height: rowHeight,
                                  child: ColoredBox(
                                    color: accent.withValues(alpha: 0.35),
                                  ),
                                ),
                        ),
                      ),
                    Column(
                      children: [
                        for (final row in rows)
                          SizedBox(height: rowHeight, child: row),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.name,
    this.label,
    this.starClass,
    this.color = EdnaTheme.textMediumEmphasis,
    this.prominent = false,
    this.supercharge = false,
    this.omitted = false,
  });

  final String name;
  final String? label;
  final String? starClass;
  final Color color;
  final bool prominent;
  final bool supercharge;
  final bool omitted;

  @override
  Widget build(final BuildContext context) {
    final code = starClass?.trim();
    final subType = code == null || code.isEmpty || code == 'Unknown'
        ? null
        : starClassName(code);
    return Row(
      children: [
        if (omitted)
          const SizedBox.square(
            dimension: _starSize,
            child: Icon(
              Icons.more_vert,
              size: 14,
              color: EdnaTheme.textMediumEmphasis,
            ),
          )
        else
          Tooltip(
            message: subType == null ? name : tr(subType),
            child: BodyGlyph(
              kind: BodyKind.star,
              subType: subType,
              size: _starSize,
            ),
          ),
        const SizedBox(width: 6),
        Expanded(
          child: Tooltip(
            message: label == null ? name : '$label · $name',
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: prominent ? FontWeight.w700 : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox.square(
          dimension: 19,
          child: supercharge
              ? Tooltip(
                  message: tr('Supercharge needed'),
                  child: Icon(Icons.bolt, size: 16, color: EdnaTheme.warn),
                )
              : null,
        ),
        SizedBox.square(
          dimension: 19,
          child: isScoopableStarClass(code)
              ? Tooltip(
                  message: tr('Scoopable'),
                  child: Icon(
                    Icons.local_gas_station,
                    size: 14,
                    color: EdnaTheme.ok,
                  ),
                )
              : null,
        ),
      ],
    );
  }
}
