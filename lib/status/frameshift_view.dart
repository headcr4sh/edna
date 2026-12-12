import 'dart:math' as math;

import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/ship/ship_fuel.dart';
import 'package:edna/system_map/system_body.dart' show starClassName;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:material_ui/material_ui.dart';

/// Explore's display while the ship is making a hyperspace jump.
class FrameshiftView extends StatefulWidget {
  const FrameshiftView({
    super.key,
    required this.leg,
    required this.status,
    this.fuelCapacity,
    this.hasFuelScoop = false,
  });

  final HyperspaceLeg leg;
  final Status status;
  final double? fuelCapacity;
  final bool hasFuelScoop;

  @override
  State<FrameshiftView> createState() => _FrameshiftViewState();
}

class _FrameshiftViewState extends State<FrameshiftView>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
    value: 0.35,
  );

  @override
  void initState() {
    super.initState();
    HudFx.enabled.addListener(_updateMotion);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  void _updateMotion() {
    if (HudFx.animate(context)) {
      if (!_animation.isAnimating) _animation.repeat();
    } else {
      _animation.stop();
    }
  }

  @override
  void dispose() {
    HudFx.enabled.removeListener(_updateMotion);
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
    final warn =
        status.online &&
        !leg.taxi &&
        !status.inTaxi &&
        !status.telepresenceMulticrew &&
        needsRefuelling(lowFuel: status.lowFuel, tankShare: share);
    final titleStyle = theme.titleLarge?.copyWith(
      color: EdnaTheme.orange,
      fontWeight: FontWeight.bold,
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Material(
            color: EdnaTheme.panelBg,
            shape: EdnaTheme.panelShape(),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 190,
                  child: CustomPaint(
                    painter: _HyperspacePainter(_animation),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          tr('Hyperspace jump'),
                          style: titleStyle?.copyWith(
                            shadows: HudFx.textBloom(EdnaTheme.orange),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _JumpDetail(
                              label: tr('Departure'),
                              value: leg.origin ?? tr('Unknown'),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Icon(
                              Icons.arrow_forward,
                              color: EdnaTheme.orange,
                            ),
                          ),
                          Expanded(
                            child: _JumpDetail(
                              label: tr('Arrival'),
                              value: leg.destination,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 26,
                        runSpacing: 12,
                        children: [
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
                        ],
                      ),
                      if (warn) ...[
                        const SizedBox(height: 20),
                        _RefuelWarning(
                          animation: _animation,
                          title: scoopable == true && widget.hasFuelScoop
                              ? tr('Scoop fuel on arrival')
                              : tr('Refuel as soon as possible'),
                          reason:
                              share != null && fuel != null && capacity != null
                              ? tr('Fuel low: {fuel} t of {capacity} t', {
                                  'fuel': formatDecimal(fuel, digits: 1),
                                  'capacity': formatDecimal(
                                    capacity,
                                    digits: 1,
                                  ),
                                })
                              : tr('Fuel low'),
                        ),
                      ],
                    ],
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

class _JumpDetail extends StatelessWidget {
  const _JumpDetail({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.labelMedium?.copyWith(color: EdnaTheme.label)),
        Text(value, style: theme.titleMedium?.copyWith(color: color)),
      ],
    );
  }
}

class _RefuelWarning extends StatelessWidget {
  const _RefuelWarning({
    required this.animation,
    required this.title,
    required this.reason,
  });

  final Animation<double> animation;
  final String title;
  final String reason;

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
                    ),
                  ),
                  Text(reason),
                ],
              ),
            ),
          ],
        ),
      ),
      builder: (final context, final child) {
        final pulse = (1 + math.cos(animation.value * 2 * math.pi)) / 2;
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: EdnaTheme.warn.withValues(alpha: 0.10 + pulse * 0.10),
            shape: EdnaTheme.panelShape(
              color: EdnaTheme.warn.withValues(alpha: 0.60 + pulse * 0.40),
              holo: false,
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
  static const _blue = Color(0xFF72CFFF);
  static const _white = Color(0xFFE5F6FF);

  static final _stars = _starField();

  static List<({double angle, double phase, double length})> _starField() {
    final random = math.Random(47);
    return [
      for (var i = 0; i < 96; i++)
        (
          angle: random.nextDouble() * 2 * math.pi,
          phase: random.nextDouble(),
          length: 0.08 + random.nextDouble() * 0.23,
        ),
    ];
  }

  @override
  void paint(final Canvas canvas, final Size size) {
    final bounds = Offset.zero & size;
    final centre = Offset(size.width * 0.56, size.height * 0.59);
    final reach = math.max(size.width, size.height);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.12, 0.18),
          colors: const [
            Color(0xFF154A66),
            Color(0xFF10243C),
            Color(0xFF080B17),
          ],
          stops: const [0, 0.36, 1],
          radius: 0.66,
        ).createShader(bounds),
    );

    canvas.save();
    canvas.clipRect(bounds);
    final light = Paint()..strokeCap = StrokeCap.round;
    for (final (angle: angle, phase: offset, length: length) in _stars) {
      final phase = (animation.value + offset) % 1;
      final glow = math.sin(phase * math.pi);
      final axis = Offset(math.cos(angle), math.sin(angle));
      final head = phase * phase * reach;
      final tail = head * (1 - length);
      light
        ..strokeWidth = 0.6 + 1.1 * phase
        ..color = (offset > 0.82 ? _white : _blue).withValues(
          alpha: glow * 0.68,
        );
      canvas.drawLine(centre + axis * tail, centre + axis * head, light);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(final _HyperspacePainter oldDelegate) =>
      oldDelegate.animation != animation;
}
