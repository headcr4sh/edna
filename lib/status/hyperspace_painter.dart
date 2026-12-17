import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/rendering/texture.dart';
import 'package:flutter/widgets.dart';

/// One loop of the hyperspace tunnel, timed by the jump view.
/// The stamped clouds and sparks share the same perspective and helical path.
final class HyperspacePainter extends CustomPainter {
  HyperspacePainter(this.phase) : super(repaint: phase);

  final Animation<double> phase;
  static const _turn = 2 * math.pi;
  static final _cloudSize = math.min(192, maxTextureSize);
  static final _cloud = _makeCloud();
  static final _clouds = _field(76);
  static final _sparks = _field(410);
  static final _tiles = List.filled(
    _clouds.length,
    Rect.fromLTWH(0, 0, _cloudSize.toDouble(), _cloudSize.toDouble()),
  );

  /// The colours of the clouds; Razer devices breathe in them, see
  /// `RazerChroma.jumpColours`.
  static const colours = [
    Color(0xff4865ec),
    Color(0xff27bddd),
    Color(0xff7954d9),
    Color(0xff338ff5),
  ];

  // Rasterise one soft, irregular billow once. The whole cloud bank is then
  // a single atlas draw, without any full-screen blurs or offscreen layers.
  static ui.Image _makeCloud() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(_cloudSize / 2, _cloudSize / 2);
    final random = math.Random(19);
    const falloff = RadialGradient(
      colors: [Color(0x71ffffff), Color(0x00ffffff)],
    );
    final paint = Paint();
    void puff(Offset centre, double radius, int depth) {
      final area = Rect.fromCircle(center: centre, radius: radius);
      canvas.drawRect(area, paint..shader = falloff.createShader(area));
      if (depth == 0) return;
      for (var i = 0; i < 5; i++) {
        final offset = Offset.fromDirection(
          random.nextDouble() * _turn,
          radius * random.nextDouble() * .82,
        );
        puff(centre + offset, radius * .48, depth - 1);
      }
    }

    puff(Offset.zero, 58, 4);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(_cloudSize, _cloudSize);
    picture.dispose();
    return image;
  }

  static List<({double angle, double delay, double scale})> _field(int count) {
    final random = math.Random(count);
    return [
      for (var i = 0; i < count; i++)
        (
          angle: random.nextDouble() * _turn,
          delay: random.nextDouble(),
          scale: .35 + .65 * random.nextDouble(),
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final spin = phase.value * _turn;
    final span = size.shortestSide;
    final centre =
        size.center(Offset.zero) + Offset.fromDirection(spin, span * .014);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(centre.dx, centre.dy);
    final bounds = (Offset.zero & size).shift(-centre);
    const glow = RadialGradient(
      colors: [
        Color(0xff071328),
        Color(0xff1666ac),
        Color(0xff112958),
        Color(0xff0f1937),
        Color(0xff030510),
      ],
      stops: [0, .086, .2, .6, 1],
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = glow.createShader(
          Rect.fromCircle(center: Offset.zero, radius: span * .85),
        ),
    );
    _drawClouds(canvas, span, spin);
    _drawFilaments(canvas, span, spin);
    _drawSparks(canvas, span, spin, bounds);
    _drawCore(canvas, span, spin);
    canvas.restore();
  }

  void _drawClouds(Canvas canvas, double span, double spin) {
    final t = phase.value;
    final transforms = <RSTransform>[];
    final tints = <Color>[];
    for (final (i, cloud) in _clouds.indexed) {
      final depth = (2 * t + cloud.delay) % 1;
      final r = span * .93 / (9 - 8.2 * depth);
      final angle =
          cloud.angle + .38 * math.sin(spin + cloud.angle * 2) + 1.85 * depth;
      final pos = Offset.fromDirection(angle, r);
      transforms.add(
        RSTransform.fromComponents(
          rotation: angle + cloud.scale * _turn + spin,
          scale: (.68 + cloud.scale) * r / _cloudSize,
          anchorX: _cloudSize / 2,
          anchorY: _cloudSize / 2,
          translateX: pos.dx,
          translateY: pos.dy,
        ),
      );
      tints.add(
        colours[i % colours.length].withValues(
          alpha: .36 * math.sin(depth * math.pi) * cloud.scale,
        ),
      );
    }
    canvas.drawAtlas(
      _cloud,
      transforms,
      _tiles,
      tints,
      BlendMode.modulate,
      null,
      Paint()
        ..blendMode = BlendMode.plus
        ..filterQuality = FilterQuality.low,
    );
  }

  // Trace both sides of each rippling filament, tapering at the ends.
  void _drawFilaments(Canvas canvas, double span, double spin) {
    final t = phase.value;
    final ribbon = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 16; i++) {
      final d = (t * 2 + i / 16) % 1;
      final r = span * .87 / (12 - 11.4 * d);
      final start = i * 2.4 + 1.9 * d;
      final wind = spin * 2 + i;
      final band = Path();
      for (var j = -52; j <= 52; j++) {
        final f = 1 - j.abs() / 52;
        final a = start + f * 2.6;
        final ripple =
            .1 * math.sin(a * 3 + wind) + .04 * math.sin(a * 7 - wind);
        final taper = math.sin(f * math.pi);
        final width = j > 0
            ? .06 * taper * (1 + math.sin(5 * a - wind) * .83)
            : 0;
        final v = Offset.fromDirection(a, r * (.78 + .42 * f + ripple + width));
        if (j == -52) {
          band.moveTo(v.dx, v.dy);
        } else {
          band.lineTo(v.dx, v.dy);
        }
      }
      band.close();
      final light = math.sin(d * math.pi);
      canvas.drawPath(
        band,
        ribbon..color = const Color(0xff458bfa).withValues(alpha: light * .22),
      );
      canvas.drawPath(
        band,
        ribbon
          ..color = const Color(0xff72dbff).withValues(alpha: light * .28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .45 + d * .5,
      );
      ribbon.style = PaintingStyle.fill;
    }
  }

  void _drawSparks(Canvas canvas, double span, double spin, Rect bounds) {
    final t = phase.value;
    final drift = .18 * math.sin(spin);
    final streak = Paint()..strokeCap = StrokeCap.round;
    for (final (i, spark) in _sparks.indexed) {
      final d = (spark.delay + t * (4 + i % 4)) % 1;
      final r = span / (9 - 8.5 * d);
      final a = spark.angle + drift + d * .58;
      final head = Offset.fromDirection(a, r);
      final length = (.03 + .25 * d * d) * spark.scale;
      final tail = Offset.fromDirection(a - length * .37, r * (1 - length));
      if (!bounds.contains(head) && !bounds.contains(tail)) continue;
      final light = math.sin(d * math.pi) * spark.scale;
      canvas.drawLine(
        tail,
        head,
        streak
          ..color = const Color(0xff94d9ff).withValues(alpha: light * .63)
          ..strokeWidth = .45 + d * .9,
      );
      canvas.drawCircle(
        head,
        .4 + spark.scale * d,
        streak..color = const Color(0xffeffcff).withValues(alpha: light),
      );
    }
  }

  void _drawCore(Canvas canvas, double span, double spin) {
    final ink = Paint();
    // The light at the rim is refracted into a horizontal flare.
    canvas.save();
    canvas.scale(1, .035);
    final flare = Rect.fromCircle(
      center: Offset.zero,
      radius: span * (.31 + .035 * math.cos(3 * spin)),
    );
    const ray = RadialGradient(
      colors: [Color(0xa6c0fafe), Color(0x489ef7ff), Color(0x002887ee)],
      stops: [0, .3, 1],
    );
    canvas.drawRect(
      flare,
      ink
        ..blendMode = BlendMode.plus
        ..shader = ray.createShader(flare),
    );
    canvas.restore();
    final core = Rect.fromCircle(
      center: Offset.zero,
      radius: span * (.145 + .01 * math.sin(3 * spin)),
    );
    const rim = RadialGradient(
      colors: [
        Color(0xff000214),
        Color(0xff071638),
        Color(0xff3673db),
        Color(0xffc7fdff),
        Color(0x4a80dcff),
        Color(0x002887ee),
      ],
      stops: [0, .24, .347, .36, .457, 1],
    );
    canvas.drawRect(
      core,
      ink
        ..blendMode = BlendMode.srcOver
        ..shader = rim.createShader(core),
    );
  }

  @override
  bool shouldRepaint(HyperspacePainter oldDelegate) =>
      oldDelegate.phase != phase;
}
