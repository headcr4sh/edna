import 'dart:math' as math;

import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

const _landingGap = 1.0;
const _landingStroke = 2.0;
const _landingStart = 115 * math.pi / 180;
const _landingSweep = 200 * math.pi / 180;
const _landingColour = Color(0xFF3BA7C5);

/// A body's schematic glyph, with a blue halo and landing arc where applicable.
class BodyGlyph extends StatelessWidget {
  const BodyGlyph({
    required this.kind,
    this.subType,
    this.hasAtmosphere = false,
    this.landable = false,
    this.rings = const [],
    this.size = 40,
    super.key,
  });

  final BodyKind kind;
  final String? subType;
  final bool hasAtmosphere;
  final bool landable;
  final List<BodyRing> rings;
  final double size;

  /// Draw the same symbol directly into a projected map.
  static void paintAt(
    Canvas canvas,
    Offset center,
    SystemBody body,
    double size,
  ) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    _GlyphPainter(
      body.kind,
      body.subType,
      body.hasSurfaceAtmosphere,
      false,
      body.rings,
      projected: true,
    ).paint(canvas, Size.square(size));
    canvas.restore();
  }

  /// The visible disc's radius within a glyph of the given size.
  static double discRadius(final BodyKind kind, final double size) =>
      size * (kind == BodyKind.star ? 0.3 : 0.34);

  /// Four exact quarter arcs avoid the GPU circle primitive, which can
  /// paint its bounding box corners beyond 256 physical pixels in the Orrery.
  static Path discPath(Offset center, double radius) {
    final x = center.dx, y = center.dy, r = radius;
    const w = math.sqrt1_2;
    return Path()
      ..moveTo(x + r, y)
      ..conicTo(x + r, y + r, x, y + r, w)
      ..conicTo(x - r, y + r, x - r, y, w)
      ..conicTo(x - r, y - r, x, y - r, w)
      ..conicTo(x + r, y - r, x + r, y, w)
      ..close();
  }

  static double _atmosphereRadius(final double size) =>
      discRadius(BodyKind.planet, size) * 1.43;

  /// The outer edge of the disc, halo and landing arc.
  static double outlineRadius(
    final BodyKind kind,
    final double size, {
    required final bool hasAtmosphere,
    required final bool landable,
  }) {
    if (kind != BodyKind.planet || (!hasAtmosphere && !landable)) {
      return discRadius(kind, size);
    }
    return _atmosphereRadius(size) +
        (landable ? _landingGap + _landingStroke : 0);
  }

  @override
  Widget build(final BuildContext context) {
    if (kind == BodyKind.barycentre) return const SizedBox.shrink();
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GlyphPainter(kind, subType, hasAtmosphere, landable, rings),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(
    this.kind,
    this.subType,
    this.hasAtmosphere,
    this.landable,
    this.rings, {
    this.projected = false,
  });

  final bool projected;
  final BodyKind kind;
  final String? subType;
  final bool hasAtmosphere;
  final bool landable;
  final List<BodyRing> rings;

  static Color _starColour(final String t) {
    if (t.contains('black hole')) return const Color(0xFF111111);
    if (t.contains('neutron')) return const Color(0xFFE6FAFF);
    if (t.contains('white dwarf')) return const Color(0xFFF4F7FF);
    return switch (t.isEmpty ? '' : t[0]) {
      'o' => const Color(0xFF9BB0FF),
      'b' => const Color(0xFFAABFFF),
      'a' => const Color(0xFFCAD7FF),
      'f' => const Color(0xFFF8F7FF),
      'g' => const Color(0xFFFFF1C9),
      'k' => const Color(0xFFFFC98A),
      'm' => const Color(0xFFFF9C5B),
      '' => const Color(0xFF8F9DA8),
      _ => const Color(0xFFE06040),
    };
  }

  static (Color, Color) _planetColours(final String t) {
    if (t.contains('earth-like') || t.contains('earthlike')) {
      return (const Color(0xFF3FA7D6), const Color(0xFF4CAF50));
    }
    if (t.contains('water world')) {
      return (const Color(0xFF2B6CB0), const Color(0xFF63B3ED));
    }
    if (t.contains('ammonia')) {
      return (const Color(0xFFD9A441), const Color(0xFF8C6A2E));
    }
    if (t.contains('gas giant')) {
      return (const Color(0xFFC9A27E), const Color(0xFF8D6E52));
    }
    if (t.contains('icy')) {
      return (const Color(0xFFDDF1F8), const Color(0xFF9CC6D6));
    }
    if (t.contains('rocky ice')) {
      return (const Color(0xFFB8C8D0), const Color(0xFF7D8F99));
    }
    if (t.contains('metal-rich') || t.contains('metal rich')) {
      return (const Color(0xFF8A6A5C), const Color(0xFF4A3830));
    }
    if (t.contains('high metal')) {
      return (const Color(0xFFB98D63), const Color(0xFF6E5038));
    }
    return (const Color(0xFF9C8A78), const Color(0xFF5E5045));
  }

  @override
  void paint(final Canvas canvas, final Size size) {
    final c = size.center(Offset.zero);
    void circle(double radius, Paint paint) {
      if (projected) {
        canvas.drawPath(BodyGlyph.discPath(c, radius), paint);
      } else {
        canvas.drawCircle(c, radius, paint);
      }
    }

    final t = (subType ?? '').toLowerCase();
    final r = BodyGlyph.discRadius(kind, size.shortestSide);
    if (kind == BodyKind.star) {
      final colour = _starColour(t);
      final glow = t.contains('neutron') ? const Color(0xFF7FE7FF) : colour;
      final glowWidth = projected ? math.min(32.0, r * .6) : r * .6;
      circle(
        r + glowWidth,
        Paint()
          ..color = glow.withValues(alpha: 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowWidth / 1.2),
      );
      circle(r, Paint()..color = colour);
      if (t.contains('black hole')) {
        circle(
          r * 1.15,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.min(2, r / 6)
            ..color = EdnaTheme.orange,
        );
      }
      return;
    }
    final halo = projected
        ? r + math.min(7.0, r * .43)
        : BodyGlyph._atmosphereRadius(size.shortestSide);
    if (hasAtmosphere) {
      circle(
        halo,
        Paint()
          ..shader = const RadialGradient(
            colors: [
              Color(0x552380B1),
              Color(0x60308FB9),
              Color(0xAA2797C9),
              Color(0x30338EB6),
            ],
            stops: [0, 0.72, 0.92, 1],
          ).createShader(Rect.fromCircle(center: c, radius: halo)),
      );
    }
    final bands = rings.where((final ring) => !ring.isBelt).toList()
      ..sort((final a, final b) {
        final byRadius = (a.innerRadiusKm ?? double.infinity).compareTo(
          b.innerRadiusKm ?? double.infinity,
        );
        return byRadius == 0 ? a.name.compareTo(b.name) : byRadius;
      });
    final outerRadius = size.shortestSide * 0.49;
    _drawRings(canvas, c, r, outerRadius, bands, front: false);
    final (light, dark) = _planetColours(t);
    final disc = Rect.fromCircle(center: c, radius: r);
    circle(
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.4),
          colors: [light, dark],
        ).createShader(disc),
    );
    if (t.contains('gas giant')) {
      canvas.save();
      canvas.clipPath(BodyGlyph.discPath(c, r));
      final band = Paint()..color = dark.withValues(alpha: 0.45);
      for (var i = -2; i <= 2; i++) {
        canvas.drawRect(
          Rect.fromLTWH(
            c.dx - r,
            c.dy + i * r * 0.4 - r * 0.07,
            2 * r,
            r * 0.14,
          ),
          band,
        );
      }
      canvas.restore();
    }
    _drawRings(canvas, c, r, outerRadius, bands, front: true);
    if (landable) _drawLandingArc(canvas, c, halo + _landingGap);
  }

  void _drawLandingArc(
    final Canvas canvas,
    final Offset center,
    final double inner,
  ) {
    final start = center + Offset.fromDirection(_landingStart, inner);
    final path = Path()..moveTo(start.dx, start.dy);
    const segments = 32;
    for (var i = 1; i <= segments; i++) {
      final fraction = i / segments;
      final angle = _landingStart + _landingSweep * fraction;
      final thickness = _landingStroke * math.sin(math.pi * fraction);
      final edge = center + Offset.fromDirection(angle, inner + thickness);
      path.lineTo(edge.dx, edge.dy);
    }
    path
      ..arcTo(
        Rect.fromCircle(center: center, radius: inner),
        _landingStart + _landingSweep,
        -_landingSweep,
        false,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = _landingColour);
  }

  void _drawRings(
    final Canvas canvas,
    final Offset center,
    final double bodyRadius,
    final double outerRadius,
    final List<BodyRing> bands, {
    required final bool front,
  }) {
    if (bands.isEmpty) return;
    final innerRadius = bodyRadius * 1.07;
    final width = (outerRadius - innerRadius) / bands.length;
    final gap = math.min(0.65, width * 0.22);
    Rect ellipse(final double radius) => Rect.fromCenter(
      center: Offset.zero,
      width: radius * 2,
      height: radius * 0.72,
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 12);
    if (front) {
      canvas.clipRect(Rect.fromLTRB(-outerRadius, 0, outerRadius, outerRadius));
    }
    for (final (index, ring) in bands.indexed) {
      final inner = innerRadius + index * width;
      final band = Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(ellipse(inner + width - gap / 2))
        ..addOval(ellipse(inner + gap / 2));
      final colour = switch (ring.type?.toLowerCase()) {
        'icy' => const Color(0xFFE7F2FA),
        'rocky' => const Color(0xFFC7966C),
        'metal rich' => const Color(0xFFDAB08A),
        'metallic' => const Color(0xFFA8B7BE),
        _ => const Color(0xFFB7A898),
      };
      canvas.drawPath(band, Paint()..color = colour);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(final _GlyphPainter old) =>
      old.kind != kind ||
      old.subType != subType ||
      old.hasAtmosphere != hasAtmosphere ||
      old.landable != landable ||
      old.rings != rings;
}
