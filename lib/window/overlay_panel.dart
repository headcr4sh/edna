import 'dart:math' as math;

import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

typedef OverlayAppearance = ({
  int horizontalCurvature,
  int verticalCurvature,
  int backgroundOpacity,
});

const OverlayAppearance defaultOverlayAppearance = (
  horizontalCurvature: 25,
  verticalCurvature: 25,
  backgroundOpacity: 75,
);

/// The opacity the background may have, in percent, in the preferences and
/// with the wheel of the X52 alike: with less it would seem to be gone.
const int minOverlayOpacity = 30, maxOverlayOpacity = 100;

/// Shares the glass setting between overlay panels and docking diagrams.
class OverlayBackgroundOpacity extends InheritedWidget {
  const OverlayBackgroundOpacity({
    super.key,
    required this.percent,
    required super.child,
  });

  final int percent;

  @override
  bool updateShouldNotify(final OverlayBackgroundOpacity oldWidget) =>
      percent != oldWidget.percent;
}

/// Shared colours and type for the helmet display.
abstract final class OverlayStyle {
  static const _bodySize = 14.0;
  static const _boxFontScale = 1.25;

  static const cyan = Color(0xff65d2d7);
  static const amber = Color(0xffff8c16);
  static const text = Color(0xffeef6f7);
  static const muted = Color(0xff9aaeb0);

  /// Paint alpha for glass, accounting for the X11 host's alpha multiplication.
  static double glassAlpha(final BuildContext context) {
    final percent = context
        .dependOnInheritedWidgetOfExactType<OverlayBackgroundOpacity>()
        ?.percent;
    final opacity =
        (percent ?? defaultOverlayAppearance.backgroundOpacity) / 100;
    return defaultTargetPlatform == TargetPlatform.linux
        ? math.sqrt(opacity)
        : opacity;
  }

  static const title = TextStyle(
    fontFamily: EdnaTheme.fontFamily,
    fontFamilyFallback: EdnaTheme.fontFallback,
    fontSize: 18 * _boxFontScale,
    fontWeight: FontWeight.w400,
    letterSpacing: .65,
    color: text,
    decoration: TextDecoration.none,
  );

  static const body = TextStyle(
    fontFamily: EdnaTheme.bodyFontFamily,
    fontSize: _bodySize,
    fontWeight: FontWeight.w400,
    color: text,
    decoration: TextDecoration.none,
  );

  static final panelBody = body.copyWith(fontSize: _bodySize * _boxFontScale);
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
      painter: _HelmetGlass(OverlayStyle.glassAlpha(context)),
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
          style: OverlayStyle.panelBody,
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
  const _HelmetGlass(this.alpha);

  final double alpha;

  @override
  void paint(final Canvas canvas, final Size size) {
    const cyan = OverlayStyle.cyan;
    const left = .5, top = .5;
    final right = size.width - .5, bottom = size.height - .5;
    final pane = Rect.fromLTRB(left, top, right, bottom);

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
    canvas.drawRect(pane, paint);

    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = cyan.withValues(alpha: .44);
    canvas.drawLine(pane.topLeft, pane.topRight, paint);
    canvas.drawLine(pane.bottomLeft, pane.bottomRight, paint);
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
  bool shouldRepaint(final _HelmetGlass oldDelegate) =>
      alpha != oldDelegate.alpha;
}
