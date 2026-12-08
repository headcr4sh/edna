import 'package:material_ui/material_ui.dart';

/// The outline of the panels of the Elite Dangerous HUD: rectangles with two
/// opposite corners - top left and bottom right - cut off at 45 degrees.
class HudCutBorder extends OutlinedBorder {
  const HudCutBorder({this.cut = 10, super.side, this.glow});

  /// If set, the panel glows in this colour: a gradient from the top edge, a
  /// bright rule along the top and ticks in the uncut corners - the look of
  /// a hologram projected by the cockpit.
  final Color? glow;

  /// How far the corners are cut, in logical pixels.
  final double cut;

  @override
  HudCutBorder copyWith({
    final BorderSide? side,
    final double? cut,
    final Color? glow,
  }) => HudCutBorder(
    cut: cut ?? this.cut,
    side: side ?? this.side,
    glow: glow ?? this.glow,
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  Path _path(final Rect rect) {
    final c = cut.clamp(0, rect.shortestSide / 2).toDouble();
    return Path()
      ..moveTo(rect.left + c, rect.top)
      ..lineTo(rect.right, rect.top)
      ..lineTo(rect.right, rect.bottom - c)
      ..lineTo(rect.right - c, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..lineTo(rect.left, rect.top + c)
      ..close();
  }

  @override
  Path getOuterPath(final Rect rect, {final TextDirection? textDirection}) =>
      _path(rect);

  @override
  Path getInnerPath(final Rect rect, {final TextDirection? textDirection}) =>
      _path(rect.deflate(side.width));

  @override
  void paint(
    final Canvas canvas,
    final Rect rect, {
    final TextDirection? textDirection,
  }) {
    final glow = this.glow;
    if (glow != null) {
      final path = _path(rect);
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              glow.withValues(alpha: 0.22),
              glow.withValues(alpha: 0.06),
              glow.withValues(alpha: 0.02),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(rect),
      );
      final c = cut.clamp(0, rect.shortestSide / 2).toDouble();
      // The bright rule along the top.
      canvas.drawLine(
        Offset(rect.left + c, rect.top + 0.75),
        Offset(rect.right, rect.top + 0.75),
        Paint()
          ..color = glow.withValues(alpha: 0.9)
          ..strokeWidth = 1.5,
      );
    }
    if (side.style != BorderStyle.none && side.width > 0) {
      canvas.drawPath(
        _path(rect.deflate(side.width / 2)),
        side.toPaint()..strokeJoin = StrokeJoin.miter,
      );
    }
    if (glow != null) {
      // Ticks in the two corners which are not cut.
      final tick = Paint()
        ..color = glow
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.butt;
      const t = 10.0;
      final r = rect.deflate(1.25);
      canvas
        ..drawLine(Offset(r.right - t, r.top), Offset(r.right, r.top), tick)
        ..drawLine(Offset(r.right, r.top), Offset(r.right, r.top + t), tick)
        ..drawLine(Offset(r.left, r.bottom - t), Offset(r.left, r.bottom), tick)
        ..drawLine(
          Offset(r.left, r.bottom),
          Offset(r.left + t, r.bottom),
          tick,
        );
    }
  }

  @override
  ShapeBorder scale(final double t) =>
      HudCutBorder(cut: cut * t, side: side.scale(t), glow: glow);

  @override
  ShapeBorder? lerpFrom(final ShapeBorder? a, final double t) =>
      a is HudCutBorder
      ? HudCutBorder(
          cut: a.cut + (cut - a.cut) * t,
          side: BorderSide.lerp(a.side, side, t),
          glow: glow,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(final ShapeBorder? b, final double t) => b is HudCutBorder
      ? HudCutBorder(
          cut: cut + (b.cut - cut) * t,
          side: BorderSide.lerp(side, b.side, t),
          glow: glow,
        )
      : super.lerpTo(b, t);

  @override
  bool operator ==(final Object other) =>
      other is HudCutBorder &&
      other.cut == cut &&
      other.side == side &&
      other.glow == glow;

  @override
  int get hashCode => Object.hash(cut, side, glow);
}

/// The screen of a cockpit rather than a sheet of paper: a warm glow of the
/// HUD colour behind everything, a vignette, a faint grid like the one of
/// the galaxy map and fine scan lines. Drawn behind everything.
class HudBackdrop extends StatelessWidget {
  const HudBackdrop({super.key, required this.accent, required this.child});

  final Color accent;
  final Widget child;

  @override
  Widget build(final BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -1.1),
                radius: 1.5,
                colors: [
                  Color.lerp(const Color(0xFF070605), accent, 0.20)!,
                  Color.lerp(const Color(0xFF070605), accent, 0.06)!,
                  const Color(0xFF050504),
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
            child: CustomPaint(painter: _Holo(accent)),
          ),
        ),
      ),
      child,
    ],
  );
}

class _Holo extends CustomPainter {
  const _Holo(this.accent);

  final Color accent;

  @override
  void paint(final Canvas canvas, final Size size) {
    final grid = Paint()
      ..color = accent.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 64) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += 64) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final scan = Paint()
      ..color = accent.withValues(alpha: 0.03)
      ..strokeWidth = 1;
    for (var y = 0.0; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scan);
    }
  }

  @override
  bool shouldRepaint(final _Holo old) => old.accent != accent;
}
