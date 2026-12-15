import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/hud_row.dart';
import 'package:material_ui/material_ui.dart';

/// An on/off control the way the game draws one: square brackets around a
/// lit square when it is on, and around nothing when it is off. On a lit
/// [HudRow] it is drawn black.
class HudToggle extends StatelessWidget {
  const HudToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.color,
    this.semanticLabel,
    this.shrinkWrap = false,
  });

  final bool value;

  /// Called with the new value; null disables the toggle.
  final ValueChanged<bool>? onChanged;

  /// Defaults to the accent colour of the HUD.
  final Color? color;

  final String? semanticLabel;

  /// Whether the toggle may be smaller than the minimal tap target, for rows
  /// that react to a tap themselves.
  final bool shrinkWrap;

  static const double _glyph = 22;

  @override
  Widget build(final BuildContext context) {
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    final base = HudRow.isLit(context)
        ? HudRow.onLit
        : color ?? EdnaTheme.orange;
    final paint = enabled ? base : base.withValues(alpha: 0.38);
    final side = shrinkWrap ? _glyph + 8 : kMinInteractiveDimension;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      child: InkResponse(
        onTap: enabled ? () => onChanged(!value) : null,
        // A row which flips the toggle itself is the one stop for the keys.
        canRequestFocus: !HudRow.isTappable(context),
        radius: side / 2,
        highlightShape: BoxShape.rectangle,
        hoverColor: base.withValues(alpha: 0.12),
        focusColor: base.withValues(alpha: 0.2),
        splashColor: base.withValues(alpha: 0.2),
        child: SizedBox.square(
          dimension: side,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value ? 1 : 0),
              duration: const Duration(milliseconds: 120),
              builder: (context, lit, _) => CustomPaint(
                size: const Size.square(_glyph),
                painter: HudTogglePainter(color: paint, lit: lit),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the brackets of a [HudToggle] and, as far as [lit] (0 to 1) says,
/// the square inside them.
class HudTogglePainter extends CustomPainter {
  const HudTogglePainter({required this.color, required this.lit});

  final Color color;
  final double lit;

  @override
  void paint(final Canvas canvas, final Size size) {
    final s = size.shortestSide;
    final stroke = (s / 11).clamp(1.5, 3.0);
    final serif = s * 0.22;
    final top = stroke / 2;
    final bottom = s - stroke / 2;
    final left = stroke / 2;
    final right = s - stroke / 2;
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.square;
    canvas.drawPath(
      Path()
        ..moveTo(left + serif, top)
        ..lineTo(left, top)
        ..lineTo(left, bottom)
        ..lineTo(left + serif, bottom)
        ..moveTo(right - serif, top)
        ..lineTo(right, top)
        ..lineTo(right, bottom)
        ..lineTo(right - serif, bottom),
      pen,
    );
    if (lit <= 0) return;
    final square = s * 0.46 * lit;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(s / 2, s / 2),
        width: square,
        height: square,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(final HudTogglePainter old) =>
      old.color != color || old.lit != lit;
}
