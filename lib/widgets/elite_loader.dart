import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:material_ui/material_ui.dart';

/// The loader of Elite Dangerous: a hexagon of 24 triangles, with light
/// running around its outer and its inner ring.
///
/// Shape, order and timing are those of the "Elite Dangerous Inspired Loader -
/// Pure CSS" by James Panter, https://codepen.io/jpanter/pen/PWWQXK (MIT, see
/// assets/licenses/EliteLoader-MIT.txt); the glow is half as strong.
///
/// It shows that something is going on, so it moves without the HUD effects
/// too ([HudFx.enabled]), only without the glow then. It stands still if the
/// system asks for less motion.
class EliteLoader extends StatefulWidget {
  const EliteLoader({super.key, this.size = 48, this.color});

  /// The width of the hexagon; it is a little less high.
  final double size;

  /// The colour of the light, by default that of the HUD.
  final Color? color;

  @override
  State<EliteLoader> createState() => _EliteLoaderState();
}

class _EliteLoaderState extends State<EliteLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HudFx.still || MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => RepaintBoundary(
    child: ValueListenableBuilder(
      valueListenable: HudFx.enabled,
      builder: (_, final glows, _) => CustomPaint(
        size: Size.square(widget.size),
        painter: _EliteLoaderPainter(
          _controller,
          widget.color ?? EdnaTheme.orange,
          glows: glows,
        ),
      ),
    ),
  );
}

class _EliteLoaderPainter extends CustomPainter {
  _EliteLoaderPainter(this.time, this.color, {required this.glows})
    : super(repaint: time);

  final Animation<double> time;
  final Color color;
  final bool glows;

  /// The triangles from left to right, pointing up and down in turns: their
  /// place in the outer ring of 18, or negative in the inner ring of 6.
  static const _rows = [
    [18, 17, 16, 15, 14],
    [1, 2, -6, -5, -4, 13, 12],
    [3, 4, -1, -2, -3, 11, 10],
    [5, 6, 7, 8, 9],
  ];

  // Half the base and the height of a triangle, and the blur of its glow, in
  // the pixels of the original.
  static const double _half = 12;
  static const double _height = 21.6;
  static const double _blur = 18;
  static const double _width = 8 * _half;

  /// How strong the glow is, compared with the original.
  static const double _glow = 0.5;

  /// Dim, bright after 30 % of the time and dim again.
  static final _blink = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.1, end: 1.0).chain(CurveTween(curve: Curves.ease)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.1).chain(CurveTween(curve: Curves.ease)),
      weight: 70,
    ),
  ]);

  @override
  void paint(final Canvas canvas, final Size size) {
    final scale = size.shortestSide / _width;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-_width / 2, -_height * _rows.length / 2);
    final fill = Paint();
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.outer, _blur);
    for (final (y, row) in _rows.indexed) {
      final left = (_width - (row.length + 1) * _half) / 2;
      for (final (x, place) in row.indexed) {
        final up = x.isEven == (y < 2);
        final base = (up ? y + 1 : y) * _height;
        final tip = (up ? y : y + 1) * _height;
        final triangle = Path()
          ..moveTo(left + x * _half, base)
          ..lineTo(left + (x + 2) * _half, base)
          ..lineTo(left + (x + 1) * _half, tip)
          ..close();
        final delay = place > 0 ? place / 18 : -place / 6;
        final light = color.withValues(
          alpha: color.a * _blink.transform((time.value + delay) % 1),
        );
        if (glows) {
          canvas.drawPath(
            triangle,
            glow..color = light.withValues(alpha: light.a * _glow),
          );
        }
        canvas.drawPath(triangle, fill..color = light);
      }
    }
  }

  @override
  bool shouldRepaint(final _EliteLoaderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.glows != glows;
}
