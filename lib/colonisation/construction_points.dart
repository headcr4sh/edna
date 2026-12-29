import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:material_ui/material_ui.dart';

typedef FacilityPoints = ({
  int tier,
  int cost,
  int yieldPoints,
  bool surcharge,
});

/// Raven Colonial site-data.ts and the Community Colonization Mega Guide.
/// Both tiers share one port counter. The primary port is free and exempt.
final class ConstructionPoints {
  ConstructionPoints(
    List<SystemStation> stations,
    List<SystemStation> sites,
    List<SystemStation> plans,
    Set<int> completed, {
    required bool simulate,
  }) {
    // Approximate build order across finished facilities and active depots.
    // Local plans have no MarketID and follow in creation order.
    final ordered = [...stations, ...sites]
      ..sort((a, b) => a.marketId.compareTo(b.marketId));
    var ports = 0;
    for (final s in ordered.followedBy(plans)) {
      final included = simulate || s.planId == null;
      final type = s.resolvedType;
      final tier = facilityTier(type, s.subtype);
      if (tier == null) {
        if (included) incomplete = true;
        continue;
      }
      final port = tier > 1 && portTier(type) != null && !s.primaryPort;
      if (port) ports++;
      final extra = port && ports > 2 ? ports - 2 : 0;
      final cost = s.primaryPort || tier == 1
          ? 0
          : tier == 3
          ? 6 * (1 + extra)
          : port
          ? 3 + 2 * extra
          : 1;
      final earned = tier == 3
          ? 0
          : type == 'OnFootSettlement' && s.subtype!.endsWith(' • Large')
          ? 2
          : 1;
      facilities[s.marketId] = (
        tier: tier,
        cost: cost,
        yieldPoints: earned,
        surcharge: extra > 0,
      );
      if (!included) continue;
      if (extra > 0) estimatedOrder = true;
      if (tier == 2) yellow -= cost;
      if (tier == 3) green -= cost;
      if (simulate || !s.projected || completed.contains(s.marketId)) {
        if (tier == 1) yellow += earned;
        if (tier == 2) green += earned;
      }
    }
  }

  final facilities = <int, FacilityPoints>{};
  int yellow = 0, green = 0;
  bool incomplete = false, estimatedOrder = false;
}

class ConstructionBalance extends StatelessWidget {
  const ConstructionBalance(this.points, {super.key});
  final ConstructionPoints points;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          tr('Construction points').toUpperCase(),
          style: EdnaTheme.subHeading,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            _Points(2, points.yellow),
            const SizedBox(width: 22),
            _Points(3, points.green),
            if (points.incomplete || points.estimatedOrder)
              Tooltip(
                message: [
                  if (points.incomplete)
                    tr('Facilities without a known tier are excluded.'),
                  if (points.estimatedOrder)
                    tr(
                      'Port costs assume ascending MarketIDs, then plan order.',
                    ),
                ].join('\n'),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.warning_amber,
                    size: 16,
                    color: EdnaTheme.warn,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

List<Widget> facilityPointRows(
  FacilityPoints? points, {
  int? fallbackTier,
  bool excluded = false,
}) => [
  DetailRow(
    tr('Tier'),
    (points?.tier ?? fallbackTier)?.toString() ?? tr('Unknown'),
  ),
  if (!excluded)
    DetailRow(
      tr('Construction points'),
      points == null ? tr('Unknown') : '0',
      valueWidget: points != null && (points.cost > 0 || points.yieldPoints > 0)
          ? FacilityPointChange(points)
          : null,
    ),
];

class FacilityPointChange extends StatelessWidget {
  const FacilityPointChange(this.points, {super.key});
  final FacilityPoints points;

  @override
  Widget build(BuildContext context) {
    if (points.cost == 0 && points.yieldPoints == 0) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (points.cost > 0)
          _Points(
            points.tier,
            -points.cost,
            label: [
              tr('Build cost'),
              if (points.surcharge)
                tr('Port costs assume ascending MarketIDs, then plan order.'),
            ].join('\n'),
          ),
        if (points.yieldPoints > 0)
          _Points(points.tier + 1, points.yieldPoints, label: tr('Yield')),
      ],
    );
  }
}

class _Points extends StatelessWidget {
  const _Points(this.tier, this.value, {this.label});
  final int tier, value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final change = label != null;
    final icon = CustomPaint(
      size: change ? Size(tier == 2 ? 8.5 : 16, 17) : const Size.square(20),
      painter: _PointIcon(tier),
    );
    return Tooltip(
      message: [if (change) label!, '${tr('Tier')} $tier'].join(' · '),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: change ? 2 : 5,
        children: [
          if (!change) icon,
          Text(
            change && value > 0 ? '+$value' : '$value',
            style: TextStyle(
              color: change
                  ? EdnaTheme.textHighEmphasis
                  : value < 0
                  ? Colors.redAccent
                  : EdnaTheme.orange,
            ),
          ),
          if (change) icon,
        ],
      ),
    );
  }
}

class _PointIcon extends CustomPainter {
  const _PointIcon(this.tier);
  final int tier;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate((size.width - size.height) / 2, 0);
    canvas.scale(size.height / 20);
    final path = Path();
    void cube(double x, double y) {
      path
        ..moveTo(x, y - 5)
        ..relativeLineTo(4.3, 2.5)
        ..relativeLineTo(0, 5)
        ..relativeLineTo(-4.3, 2.5)
        ..relativeLineTo(-4.3, -2.5)
        ..relativeLineTo(0, -5)
        ..close()
        ..moveTo(x - 4.3, y - 2.5)
        ..lineTo(x, y)
        ..lineTo(x + 4.3, y - 2.5)
        ..moveTo(x, y)
        ..lineTo(x, y + 5);
    }

    if (tier == 2) {
      cube(10, 6);
      path
        ..moveTo(5.7, 8.5)
        ..relativeLineTo(0, 7)
        ..lineTo(10, 18)
        ..lineTo(14.3, 15.5)
        ..relativeLineTo(0, -7)
        ..moveTo(10, 11)
        ..lineTo(10, 18);
    } else {
      cube(10, 6);
      cube(5.7, 13.5);
      cube(14.3, 13.5);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..color = Color(tier == 2 ? 0xffffef28 : 0xff00f5ac),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PointIcon oldDelegate) => oldDelegate.tier != tier;
}
