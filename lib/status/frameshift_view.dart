import 'dart:math' as math;

import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/ship/ship_fuel.dart';
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/status/frameshift_route.dart';
import 'package:edna/system_map/system_body.dart' show starClassName;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Explore's display while the ship is making a hyperspace jump.
class FrameshiftView extends StatefulWidget {
  const FrameshiftView({
    super.key,
    required this.leg,
    required this.status,
    this.fuelCapacity,
    this.hasFuelScoop = false,
    this.ship,
  });

  final HyperspaceLeg leg;
  final Status status;
  final double? fuelCapacity;
  final bool hasFuelScoop;
  final ShipLoadout? ship;

  @override
  State<FrameshiftView> createState() => _FrameshiftViewState();
}

class _FrameshiftViewState extends State<FrameshiftView>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
    value: 0.23,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final leg = widget.leg;
    final distance = leg.distanceLy;
    final starClass = leg.starClass;
    final scoopable = leg.scoopable;
    final status = widget.status;
    final fuel = status.online ? status.fuelMain : null;
    final capacity = widget.fuelCapacity;
    final share = fuelTankShare(fuel, capacity);
    final ownShip =
        !leg.taxi && !status.inTaxi && !status.telepresenceMulticrew;
    final projected =
        ownShip &&
            widget.hasFuelScoop &&
            scoopable == true &&
            leg.nextScoopable == false
        ? estimateFuelAfterTwoJumps(
            ship: widget.ship,
            fuel: fuel,
            currentDistance: distance,
            nextDistance: leg.nextDistanceLy,
            cargo: status.cargoTons,
            reservoir: status.fuelReservoir,
          )
        : null;
    final scoopBeforeNext =
        projected != null &&
        needsRefuelling(
          lowFuel: false,
          tankShare: fuelTankShare(projected, capacity),
        );
    final warn =
        ownShip &&
        status.online &&
        needsRefuelling(lowFuel: status.lowFuel, tankShare: share);
    final accent = EdnaTheme.orange;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: const ValueKey('frameshift-background'),
          child: CustomPaint(painter: _HyperspacePainter(_animation)),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xE6030710),
                Color(0xAD030710),
                Color(0x00030710),
                Color(0x00030710),
                Color(0xBF030710),
                Color(0xF5030710),
              ],
              stops: [0, 0.14, 0.34, 0.58, 0.87, 1],
            ),
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (final context, final bounds) {
              final inset = math.min(
                (bounds.maxWidth * 0.06).clamp(12.0, 56.0),
                bounds.maxWidth / 4,
              );
              final edge = (bounds.maxHeight * 0.055).clamp(12.0, 40.0);
              final width = bounds.maxWidth - inset * 2;
              final route = leg.itinerary.isEmpty
                  ? null
                  : FrameshiftRoute(
                      leg: leg,
                      jumpRange: widget.ship?.maxJumpRange,
                    );
              final railWidth = bounds.maxWidth >= 630
                  ? (width * 0.28).clamp(210.0, 330.0)
                  : math.min(245.0, width * 0.78);
              const routeGutter = 12.0;
              final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
              final stackPanels = width < 500 * scale;
              final shipPanel = ownShip
                  ? SizedBox(
                      width: stackPanels ? width : railWidth,
                      child: _JumpShipStatus(
                        ship: widget.ship,
                        tankShare: share,
                      ),
                    )
                  : null;
              final routePanel = route == null
                  ? const SizedBox(height: 54)
                  : SizedBox(
                      height: route.minimumHeight(context),
                      child: Align(
                        alignment: AlignmentDirectional.topEnd,
                        child: SizedBox(
                          width: railWidth,
                          height: double.infinity,
                          child: route,
                        ),
                      ),
                    );
              final routeStyle =
                  (width >= 580 ? theme.headlineSmall : theme.titleLarge)
                      ?.copyWith(
                        color: EdnaTheme.textHighEmphasis,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                        shadows: const [],
                      );
              final factWidth = width < 278 * scale ? width : (width - 16) / 3;
              final metrics = [
                _JumpDetail(
                  label: tr('Jump distance'),
                  value: distance == null
                      ? tr('Unknown')
                      : tr('{distance} ly', {
                          'distance': formatDecimal(distance),
                        }),
                ),
                _JumpDetail(
                  label: tr('Arrival star'),
                  value: starClass == null
                      ? tr('Unknown')
                      : tr(starClassName(starClass)),
                ),
                _JumpDetail(
                  label: tr('Fuel scoop'),
                  value: switch (scoopable) {
                    true => tr('Scoopable'),
                    false => tr('Not scoopable'),
                    null => tr('Unknown'),
                  },
                  color: scoopable == true ? EdnaTheme.ok : null,
                ),
              ];
              return CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: inset,
                        vertical: edge,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            children: [
                              Text(
                                tr('Hyperspace jump'),
                                textAlign: TextAlign.center,
                                style: theme.labelLarge?.copyWith(
                                  color: accent,
                                  letterSpacing: 2,
                                  shadows: HudFx.textBloom(accent),
                                ),
                              ),
                              const SizedBox(height: 15),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _JumpDetail(
                                      label: tr('Departure'),
                                      value: leg.origin ?? tr('Unknown'),
                                      style: routeStyle,
                                      align: TextAlign.start,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      14,
                                      8,
                                      0,
                                    ),
                                    child: Icon(
                                      Icons.arrow_forward,
                                      color: accent,
                                    ),
                                  ),
                                  Expanded(
                                    child: _JumpDetail(
                                      label: tr('Arrival'),
                                      value: leg.destination,
                                      style: routeStyle,
                                      align: TextAlign.end,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Divider(
                                height: 1,
                                color: accent.withValues(alpha: 0.28),
                              ),
                            ],
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: routeGutter,
                              ),
                              child: stackPanels
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ?shipPanel,
                                        Expanded(child: routePanel),
                                      ],
                                    )
                                  : Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        if (shipPanel != null)
                                          Align(
                                            alignment:
                                                AlignmentDirectional.topStart,
                                            child: SingleChildScrollView(
                                              primary: false,
                                              child: shipPanel,
                                            ),
                                          ),
                                        routePanel,
                                      ],
                                    ),
                            ),
                          ),
                          Column(
                            children: [
                              if (warn || scoopBeforeNext) ...[
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 540,
                                  ),
                                  child: _RefuelWarning(
                                    animation: _animation,
                                    urgent: scoopBeforeNext,
                                    title: scoopBeforeNext
                                        ? tr('Scoop fuel before the next jump')
                                        : scoopable == true &&
                                              widget.hasFuelScoop
                                        ? tr('Scoop fuel on arrival')
                                        : tr('Refuel as soon as possible'),
                                    reason: scoopBeforeNext
                                        ? tr(
                                            'About {fuel} t left after the next jump. Its arrival star cannot be scooped.',
                                            {
                                              'fuel': formatDecimal(
                                                projected,
                                                digits: 1,
                                              ),
                                            },
                                          )
                                        : share != null &&
                                              fuel != null &&
                                              capacity != null
                                        ? tr(
                                            'Fuel low: {fuel} t of {capacity} t',
                                            {
                                              'fuel': formatDecimal(
                                                fuel,
                                                digits: 1,
                                              ),
                                              'capacity': formatDecimal(
                                                capacity,
                                                digits: 1,
                                              ),
                                            },
                                          )
                                        : tr('Fuel low'),
                                  ),
                                ),
                                const SizedBox(height: 18),
                              ],
                              Divider(
                                height: 1,
                                color: accent.withValues(alpha: 0.28),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 8,
                                runSpacing: 12,
                                children: [
                                  for (final fact in metrics)
                                    SizedBox(width: factWidth, child: fact),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _JumpShipStatus extends StatelessWidget {
  const _JumpShipStatus({required this.ship, required this.tankShare});

  final ShipLoadout? ship;
  final double? tankShare;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final range = ship?.maxJumpRange;
    final health = ship?.frameShiftDrive?.health;
    final boosts = ship?.fsdSuperchargesSinceReport ?? 0;
    String percent(final double? share) => share == null || !share.isFinite
        ? tr('Unknown')
        : '${formatDecimal(share * 100, digits: 1)}%';
    final stale = health != null && ship?.fsdHealthStale == true;
    final facts = [
      (tr('Fuel'), percent(tankShare)),
      (tr('Hull'), percent(ship?.hullHealth)),
      (
        stale ? tr('Last reported FSD integrity') : tr('FSD integrity'),
        percent(health),
      ),
      (
        tr('Maximum jump range'),
        range == null || !range.isFinite || range <= 0
            ? tr('Unknown')
            : tr('{distance} ly', {'distance': formatDecimal(range)}),
      ),
    ];
    return EdnaPanel(
      key: const ValueKey('frameshift-ship'),
      title: tr('Ship condition'),
      children: [
        Table(
          columnWidths: const {0: FlexColumnWidth(), 1: IntrinsicColumnWidth()},
          children: [
            for (final (label, value) in facts)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(label, style: theme.bodySmall),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 0, 3),
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: theme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        if (boosts > 0) ...[
          const SizedBox(height: 6),
          Text(
            boosts == 1
                ? tr('1 supercharge since last report')
                : tr('{count} supercharges since last report', {
                    'count': formatNumber(boosts),
                  }),
            style: theme.labelSmall?.copyWith(color: EdnaTheme.orange),
          ),
        ],
      ],
    );
  }
}

class _JumpDetail extends StatelessWidget {
  const _JumpDetail({
    required this.label,
    required this.value,
    this.style,
    this.color,
    this.align = TextAlign.center,
  });

  final String label;
  final String value;
  final TextStyle? style;
  final Color? color;
  final TextAlign align;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: align,
          style: theme.labelMedium?.copyWith(color: EdnaTheme.orange),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          textAlign: align,
          style:
              style ??
              theme.titleSmall?.copyWith(
                color: color ?? EdnaTheme.textHighEmphasis,
                letterSpacing: 0.3,
              ),
        ),
      ],
    );
  }
}

class _RefuelWarning extends StatelessWidget {
  const _RefuelWarning({
    required this.animation,
    required this.title,
    required this.reason,
    required this.urgent,
  });

  final Animation<double> animation;
  final String title;
  final String reason;
  final bool urgent;

  @override
  Widget build(final BuildContext context) => Semantics(
    liveRegion: true,
    child: AnimatedBuilder(
      animation: animation,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.local_gas_station, color: EdnaTheme.warn, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: EdnaTheme.warn,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  if (urgent)
                    Tooltip(
                      message: tr(
                        'Fuel estimate from the jump distances, FSD and loaded ship mass.',
                      ),
                      child: Text(reason),
                    )
                  else
                    Text(reason),
                ],
              ),
            ),
          ],
        ),
      ),
      builder: (final context, final child) {
        final pulse =
            (1 + math.cos(animation.value * (urgent ? 8 : 4) * math.pi)) / 2;
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: Color.alphaBlend(
              EdnaTheme.warn.withValues(
                alpha: 0.12 + pulse * (urgent ? 0.27 : 0.16),
              ),
              const Color(0xED0B0910),
            ),
            shadows: urgent
                ? HudFx.bloom(EdnaTheme.warn, strength: 0.55 + pulse * 0.5)
                : null,
            shape: EdnaTheme.panelShape(
              color: EdnaTheme.warn.withValues(alpha: 0.60 + pulse * 0.40),
              holo: false,
              width: urgent ? 2 : 1.2,
            ),
          ),
          child: child,
        );
      },
    ),
  );
}

class _HyperspacePainter extends CustomPainter {
  _HyperspacePainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;
  static const _turn = 2 * math.pi;
  static const _blue = Color(0xFF79CFFF);
  static const _white = Color(0xFFEAF9FF);
  static const _violet = Color(0xFFA3A0F8);

  static final _stars = _starField();

  static List<
    ({double angle, double delay, double trail, int laps, Color color})
  >
  _starField() {
    final random = math.Random(47);
    return [
      for (var i = 0; i < 170; i++)
        (
          angle: random.nextDouble() * _turn,
          delay: random.nextDouble(),
          trail: 0.035 + random.nextDouble() * 0.14,
          laps: 2 + random.nextInt(3),
          color: i % 5 == 0 ? _white : (i.isEven ? _blue : _violet),
        ),
    ];
  }

  @override
  void paint(final Canvas canvas, final Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final time = animation.value;
    final drift = math.sin(time * _turn);
    final centre = Offset(
      size.width * (0.50 + 0.017 * drift),
      size.height * (0.48 + 0.012 * math.cos(time * _turn)),
    );
    final reach = size.longestSide * 0.76;
    final lightRadius = size.shortestSide * 0.70;
    final lightBounds = Rect.fromCircle(center: centre, radius: lightRadius);
    final paint = Paint();
    canvas.drawRect(bounds, paint..color = const Color(0xFF030610));
    const glow = RadialGradient(
      colors: [
        Color(0xFFD4F5FF),
        Color(0xFF4F97C4),
        Color(0xFF23486E),
        Color(0x00152146),
      ],
      stops: [0, 0.10, 0.38, 1],
      radius: 0.5,
    );
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawRect(bounds, paint..shader = glow.createShader(lightBounds));

    // Broad, faint arcs move out through the star field with the light.
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    for (var i = 0; i < 6; i++) {
      final phase = (time * 2 + i / 6) % 1;
      final radius = 12 + phase * phase * reach;
      final light = 0.20 * math.sin(phase * math.pi);
      canvas.drawArc(
        Rect.fromCenter(
          center: centre,
          width: radius * 2,
          height: radius * 1.7,
        ),
        (time + i * 0.38) * _turn + phase,
        math.pi * 0.87,
        false,
        arc
          ..strokeWidth = 3 + phase * 25
          ..color = (i.isEven ? _blue : _violet).withValues(alpha: light),
      );
    }

    final streak = Paint()..strokeCap = StrokeCap.round;
    for (final star in _stars) {
      final phase = (time * star.laps + star.delay) % 1;
      final opacity = math.sin(phase * math.pi);
      final rotation = star.angle + 0.22 * drift;
      final head = centre + _point(rotation, phase, reach);
      if (!bounds.contains(head)) continue;
      final tail =
          centre + _point(rotation, math.max(0, phase - star.trail), reach);
      final core = Offset.lerp(tail, head, 0.7)!;
      canvas
        ..drawLine(
          tail,
          head,
          streak
            ..color = star.color.withValues(alpha: opacity * 0.23)
            ..strokeWidth = 1.6 + phase * 2.8,
        )
        ..drawLine(
          core,
          head,
          streak
            ..color = star.color.withValues(alpha: opacity * 0.85)
            ..strokeWidth = 0.6 + phase * 1.3,
        );
      if (star.color == _white) {
        canvas.drawCircle(head, 0.7 + phase * 0.65, streak);
      }
    }
    canvas.restore();
  }

  // The sparks accelerate away from the core and bend along the tunnel.
  static Offset _point(
    final double angle,
    final double depth,
    final double reach,
  ) {
    final radius = depth * depth * reach;
    return Offset.fromDirection(angle + 0.9 * depth * depth, radius);
  }

  @override
  bool shouldRepaint(final _HyperspacePainter oldDelegate) =>
      oldDelegate.animation != animation;
}
