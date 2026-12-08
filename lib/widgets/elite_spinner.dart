import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';

class EliteSpinner extends StatefulWidget {
  final String? message;
  final double size;

  const EliteSpinner({super.key, this.message, this.size = 90.0});

  @override
  State<EliteSpinner> createState() => _EliteSpinnerState();
}

class _EliteSpinnerState extends State<EliteSpinner>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return CustomPaint(
                size: Size(widget.size, widget.size),
                painter: _EliteSpinnerPainter(progress: _controller.value),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            (widget.message ?? tr('Initializing system diagnostics...'))
                .toUpperCase(),
            style: TextStyle(
              color: EdnaTheme.orange,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 2.0,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Please stand by').toUpperCase(),
            style: const TextStyle(
              color: EdnaTheme.textDisabled,
              fontSize: 10,
              letterSpacing: 1.5,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _EliteSpinnerPainter extends CustomPainter {
  final double progress;

  _EliteSpinnerPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Outer ring paint
    final outerRingPaint = Paint()
      ..color = EdnaTheme.darkOrange.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, radius - 4, outerRingPaint);

    // Rotating segmented arcs (outer)
    final arcPaint = Paint()
      ..color = EdnaTheme.orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    final angle = progress * 2 * math.pi;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    // Draw 3 HUD radar segments
    for (int i = 0; i < 3; i++) {
      final startAngle = i * (2 * math.pi / 3);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius - 4),
        startAngle,
        math.pi / 3,
        false,
        arcPaint,
      );
    }
    canvas.restore();

    // Inner counter-rotating hexagon / triangle scanner
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-angle * 1.5);

    final innerArcPaint = Paint()
      ..color = EdnaTheme.orange.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: radius - 18),
      0,
      math.pi * 0.75,
      false,
      innerArcPaint,
    );

    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: radius - 18),
      math.pi,
      math.pi * 0.75,
      false,
      innerArcPaint,
    );
    canvas.restore();

    // Center core pulse dot
    final centerDotPaint = Paint()
      ..color = EdnaTheme.orange
      ..style = PaintingStyle.fill;
    final pulseRadius = 4.0 + 2.0 * math.sin(progress * 2 * math.pi);
    canvas.drawCircle(center, pulseRadius, centerDotPaint);
  }

  @override
  bool shouldRepaint(covariant _EliteSpinnerPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
