import 'dart:math' as math;

import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/ship/ship_fuel.dart';
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/status/edsm_body_status.dart';
import 'package:edna/status/frameshift_route.dart';
import 'package:edna/system_map/system_body.dart'
    show EdsmStatus, starClassName;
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
    this.exploration,
  });

  final HyperspaceLeg leg;
  final Status status;
  final double? fuelCapacity;
  final bool hasFuelScoop;
  final ShipLoadout? ship;
  final JumpExploration? exploration;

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
    final starClass = leg.arrivalStarClass;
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
              final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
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
              final stackPanels = width < 500 * scale;
              final panelHeight =
                  bounds.maxHeight -
                  (stackPanels && route != null
                      ? route.minimumHeight(context)
                      : 0) -
                  (warn || scoopBeforeNext ? 110 * scale : 0);
              final compact = panelHeight < 660 * scale;
              final rowGap = panelHeight < 560 * scale ? 0.0 : 4.0;
              final edge = compact
                  ? 8.0
                  : (bounds.maxHeight * 0.055).clamp(12.0, 40.0);
              final infoPanel = SizedBox(
                width: stackPanels
                    ? width
                    : math.min(
                        math.max(railWidth, 288 * scale),
                        width - (route == null ? 0 : railWidth + 16),
                      ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (ownShip)
                      _JumpShipStatus(
                        ship: widget.ship,
                        tankShare: share,
                        fuel: fuel,
                        cargo: status.cargoTons,
                        rowGap: rowGap,
                      ),
                    _JumpExplorationPanel(
                      widget.exploration ?? const JumpExploration(),
                      rowGap: rowGap,
                    ),
                  ],
                ),
              );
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
              final metrics = [
                if (distance != null)
                  _JumpDetail(
                    label: tr('Jump distance'),
                    value: tr('{distance} ly', {
                      'distance': formatDecimal(distance),
                    }),
                  ),
                if (starClass != null)
                  _JumpDetail(
                    label: tr('Arrival star'),
                    value: tr(starClassName(starClass)),
                  ),
                if (scoopable != null)
                  _JumpDetail(
                    label: tr('Fuel scoop'),
                    value: scoopable ? tr('Scoopable') : tr('Not scoopable'),
                    color: scoopable ? EdnaTheme.ok : null,
                  ),
              ];
              final factWidth = width < 278 * scale || metrics.length < 2
                  ? width
                  : (width + 8) / metrics.length - 8;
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
                              SizedBox(height: compact ? 4 : 15),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (leg.origin case final origin?) ...[
                                    Expanded(
                                      child: _JumpDetail(
                                        label: tr('Departure'),
                                        value: origin,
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
                                  ],
                                  Expanded(
                                    child: _JumpDetail(
                                      label: tr('Arrival'),
                                      value: leg.destination,
                                      style: routeStyle,
                                      align: leg.origin == null
                                          ? TextAlign.center
                                          : TextAlign.end,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: compact ? 5 : 10),
                              Divider(
                                height: 1,
                                color: accent.withValues(alpha: 0.28),
                              ),
                            ],
                          ),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: compact ? 6 : 12,
                              ),
                              child: stackPanels
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        infoPanel,
                                        Expanded(child: routePanel),
                                      ],
                                    )
                                  : Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        PositionedDirectional(
                                          start: 0,
                                          top: 0,
                                          bottom: 0,
                                          child: SingleChildScrollView(
                                            primary: false,
                                            child: infoPanel,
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
                                    compact: compact,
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
                                if (metrics.isNotEmpty)
                                  SizedBox(height: compact ? 8 : 18),
                              ],
                              if (metrics.isNotEmpty) ...[
                                Divider(
                                  height: 1,
                                  color: accent.withValues(alpha: 0.28),
                                ),
                                SizedBox(height: compact ? 6 : 14),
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
  const _JumpShipStatus({
    required this.ship,
    required this.tankShare,
    required this.fuel,
    required this.cargo,
    required this.rowGap,
  });

  final ShipLoadout? ship;
  final double? tankShare;
  final double? fuel;
  final double? cargo;
  final double rowGap;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final ranges = estimateJumpRanges(ship, fuel: fuel, cargo: cargo);
    String distance(double value, {bool estimated = true}) {
      final ly = tr('{distance} ly', {'distance': formatDecimal(value)});
      return estimated ? '≈ $ly' : ly;
    }

    final health = ship?.frameShiftDrive?.health;
    final boosts = ship?.fsdSuperchargesSinceReport ?? 0;
    final stale = health != null && ship?.fsdHealthStale == true;
    final facts = [
      for (final (label, share) in [
        (tr('Fuel'), tankShare),
        (tr('Hull'), ship?.hullHealth),
        (
          stale ? tr('Last reported FSD integrity') : tr('FSD integrity'),
          health,
        ),
      ])
        if (share != null && share.isFinite)
          _JumpFact(label, '${formatDecimal(share * 100, digits: 1)}%'),
    ];
    if (facts.isEmpty && boosts == 0 && ranges.maximum == null) {
      return const SizedBox.shrink();
    }
    return EdnaPanel(
      key: const ValueKey('frameshift-ship'),
      title: tr('Ship condition'),
      children: [
        if (facts.isNotEmpty)
          Column(
            mainAxisSize: MainAxisSize.min,
            spacing: rowGap,
            children: facts,
          ),
        if (boosts > 0) ...[
          if (facts.isNotEmpty) const SizedBox(height: 6),
          Text(
            boosts == 1
                ? tr('1 supercharge since last report')
                : tr('{count} supercharges since last report', {
                    'count': formatNumber(boosts),
                  }),
            style: theme.labelSmall?.copyWith(color: EdnaTheme.orange),
          ),
        ],
        if (ranges.maximum case final maximum?) ...[
          if (facts.isNotEmpty || boosts > 0) SizedBox(height: rowGap + 2),
          Tooltip(
            message: tr(
              'The game reports the maximum. Other ranges are estimated from ship mass, main tank fuel and cargo, without temporary boosts. Laden and unladen assume a full tank.',
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: rowGap,
              children: [
                Row(
                  children: [
                    Text(
                      tr('Jump range'),
                      style: theme.labelMedium?.copyWith(
                        color: EdnaTheme.orange,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Divider(
                        color: EdnaTheme.orange.withValues(alpha: .28),
                      ),
                    ),
                  ],
                ),
                if (ranges.laden case final laden?)
                  _JumpFact(tr('Laden'), distance(laden)),
                if (ranges.unladen case final unladen?)
                  _JumpFact(tr('Unladen'), distance(unladen)),
                _JumpFact(tr('Maximum'), distance(maximum, estimated: false)),
                if (ranges.current case final current?)
                  _JumpFact(tr('Current'), distance(current), highlight: true),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _JumpExplorationPanel extends StatelessWidget {
  const _JumpExplorationPanel(this.info, {required this.rowGap});

  final JumpExploration info;
  final double rowGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final cached = info.edsm == EdsmStatus.stale && info.listed > 0;
    final total = info.total;
    final status = edsmBodyStatus(
      cached ? EdsmStatus.ok : info.edsm,
      info.listed,
      info.known,
      total,
      countsOnly: true,
    );
    final edsm = [
      if (status != null)
        Text(
          status,
          style: theme.bodySmall?.copyWith(
            color:
                info.edsm == EdsmStatus.notKnown ||
                    (total != null && info.listed > 0 && info.listed != total)
                ? EdnaTheme.orange
                : info.edsm == EdsmStatus.ok && info.listed == total
                ? EdnaTheme.ok
                : null,
          ),
        ),
      if (cached)
        Text(
          tr('Cached EDSM data'),
          style: theme.labelSmall?.copyWith(
            color: EdnaTheme.textMediumEmphasis,
          ),
        ),
      if (info.value case final value?)
        Tooltip(
          message: tr(
            'Estimated scan and efficient mapping payouts for the bodies listed by EDSM, using community formulae. Excludes biological data.',
          ),
          child: _JumpFact(
            tr('Estimated value'),
            tr('≈ {credits}', {'credits': formatCredits(value)}),
            color: EdnaTheme.orange,
          ),
        ),
    ];
    final history = [
      if (info.historyAvailable == true) ...[
        _JumpFact(
          tr('Last visit'),
          info.lastVisit == null
              ? tr('No visit recorded')
              : formatDateTime(info.lastVisit!),
        ),
        if (info.fssDone)
          _JumpFact(tr('FSS scan'), tr('Fully scanned'), color: EdnaTheme.ok)
        else if (info.scanned > 0 || total != null)
          _JumpFact(
            tr('Bodies scanned'),
            total == null
                ? formatNumber(info.scanned)
                : '${formatNumber(info.scanned)} / ${formatNumber(total)}',
          ),
        if (info.mappingLeft != null || info.bioLeft != null)
          Tooltip(
            message: tr(
              'Known targets only. Each biological signal needs both a Codex entry and a completed analysis.',
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: rowGap,
              children: [
                if (info.mappingLeft case final count?)
                  _JumpFact(
                    tr('Still to map'),
                    formatNumber(count),
                    color: count > 0 ? EdnaTheme.orange : null,
                  ),
                if (info.bioLeft case final count?)
                  _JumpFact(
                    tr('Bio signals left'),
                    formatNumber(count),
                    color: count > 0 ? EdnaTheme.orange : null,
                  ),
              ],
            ),
          ),
      ],
    ];
    if (edsm.isEmpty && history.isEmpty) return const SizedBox.shrink();
    return EdnaPanel(
      key: const ValueKey('frameshift-exploration'),
      title: tr('Exploration'),
      children: [
        if (edsm.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: rowGap,
            children: edsm,
          ),
        if (edsm.isNotEmpty && history.isNotEmpty)
          Divider(height: 12, color: EdnaTheme.orange.withValues(alpha: .28)),
        if (history.isNotEmpty)
          Column(
            mainAxisSize: MainAxisSize.min,
            spacing: rowGap,
            children: history,
          ),
      ],
    );
  }
}

class _JumpFact extends StatelessWidget {
  const _JumpFact(this.label, this.value, {this.color, this.highlight = false});

  final String label;
  final String value;
  final Color? color;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontWeight: highlight ? FontWeight.w800 : null,
      color: highlight ? EdnaTheme.textHighEmphasis : null,
    );
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(label, style: style),
          Text(
            value,
            style: style?.copyWith(
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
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
    required this.compact,
    required this.title,
    required this.reason,
    required this.urgent,
  });

  final Animation<double> animation;
  final bool compact;
  final String title;
  final String reason;
  final bool urgent;

  @override
  Widget build(final BuildContext context) => Semantics(
    liveRegion: true,
    child: AnimatedBuilder(
      animation: animation,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 7 : 14,
        ),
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
