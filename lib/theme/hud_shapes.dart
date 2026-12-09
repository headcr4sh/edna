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
      final top = rect.top + 0.75;
      canvas
        ..drawLine(
          Offset(rect.left + c, top),
          Offset(rect.right, top),
          Paint()
            ..color = glow.withValues(alpha: 0.7)
            ..strokeWidth = 4
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        )
        ..drawLine(
          Offset(rect.left + c, top),
          Offset(rect.right, top),
          Paint()
            ..color = Color.lerp(glow, Colors.white, 0.25)!
            ..strokeWidth = 1.5,
        );
    }
    if (side.style != BorderStyle.none && side.width > 0) {
      final outline = _path(rect.deflate(side.width / 2));
      if (glow != null) {
        // Bloom: the lit frame bleeds light into the dark around it.
        canvas.drawPath(
          outline,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = glow.withValues(alpha: 0.35)
            ..strokeWidth = side.width + 3
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawPath(outline, side.toPaint()..strokeJoin = StrokeJoin.miter);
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

/// [HudCutBorder] for text fields: the same outline with two cut corners.
///
/// The frame is always [borderSide] wide, whatever the state of the field:
/// only its colour and its [glow] change, so the field never moves.
class HudCutInputBorder extends InputBorder {
  const HudCutInputBorder({
    super.borderSide = const BorderSide(),
    this.cut = 8,
    this.glow = false,
  });

  final double cut;

  /// Whether the frame bleeds light, as a focused field does.
  final bool glow;

  @override
  bool get isOutline => true;

  @override
  HudCutInputBorder copyWith({
    final BorderSide? borderSide,
    final bool? glow,
  }) => HudCutInputBorder(
    borderSide: borderSide ?? this.borderSide,
    cut: cut,
    glow: glow ?? this.glow,
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  Path getOuterPath(final Rect rect, {final TextDirection? textDirection}) =>
      HudCutBorder(cut: cut).getOuterPath(rect);

  @override
  Path getInnerPath(final Rect rect, {final TextDirection? textDirection}) =>
      HudCutBorder(cut: cut).getOuterPath(rect.deflate(borderSide.width));

  @override
  void paint(
    final Canvas canvas,
    final Rect rect, {
    final double? gapStart,
    final double gapExtent = 0,
    final double gapPercentage = 0,
    final TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none) return;
    final outline = HudCutBorder(
      cut: cut,
    ).getOuterPath(rect.deflate(borderSide.width / 2));
    if (glow) {
      canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = borderSide.color.withValues(alpha: 0.45)
          ..strokeWidth = borderSide.width + 3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    canvas.drawPath(
      outline,
      borderSide.toPaint()..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  ShapeBorder scale(final double t) => HudCutInputBorder(
    borderSide: borderSide.scale(t),
    cut: cut * t,
    glow: glow,
  );

  @override
  ShapeBorder? lerpFrom(final ShapeBorder? a, final double t) =>
      a is HudCutInputBorder
      ? HudCutInputBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          cut: cut,
          glow: t < 0.5 ? a.glow : glow,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(final ShapeBorder? b, final double t) =>
      b is HudCutInputBorder
      ? HudCutInputBorder(
          borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
          cut: cut,
          glow: t < 0.5 ? glow : b.glow,
        )
      : super.lerpTo(b, t);

  @override
  bool operator ==(final Object other) =>
      other is HudCutInputBorder &&
      other.borderSide == borderSide &&
      other.cut == cut &&
      other.glow == glow;

  @override
  int get hashCode => Object.hash(borderSide, cut, glow);
}
