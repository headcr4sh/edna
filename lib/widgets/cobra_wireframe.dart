import 'dart:math' as math;

import 'package:edna/widgets/cobra_mesh.dart' as cobra;
import 'package:material_ui/material_ui.dart';

/// The startup ship. Only its canvas repaints as the ship turns.
class CobraWireframe extends StatefulWidget {
  const CobraWireframe({super.key});

  @override
  State<CobraWireframe> createState() => _CobraWireframeState();
}

class _CobraWireframeState extends State<CobraWireframe>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _CobraPainter(_turn, Theme.of(context).colorScheme.primary),
    ),
  );
}

class _CobraPainter extends CustomPainter {
  _CobraPainter(this.turn, this.accent) : super(repaint: turn);

  final Animation<double> turn;
  final Color accent;

  @override
  void paint(final Canvas canvas, final Size size) {
    // Two full turns per cycle, with a slower change in pitch and bank.
    final phase = turn.value * 2 * math.pi;
    final yaw = 2 * phase - 0.62;
    final pitch = 0.07 + 0.59 * math.cos(phase + 0.58);
    final bank = 0.15 * math.sin(phase + 0.5);
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final cb = math.cos(bank), sb = math.sin(bank);
    final scale = math.min(size.width / 310, size.height / 244);
    const distance = 500.0;
    final points = <Offset>[];
    for (final (x, y, z) in cobra.vertices) {
      final u = cy * x + sy * z;
      final depth = cy * z - sy * x;
      final v = cp * y - sp * depth;
      final perspective = distance / (distance - (sp * y + cp * depth));
      points.add(
        Offset(cb * u - sb * v, -sb * u - cb * v) * (scale * perspective),
      );
    }

    final outline = Path(), details = Path();
    for (final (index, style) in cobra.visibleEdges(points).indexed) {
      if (style == cobra.EdgeStyle.hidden) continue;
      final (start, end) = cobra.edges[index];
      final a = points[start], b = points[end];
      (style == cobra.EdgeStyle.outline ? outline : details)
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
    }

    canvas.translate(size.width / 2, size.height / 2);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = accent.withValues(alpha: 0.62)
      ..strokeWidth = 3
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(outline, pen);
    pen
      ..maskFilter = null
      ..color = Color.lerp(accent, Colors.white, 0.30)!
      ..strokeWidth = 1.25;
    canvas.drawPath(details, pen);
    pen
      ..color = Color.lerp(accent, Colors.white, 0.76)!
      ..strokeWidth = 1.7;
    canvas.drawPath(outline, pen);
  }

  @override
  bool shouldRepaint(final _CobraPainter old) =>
      turn != old.turn || accent != old.accent;
}
