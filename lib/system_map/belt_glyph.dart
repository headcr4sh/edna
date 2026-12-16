import 'dart:math' as math;

import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:material_ui/material_ui.dart';

/// One schematic strip of rubble per belt, coloured by its scanned material.
/// The stones are part of the icon, independent of the number of clusters.
class BeltGlyph extends StatelessWidget {
  const BeltGlyph(this.belt, {super.key});

  static const size = Size(26, 46);
  final BodyRing belt;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: size, painter: _Rubble(BodyGlyph.ringColour(belt)));
}

class _Rubble extends CustomPainter {
  const _Rubble(this.material);

  final Color material;

  // Keep the same silhouette through rescans, zooming and mode changes.
  static final _dust = _grains();
  static final _facets = _stones();

  static List<Path> _grains() {
    final random = math.Random(665);
    final paths = [Path(), Path(), Path()];
    for (var i = 0; i < 170; i++) {
      final y = random.nextDouble() * 2 - 1;
      final x =
          (random.nextDouble() - random.nextDouble()) * (12 - 6 * y.abs());
      final r = .2 + random.nextDouble() * .58;
      paths[i % 3].addOval(
        Rect.fromCircle(center: Offset(x, y * 22), radius: r),
      );
    }
    return paths;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final paint = Paint();
    for (final (i, path) in _dust.indexed) {
      canvas.drawPath(
        path,
        paint..color = material.withValues(alpha: .34 + .26 * i),
      );
    }

    final light = Color.lerp(material, Colors.white, .48)!;
    final shade = Color.lerp(material, const Color(0xFF171521), .77)!;
    for (final (i, path) in _facets.indexed) {
      canvas.drawPath(
        path,
        paint..color = Color.lerp(shade, light, i / (_facets.length - 1))!,
      );
    }
    canvas.restore();
  }

  // Irregular facets, with the brightest edge towards the star. Batch
  // similar faces into a single path so zooming only scales the artwork.
  static List<Path> _stones() {
    final paths = List.generate(8, (_) => Path());
    for (final (x, y, r, angle) in const <(double, double, double, double)>[
      (1, -19, 1.6, .3),
      (-3, -15, 2.4, -.4),
      (5, -12, 1.3, .7),
      (1, -9, 3.2, -.8),
      (-6, -6, 1.5, .15),
      (7, -3, 2.5, -.2),
      (-3, -1, 3.8, .45),
      (-9, 3, 1.9, -.6),
      (3, 5, 2.8, .1),
      (-4, 8, 1.4, -.35),
      (5, 11, 1.9, .55),
      (-1, 14, 3.1, -.4),
      (2, 19, 1.4, .35),
    ]) {
      final center = Offset(x, y);
      final corners = [
        for (final (i, scale) in const [
          .9,
          .78,
          1.12,
          .94,
          .68,
          1.05,
          .72,
        ].indexed)
          center +
              Offset.fromDirection(angle + i * (2 * math.pi / 7), r * scale),
      ];
      final ridge = center - Offset(.16, .22) * r;
      paths.first.addPolygon(corners, true);
      for (var i = 0; i < corners.length; i++) {
        final a = corners[i], b = corners[(i + 1) % corners.length];
        final brightness = .5 + .48 * math.cos((b - a).direction + 1);
        final level = (brightness * (paths.length - 1)).round();
        if (level != 0) paths[level].addPolygon([a, b, ridge], true);
      }
    }
    return paths;
  }

  @override
  bool shouldRepaint(_Rubble oldDelegate) => oldDelegate.material != material;
}
