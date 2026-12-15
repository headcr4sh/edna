import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui;

import 'package:edna/theme/hud_fx.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// The emblem of Elite Dangerous in the colour of the HUD. Its sections -
/// the body, the feathers beside it, the inner and the outer wings - hold
/// different light, so that they stand apart; now and then a beam of light
/// goes round the emblem once, like the sweep of a scanner, lighting each
/// part as it passes. Still, they only hold their light, see
/// [HudFx.animateAmbient].
class EliteEmblem extends StatefulWidget {
  const EliteEmblem({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  State<EliteEmblem> createState() => _EliteEmblemState();
}

class _EliteEmblemState extends State<EliteEmblem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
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
      if (!_wave.isAnimating) _wave.repeat();
    } else {
      _wave
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    HudFx.changes.removeListener(_update);
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: FutureBuilder(
      future: _parts,
      builder: (final context, final parts) => parts.hasData
          ? RepaintBoundary(
              child: CustomPaint(
                painter: _Emblem(parts.data!, widget.color, _wave),
              ),
            )
          : const SizedBox.shrink(),
    ),
  );
}

/// A part of the emblem: what of it does not touch the rest.
typedef _Part = ({
  ui.Image image,

  /// Where the part is in the emblem, from 0 to 1 across and down.
  Rect bounds,

  /// The section of the part, from the body (0) out to the outer wings (3).
  int section,

  /// The angle at which the part lies from the middle of the emblem,
  /// clockwise from the top, from 0 to 2π.
  double angle,
});

final Future<List<_Part>> _parts = _split(
  'assets/icons/4.0x/ed_logo_clean.png',
);

/// Splits the emblem in [asset] into its parts, which do not touch, and
/// sorts them into sections by how large they are and how far from the
/// middle they sit.
Future<List<_Part>> _split(final String asset) async {
  final data = await rootBundle.load(asset);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final image = (await codec.getNextFrame()).image;
  final w = image.width, h = image.height;
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  int alpha(final int i) => rgba[i * 4 + 3];

  // The parts: what is solid and touches, the soft edges to the part next
  // to them.
  final part = List.filled(w * h, -1);
  final sizes = <int>[];
  for (var start = 0; start < w * h; start++) {
    if (alpha(start) <= 128 || part[start] >= 0) continue;
    final id = sizes.length;
    var count = 0;
    final open = [start];
    part[start] = id;
    while (open.isNotEmpty) {
      final i = open.removeLast();
      count++;
      for (final n in [i - 1, i + 1, i - w, i + w]) {
        if (n < 0 || n >= w * h || (n - i).abs() == 1 && n ~/ w != i ~/ w) {
          continue;
        }
        if (alpha(n) > 128 && part[n] < 0) {
          part[n] = id;
          open.add(n);
        }
      }
    }
    sizes.add(count);
  }
  for (var pass = 0; pass < 3; pass++) {
    for (var i = 0; i < w * h; i++) {
      if (alpha(i) == 0 || part[i] >= 0) continue;
      for (final n in [i - 1, i + 1, i - w, i + w]) {
        if (n >= 0 && n < w * h && part[n] >= 0) {
          part[i] = part[n];
          break;
        }
      }
    }
  }

  // Where each part lies: its bounds and its middle.
  final n = sizes.length;
  final left = List.filled(n, w), top = List.filled(n, h);
  final right = List.filled(n, 0), bottom = List.filled(n, 0);
  final sx = List.filled(n, 0.0), sy = List.filled(n, 0.0);
  for (var i = 0; i < w * h; i++) {
    final id = part[i];
    if (id < 0) continue;
    final x = i % w, y = i ~/ w;
    left[id] = math.min(left[id], x);
    top[id] = math.min(top[id], y);
    right[id] = math.max(right[id], x + 1);
    bottom[id] = math.max(bottom[id], y + 1);
    sx[id] += x * alpha(i);
    sy[id] += y * alpha(i);
  }
  final weights = List.filled(n, 0.0);
  for (var i = 0; i < w * h; i++) {
    if (part[i] >= 0) weights[part[i]] += alpha(i);
  }

  // The sections: the outer wings are the largest parts, the inner ones the
  // next; of the small parts, those away from the middle are the feathers.
  final total = sizes.fold(0, (a, b) => a + b);
  return Future.wait([
    for (var id = 0; id < n; id++)
      () async {
        final cx = sx[id] / weights[id], cy = sy[id] / weights[id];
        final share = sizes[id] / total;
        final pw = right[id] - left[id], ph = bottom[id] - top[id];
        return (
          image: await _image(pw, ph, (x, y) {
            final i = (top[id] + y) * w + left[id] + x;
            return part[i] == id ? alpha(i) : 0;
          }),
          bounds: Rect.fromLTRB(
            left[id] / w,
            top[id] / h,
            right[id] / w,
            bottom[id] / h,
          ),
          section: share > 0.2
              ? 3
              : share > 0.08
              ? 2
              : (cx - w / 2).abs() > w * 0.15
              ? 1
              : 0,
          angle:
              (math.atan2(cx - w / 2, h / 2 - cy) + 2 * math.pi) %
              (2 * math.pi),
        );
      }(),
  ]);
}

/// A white image of [w] × [h] pixels with the [alpha] given for each.
Future<ui.Image> _image(
  final int w,
  final int h,
  final int Function(int x, int y) alpha,
) async {
  final pixels = Uint8List(w * h * 4);
  for (var i = 0; i < w * h; i++) {
    pixels.fillRange(i * 4, i * 4 + 3, 255);
    pixels[i * 4 + 3] = alpha(i % w, i ~/ w);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  return (await codec.getNextFrame()).image;
}

class _Emblem extends CustomPainter {
  _Emblem(this.parts, this.color, this.wave) : super(repaint: wave);

  final List<_Part> parts;
  final Color color;
  final Animation<double> wave;

  /// How long the beam takes to go round, in seconds of the period of 7.
  static const double _round = 2.4;

  /// How bright each section is at rest, from the body out: alternating,
  /// so that the sections stand apart.
  static const List<double> _rest = [1, 0.8, 0.6, 0.9];

  /// How lit a part at [angle] is, from 0 to 1: it lights up just before
  /// the beam reaches it and fades out slowly behind it.
  double _flare(final double angle) {
    if (!wave.isAnimating) return 0;
    final beam = wave.value * 7 / _round * 2 * math.pi;
    final behind = beam - angle;
    if (behind < -0.4) return 0;
    if (behind < 0) return 1 + behind / 0.4;
    return math.exp(-behind / 1.2);
  }

  @override
  void paint(final Canvas canvas, final Size size) {
    for (final part in parts) {
      final flare = _flare(part.angle);
      final rest = _rest[part.section];
      final image = part.image;
      final src =
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
      final b = part.bounds;
      final dst = Rect.fromLTRB(
        b.left * size.width,
        b.top * size.height,
        b.right * size.width,
        b.bottom * size.height,
      );
      final lit = Color.lerp(color, Colors.white, 0.5 * flare)!;
      // A faint glow, tight enough to leave the gaps between the parts dark,
      // then the part.
      canvas
        ..drawImageRect(
          image,
          src,
          dst,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ColorFilter.mode(
              color.withValues(alpha: 0.2 * rest + 0.4 * flare),
              BlendMode.srcIn,
            )
            ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        )
        ..drawImageRect(
          image,
          src,
          dst,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ColorFilter.mode(
              lit.withValues(alpha: rest + (1 - rest) * flare),
              BlendMode.srcIn,
            ),
        );
    }
  }

  @override
  bool shouldRepaint(final _Emblem old) =>
      old.color != color || old.parts != parts;
}
