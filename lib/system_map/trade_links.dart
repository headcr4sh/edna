part of 'system_orbits.dart';

extension on TradeLinkMode {
  TradeLinkMode get next =>
      TradeLinkMode.values[(index + 1) % TradeLinkMode.values.length];

  String get label => switch (this) {
    TradeLinkMode.off => tr('Off'),
    TradeLinkMode.focus => tr('Focus'),
    TradeLinkMode.all => tr('All'),
  };

  List<EconomyConnection> visible(
    List<EconomyConnection> links,
    Set<int> ids,
  ) => switch (this) {
    TradeLinkMode.off => const [],
    TradeLinkMode.all => links,
    TradeLinkMode.focus => [
      for (final link in links)
        if (ids.contains(link.source.marketId) ||
            ids.contains(link.target.marketId))
          link,
    ],
  };
}

class _TradeArrows extends CustomPainter {
  const _TradeArrows(this.mode);
  final TradeLinkMode mode;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final arrow = Path()
      ..moveTo(3, 0)
      ..lineTo(21, 0)
      ..moveTo(16, -5)
      ..lineTo(21, 0)
      ..lineTo(16, 5);
    void drawArrow(double y, bool active) {
      paint.color = active ? Colors.white : EdnaTheme.orange;
      canvas.drawPath(arrow.shift(Offset(0, y)), paint);
    }

    drawArrow(7, mode != TradeLinkMode.off);
    drawArrow(17, mode == TradeLinkMode.all);
  }

  @override
  bool shouldRepaint(_TradeArrows old) => old.mode != mode;
}

typedef _Anchor = ({Offset center, double radius});

Widget _tradeLayer(
  List<EconomyConnection> links,
  _OrbitLayout layout,
  _Pose pose,
  Size size,
  bool reduceMotion,
) {
  _Anchor anchor(Offset cell, double radius) =>
      (center: cell * pose.scale + pose.offset, radius: radius * pose.scale);
  final bodies = {
    for (final entry in layout.cells.entries)
      ?entry.key.body.id: anchor(entry.value, layout.tiles[entry.key]!.radius),
  };
  final stations = {
    for (final (:marker, :rect) in layout.markers)
      if (marker.station != null || marker.site != null)
        marker.marketId: anchor(
          rect.center,
          marker.connectorRadius * _facilityScale,
        ),
  };
  // Several settlements can project the same economy from the same planet.
  final lanes = <(_Anchor, _Anchor, bool), Set<String>>{};
  for (final link in links) {
    final from = link.source.surface
        ? bodies[link.source.parentId]
        : stations[link.source.marketId];
    final to = link.target.surface
        ? bodies[link.target.parentId]
        : stations[link.target.marketId];
    if (from == null ||
        to == null ||
        from == to ||
        !economyColors.containsKey(link.economy)) {
      continue;
    }
    (lanes[(from, to, link.strong)] ??= {}).add(link.economy);
  }
  final arcs = <_TradeArc>[];
  final viewport = (Offset.zero & size).inflate(6);
  for (final entry in lanes.entries) {
    final (from, to, strong) = entry.key;
    final delta = to.center - from.center;
    final length = delta.distance;
    if (length < 2) continue;
    final normal = Offset(-delta.dy, delta.dx) / length;
    final middle = (from.center + to.center) / 2;
    for (final (index, economy) in (entry.value.toList()..sort()).indexed) {
      // Leave enough room for a large planet next to a small station.
      final bend =
          math.max(
            (length * .46).clamp(20.0, 100.0),
            math.max(from.radius, to.radius),
          ) +
          index * 16;
      final control = middle + normal * bend;
      Offset edge(_Anchor end) {
        final v = control - end.center;
        return end.center + v * (end.radius / v.distance);
      }

      final start = edge(from), end = edge(to);
      final span = (end - start).distance;
      if (span < 3) continue;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
      if (!path.getBounds().overlaps(viewport)) continue;
      arcs.add(
        _TradeArc(path, start, end, economyColors[economy]!, index, strong),
      );
    }
  }
  if (arcs.isEmpty) return const SizedBox.shrink();
  return IgnorePointer(
    child: RepaintBoundary(
      child: _TradeFlow(arcs, reduceMotion, key: const ValueKey('trade-flow')),
    ),
  );
}

class _TradeFlow extends StatefulWidget {
  const _TradeFlow(this.arcs, this.reduceMotion, {super.key});
  final List<_TradeArc> arcs;
  final bool reduceMotion;

  @override
  State<_TradeFlow> createState() => _TradeFlowState();
}

class _TradeFlowState extends State<_TradeFlow>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.reduceMotion) _clock.repeat();
  }

  @override
  void didUpdateWidget(_TradeFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _TradePainter(widget.arcs, _clock));
}

class _TradeArc {
  _TradeArc(
    this.path,
    this.start,
    Offset end,
    Color color,
    int lane,
    this.strong,
  ) : step =
          (end - start) /
          math.max(1, ((end - start).distance / 240).round()).toDouble(),
      phase = (color.b + color.g * .37 + lane * .23) % 1,
      colors = [
        color.withValues(alpha: .28),
        color,
        Color.lerp(color, Colors.white, .87)!,
        color.withValues(alpha: .28),
        color.withValues(alpha: .28),
      ];
  final bool strong;
  final Path path;
  final Offset start, step;
  final double phase;
  final List<Color> colors;
}

class _TradePainter extends CustomPainter {
  _TradePainter(this.arcs, this.clock) : super(repaint: clock);
  final List<_TradeArc> arcs;
  final Animation<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()..style = PaintingStyle.stroke;
    for (final arc in arcs) {
      // Project a repeating light trail along the chord. The curve stays
      // static while the bright leading edge travels towards the receiver.
      final origin = arc.start + arc.step * (clock.value + arc.phase);
      stroke.shader = ui.Gradient.linear(
        origin,
        origin + arc.step,
        arc.colors,
        const [0, .31, .34, .36, 1],
        TileMode.repeated,
      );
      for (final (width, alpha) in const [(8.0, .07), (4.0, .16), (1.6, 1.0)]) {
        stroke.strokeWidth = width * (arc.strong ? 1.75 : 1);
        stroke.color = Colors.white.withValues(alpha: alpha);
        canvas.drawPath(arc.path, stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_TradePainter oldDelegate) => oldDelegate.arcs != arcs;
}
