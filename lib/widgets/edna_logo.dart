import 'dart:math' as math;

import 'package:edna/theme/hud_fx.dart';
import 'package:material_ui/material_ui.dart';

/// The logo of E.D.N.A. in the colour of the HUD: an orrery in a diamond,
/// drawn as `assets/app_icon.svg` is, from which the app icons are made. The
/// planets go slowly round their star, the inner ones faster, and light up
/// as they pass in front of it, and the star slowly pulses. Still, they keep
/// the places of the icon, see [HudFx.animateAmbient]. The star is brighter
/// than in the icon.
class EdnaLogo extends StatefulWidget {
  const EdnaLogo({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  State<EdnaLogo> createState() => _EdnaLogoState();
}

class _EdnaLogoState extends State<EdnaLogo>
    with SingleTickerProviderStateMixin {
  /// One round of the outer planet; the others go round in whole numbers
  /// of it, so that the round starts again where it ended.
  late final AnimationController _year = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 2),
  );

  @override
  void initState() {
    super.initState();
    HudFx.changes.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    if (!mounted) return;
    if (HudFx.animateAmbient(context)) {
      if (!_year.isAnimating) _year.repeat();
    } else {
      _year
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    HudFx.changes.removeListener(_update);
    _year.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: RepaintBoundary(
      child: CustomPaint(painter: _Orrery(widget.color, _year)),
    ),
  );
}

/// An orbit of the logo, in its 1024 × 1024 square: the ellipse round
/// [centre], tilted by [_tilt].
typedef _Orbit = ({Offset centre, double a, double b});

/// A planet of the logo: its [orbit], the angle on it where the icon shows
/// it, its radius and how many rounds it makes while the outer planet makes
/// one.
typedef _Planet = ({int orbit, double angle, double radius, int rounds});

class _Orrery extends CustomPainter {
  _Orrery(this.color, this.year) : super(repaint: year);

  final Color color;
  final Animation<double> year;

  static const double _tilt = -15.5 * math.pi / 180;
  static const List<_Orbit> _orbits = [
    (centre: Offset(512, 518), a: 282, b: 166),
    (centre: Offset(512, 515), a: 209, b: 121),
    (centre: Offset(512, 513), a: 139, b: 81),
  ];
  static const List<_Planet> _planets = [
    (orbit: 0, angle: -47.3, radius: 24, rounds: 1),
    (orbit: 1, angle: 163.0, radius: 23.5, rounds: 2),
    (orbit: 2, angle: -151.1, radius: 13.5, rounds: 4),
    (orbit: 2, angle: 39.8, radius: 18, rounds: 4),
  ];

  /// How often the star pulses while the outer planet goes round once:
  /// every four seconds.
  static const int _pulses = 30;

  /// Where on [orbit] the angle [t] is, in the 1024 × 1024 square.
  static Offset _at(final _Orbit orbit, final double t) {
    final u = orbit.a * math.cos(t), v = orbit.b * math.sin(t);
    return orbit.centre +
        Offset(
          u * math.cos(_tilt) - v * math.sin(_tilt),
          u * math.sin(_tilt) + v * math.cos(_tilt),
        );
  }

  /// [color] with more of every channel, as the hot cores of the logo are
  /// to its orange: [light] from 0 (the edge of a core) to 1 (its middle),
  /// more for a brighter core.
  Color _hot(final double light) => Color.from(
    alpha: 1,
    red: math.min(1, color.r + 0.01 * light),
    green: math.min(1, color.g + 0.32 + 0.15 * light),
    blue: math.min(1, color.b + 0.16 + 0.24 * light),
  );

  /// Below this size, in logical pixels, the logo is drawn simpler, as
  /// `assets/app_icon_small.svg` is: the outer orbit and its planet only, the
  /// lines bolder, the star and the planet larger. Else the orbits run into
  /// each other and the glow of the star covers them.
  static const double _small = 48;

  /// Everything is drawn in pixels of [size], not in a scaled canvas: lines
  /// thinner than a pixel and blurs under a scale break up on some renderers.
  /// So the lines are a pixel wide at least, and the glows are gradients.
  @override
  void paint(final Canvas canvas, final Size size) {
    final scale = size.width / 1024;
    final small = size.width < _small;
    Offset px(final Offset at) => at * scale;

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    canvas.drawPath(
      Path()
        ..moveTo(512 * scale, 60 * scale)
        ..lineTo(964 * scale, 512 * scale)
        ..lineTo(512 * scale, 964 * scale)
        ..lineTo(60 * scale, 512 * scale)
        ..close(),
      line
        ..strokeWidth = small ? 1.6 : math.max(30 * scale, 1.5)
        ..strokeJoin = StrokeJoin.miter,
    );
    line.strokeWidth = small ? 1 : math.max(5.5 * scale, 1);
    for (final (i, orbit) in _orbits.indexed) {
      if (small && i > 0) continue;
      canvas
        ..save()
        ..translate(orbit.centre.dx * scale, orbit.centre.dy * scale)
        ..rotate(_tilt)
        ..drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: orbit.a * 2 * scale,
            height: orbit.b * 2 * scale,
          ),
          line,
        )
        ..restore();
    }

    final moving = year.isAnimating;
    // The star, brighter than the planets, its glow slowly breathing.
    final pulse = moving
        ? 0.5 + 0.5 * math.sin(2 * math.pi * _pulses * year.value)
        : 0.5;
    _body(
      canvas,
      px(const Offset(512, 512)),
      small ? 2.6 : 43 * scale,
      glow: 0.8 + 0.2 * pulse,
      reach: 1.4 + 0.25 * pulse,
      blur: 14 * scale,
      light: 1.6 + 0.4 * pulse,
    );
    for (final planet in _planets) {
      if (small && planet.orbit > 0) continue;
      // Anticlockwise on the screen, as planets go seen from the north.
      final t =
          planet.angle * math.pi / 180 -
          2 * math.pi * planet.rounds * year.value;
      // The near half of the orbit is the lower one: there the planets pass
      // in front of their star and catch its light.
      final near = moving ? math.sin(t) : 0.0;
      final radius = small ? 2.0 : planet.radius * scale;
      _body(
        canvas,
        px(_at(_orbits[planet.orbit], t)),
        radius * (1 + 0.06 * near),
        glow: 0.75 + 0.25 * near,
        reach: small ? 1.2 : 1.5,
        blur: 9 * scale,
        light: 1,
      );
    }
  }

  /// A star or a planet at [at], in pixels: a glow as strong as [glow]
  /// reaching [reach] times its [radius] and fading over [blur], an edge in
  /// [color] and a hot core as bright as [light].
  void _body(
    final Canvas canvas,
    final Offset at,
    final double radius, {
    required final double glow,
    required final double reach,
    required final double blur,
    required final double light,
  }) {
    // A blurred disc, as the icon has it, drawn as a gradient: how much of
    // a Gaussian blur of the disc covers each distance from its middle.
    final disc = radius * reach;
    final sigma = math.max(blur, 0.75);
    final outer = disc + 3 * sigma;
    const steps = 12;
    final strength = glow.clamp(0.0, 1.0);
    canvas
      ..drawCircle(
        at,
        outer,
        Paint()
          ..shader = RadialGradient(
            colors: [
              for (var i = 0; i <= steps; i++)
                color.withValues(
                  alpha:
                      strength * _covered((outer * i / steps - disc) / sigma),
                ),
            ],
            stops: [for (var i = 0; i <= steps; i++) i / steps],
          ).createShader(Rect.fromCircle(center: at, radius: outer)),
      )
      ..drawCircle(at, radius, Paint()..color = color);
    // An edge of half a pixel at least, else a small body is all core.
    final core = radius - math.max(radius * 0.16, 0.5);
    if (core <= 0) return;
    canvas.drawCircle(
      at,
      core,
      Paint()
        ..shader = RadialGradient(
          colors: [_hot(light), _hot(light - 1)],
        ).createShader(Rect.fromCircle(center: at, radius: core)),
    );
  }

  /// How much of a blurred edge covers a point [d] blurs outside of it:
  /// half of the complementary error function, approximated.
  static double _covered(final double d) {
    final x = d / math.sqrt2;
    final t = 1 / (1 + 0.3275911 * x.abs());
    final erf =
        1 -
        t *
            (0.254829592 +
                t *
                    (-0.284496736 +
                        t *
                            (1.421413741 +
                                t * (-1.453152027 + t * 1.061405429)))) *
            math.exp(-x * x);
    return (1 - (x < 0 ? -erf : erf)) / 2;
  }

  @override
  bool shouldRepaint(final _Orrery old) => old.color != color;
}
