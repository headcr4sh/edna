import 'package:material_ui/material_ui.dart';

/// The outline of the panels, tiles and buttons of Elite Dangerous: a plain
/// rectangle, square cornered, as the menus and the panels of the cockpit
/// draw them.
class HudBorder extends OutlinedBorder {
  const HudBorder({super.side, this.glow});

  /// If set, the panel is lit in this colour, as the tiles of the game's
  /// menus are: a flat, translucent fill, a little brighter at the top.
  final Color? glow;

  @override
  HudBorder copyWith({final BorderSide? side, final Color? glow}) =>
      HudBorder(side: side ?? this.side, glow: glow ?? this.glow);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getOuterPath(final Rect rect, {final TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  Path getInnerPath(final Rect rect, {final TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(side.width));

  @override
  void paint(
    final Canvas canvas,
    final Rect rect, {
    final TextDirection? textDirection,
  }) {
    final glow = this.glow;
    if (glow != null) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              glow.withValues(alpha: 0.13),
              glow.withValues(alpha: 0.07),
            ],
          ).createShader(rect),
      );
    }
    if (side.style != BorderStyle.none && side.width > 0) {
      canvas.drawRect(
        rect.deflate(side.width / 2),
        side.toPaint()..strokeJoin = StrokeJoin.miter,
      );
    }
  }

  @override
  ShapeBorder scale(final double t) =>
      HudBorder(side: side.scale(t), glow: glow);

  @override
  ShapeBorder? lerpFrom(final ShapeBorder? a, final double t) => a is HudBorder
      ? HudBorder(side: BorderSide.lerp(a.side, side, t), glow: glow)
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(final ShapeBorder? b, final double t) => b is HudBorder
      ? HudBorder(side: BorderSide.lerp(side, b.side, t), glow: glow)
      : super.lerpTo(b, t);

  @override
  bool operator ==(final Object other) =>
      other is HudBorder && other.side == side && other.glow == glow;

  @override
  int get hashCode => Object.hash(side, glow);
}

/// [HudBorder] for text fields: a square frame.
///
/// The frame is always [borderSide] wide, whatever the state of the field:
/// only its colour and its [glow] change, so the field never moves.
class HudInputBorder extends InputBorder {
  const HudInputBorder({
    super.borderSide = const BorderSide(),
    this.glow = false,
  });

  /// Whether the frame bleeds light, as a focused field does.
  final bool glow;

  @override
  bool get isOutline => true;

  @override
  HudInputBorder copyWith({final BorderSide? borderSide, final bool? glow}) =>
      HudInputBorder(
        borderSide: borderSide ?? this.borderSide,
        glow: glow ?? this.glow,
      );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  Path getOuterPath(final Rect rect, {final TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  Path getInnerPath(final Rect rect, {final TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(borderSide.width));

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
    final outline = rect.deflate(borderSide.width / 2);
    if (glow) {
      canvas.drawRect(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = borderSide.color.withValues(alpha: 0.45)
          ..strokeWidth = borderSide.width + 3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    canvas.drawRect(
      outline,
      borderSide.toPaint()..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  ShapeBorder scale(final double t) =>
      HudInputBorder(borderSide: borderSide.scale(t), glow: glow);

  @override
  ShapeBorder? lerpFrom(final ShapeBorder? a, final double t) =>
      a is HudInputBorder
      ? HudInputBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          glow: t < 0.5 ? a.glow : glow,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(final ShapeBorder? b, final double t) =>
      b is HudInputBorder
      ? HudInputBorder(
          borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
          glow: t < 0.5 ? glow : b.glow,
        )
      : super.lerpTo(b, t);

  @override
  bool operator ==(final Object other) =>
      other is HudInputBorder &&
      other.borderSide == borderSide &&
      other.glow == glow;

  @override
  int get hashCode => Object.hash(borderSide, glow);
}
