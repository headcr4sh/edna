import 'dart:math' as math;

import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

/// Shared colours and type for the helmet display.
abstract final class OverlayStyle {
  static const cyan = Color(0xff65d2d7);
  static const amber = Color(0xffff8c16);
  static const text = Color(0xffeef6f7);
  static const muted = Color(0xff9aaeb0);
  static const glassOpacity = .75;

  /// Paint alpha for glass, accounting for the X11 host's alpha multiplication.
  static double get glassAlpha => defaultTargetPlatform == TargetPlatform.linux
      ? math.sqrt(glassOpacity)
      : glassOpacity;

  static const title = TextStyle(
    fontFamily: EdnaTheme.fontFamily,
    fontFamilyFallback: EdnaTheme.fontFallback,
    fontSize: 18,
    fontWeight: FontWeight.w400,
    letterSpacing: .65,
    color: text,
    decoration: TextDecoration.none,
  );

  static const body = TextStyle(
    fontFamily: EdnaTheme.bodyFontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: text,
    decoration: TextDecoration.none,
  );
}

/// Dark glass with a cyan rim and an optional heading for helmet content.
class OverlayPanel extends StatelessWidget {
  const OverlayPanel({super.key, required this.child, this.title});

  final String? title;
  final Widget child;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    final heading = title;
    return CustomPaint(
      painter: const _HelmetGlass(),
      child: Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(
            primary: OverlayStyle.cyan,
            secondary: OverlayStyle.amber,
            onSurface: OverlayStyle.text,
            onSurfaceVariant: OverlayStyle.muted,
          ),
        ),
        child: DefaultTextStyle.merge(
          style: OverlayStyle.body,
          child: heading == null
              ? child
              : Padding(
                  padding: const EdgeInsets.only(left: 1, right: 1, bottom: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(13, 10, 13, 7),
                        child: Semantics(
                          header: true,
                          child: Text(
                            heading.toUpperCase(),
                            style: OverlayStyle.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0x4654b3b8),
                      ),
                      Flexible(child: child),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _HelmetGlass extends CustomPainter {
  const _HelmetGlass();

  @override
  void paint(final Canvas canvas, final Size size) {
    const cyan = OverlayStyle.cyan;
    const left = .5, top = .5;
    final right = size.width - .5, bottom = size.height - .5;
    final centre = size.width / 2;
    final bow = math.min(6.0, size.width * .015);
    final upper = Path()
      ..moveTo(left, top)
      ..quadraticBezierTo(centre, top + bow, right, top);
    final lower = Path()
      ..moveTo(right, bottom)
      ..quadraticBezierTo(centre, bottom - bow, left, bottom);
    final pane = Path.from(upper)
      ..lineTo(right, bottom)
      ..quadraticBezierTo(centre, bottom - bow, left, bottom)
      ..close();

    final alpha = OverlayStyle.glassAlpha;
    final bounds = Offset.zero & size;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xff0d1b20).withValues(alpha: alpha),
          const Color(0xff060b0e).withValues(alpha: alpha),
          const Color(0xff040809).withValues(alpha: alpha),
          const Color(0xff102023).withValues(alpha: alpha),
        ],
        stops: const [0, .13, .92, 1],
      ).createShader(bounds);
    canvas.drawPath(pane, paint);

    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = cyan.withValues(alpha: .44);
    canvas.drawPath(upper, paint);
    canvas.drawPath(lower, paint);
    paint.color = cyan.withValues(alpha: .24);
    canvas.drawLine(Offset(left, top), Offset(left, bottom), paint);
    canvas.drawLine(Offset(right, top), Offset(right, bottom), paint);

    paint
      ..color = cyan
      ..strokeWidth = 1.5;
    const tick = 10.0;
    for (final (x, dx) in [(left, 1), (right, -1)]) {
      for (final (y, dy) in [(top, 1), (bottom, -1)]) {
        canvas.drawLine(Offset(x, y), Offset(x + dx * tick, y), paint);
        canvas.drawLine(Offset(x, y), Offset(x, y + dy * tick), paint);
      }
    }
  }

  @override
  bool shouldRepaint(final _HelmetGlass oldDelegate) => false;
}
