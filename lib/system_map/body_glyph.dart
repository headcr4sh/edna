import 'dart:math' as math;

import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

const _landingGap = 1.0;
const _landingStroke = 2.0;
const _landingStart = 115 * math.pi / 180;
const _landingSweep = 200 * math.pi / 180;
const _landingColour = Color(0xFF3BA7C5);
const _ringAngle = -math.pi / 12;
const _ringAspect = .36;

/// Corner strokes shared by the diagram and the projected Orrery disc.
class BodyBrackets extends CustomPainter {
  const BodyBrackets(this.color);

  final Color color;

  static const _strokeRatio = .035;

  static double _strokeWidth(double span) =>
      (span * _strokeRatio).clamp(1.2, 1.8);

  /// One stroke on each side. The stroke scales with the padded frame, so
  /// account for both sides when computing it from the unpadded span.
  static double paddingFor(double span) =>
      _strokeWidth(span / (1 - 2 * _strokeRatio));

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = _strokeWidth(size.shortestSide);
    final bounds = (Offset.zero & size).deflate(stroke / 2);
    final arm = size.shortestSide * .18;
    final path = Path();
    for (final x in [bounds.left, bounds.right]) {
      for (final y in [bounds.top, bounds.bottom]) {
        path
          ..moveTo(x == bounds.left ? x + arm : x - arm, y)
          ..lineTo(x, y)
          ..lineTo(x, y == bounds.top ? y + arm : y - arm);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(BodyBrackets oldDelegate) => color != oldDelegate.color;
}

/// A body's schematic glyph, with a blue halo and landing arc where applicable.
class BodyGlyph extends StatelessWidget {
  const BodyGlyph({
    required this.kind,
    this.subType,
    this.hasAtmosphere = false,
    this.landable = false,
    this.hasSurfaceFacilities = false,
    this.rings = const [],
    this.highlightedRing,
    this.size = 40,
    super.key,
  });

  final BodyKind kind;
  final String? subType;
  final bool hasAtmosphere;
  final bool landable;
  final bool hasSurfaceFacilities;
  final List<BodyRing> rings;
  final BodyRing? highlightedRing;
  final double size;

  /// The scans identify the material, not the exact colour of the particles.
  static Color ringColour(BodyRing ring) => switch (ring.type?.toLowerCase()) {
    'icy' => const Color(0xFFE7F2FA),
    'rocky' => const Color(0xFFC7966C),
    'metal rich' => const Color(0xFFDAB08A),
    'metallic' => const Color(0xFFA8B7BE),
    _ => const Color(0xFFB7A898),
  };

  /// Pick a visible schematic ring in glyph coordinates relative to the disc.
  static BodyRing? pickRing(
    Offset relativeToCenter,
    SystemBody body,
    double size,
  ) {
    if (body.kind == BodyKind.barycentre ||
        body.rings.isEmpty ||
        relativeToCenter.distanceSquared > size * size / 4) {
      return null;
    }
    final radius = discRadius(body.kind, size);
    final local = Offset.fromDirection(
      relativeToCenter.direction - _ringAngle,
      relativeToCenter.distance,
    );
    if (local.dy < 0 && relativeToCenter.distanceSquared <= radius * radius) {
      return null;
    }
    final distance = Offset(local.dx, local.dy / _ringAspect).distance;
    for (final (ring, inner, outer) in _ringBands(body.rings, radius, size)) {
      if (distance >= inner && distance <= outer) return ring;
    }
    return null;
  }

  /// Draw the same symbol directly into a projected map.
  static void paintAt(
    Canvas canvas,
    Offset center,
    SystemBody body,
    double size, {
    double schematicRings = 1,
    BodyRing? highlightedRing,
    double bandAngle = 0,
    void Function(Canvas, Offset, double)? shade,
  }) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    _GlyphPainter(
      body.kind,
      body.subType,
      body.hasSurfaceAtmosphere,
      body.landable == true,
      schematicRings > 0 ? body.rings : const [],
      projected: true,
      ringOpacity: schematicRings,
      highlightedRing: highlightedRing,
      bandAngle: bandAngle,
      shade: shade,
    ).paint(canvas, Size.square(size));
    canvas.restore();
  }

  /// The visible disc's radius within a glyph of the given size.
  static double discRadius(final BodyKind kind, final double size) =>
      size * (kind == BodyKind.star ? 0.3 : 0.34);

  static double _starGlowExtent(double radius, {required bool projected}) =>
      projected ? math.min(96.0, radius * 1.8) : radius * 1.8;

  /// Extra space for the projected glyph. Measured rings have their own
  /// projection and can still be visible when the entire glyph is off screen.
  static double projectedMargin(
    SystemBody body,
    double radius, {
    required bool schematicRings,
  }) {
    // At most seven pixels for the atmosphere and four for the brackets.
    var margin = 11.0;
    if (body.kind == BodyKind.star) {
      final glow = _starGlowExtent(radius, projected: true);
      margin = body.subType?.toLowerCase().contains('black hole') == true
          ? math.max(glow, radius * .15 + 1)
          : glow;
    }
    if (schematicRings && body.rings.any((ring) => !ring.isBelt)) {
      final size = radius / discRadius(body.kind, 1);
      margin = math.max(margin, size / 2 - radius);
    }
    return margin;
  }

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

  /// Planet frames and labels always use the atmosphere radius, even on
  /// airless worlds. Only the layout needs the actual outline and landing arc.
  static ({double outline, double frame}) diagramRadii(
    final BodyKind kind,
    final double size, {
    required final bool hasAtmosphere,
    required final bool landable,
  }) {
    final disc = discRadius(kind, size);
    if (kind != BodyKind.planet) return (outline: disc, frame: disc);
    final frame = _atmosphereRadius(size);
    final outline = landable
        ? frame + _landingGap + _landingStroke
        : hasAtmosphere
        ? frame
        : disc;
    return (outline: outline, frame: frame);
  }

  @override
  Widget build(final BuildContext context) {
    if (kind == BodyKind.barycentre) return const SizedBox.shrink();
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GlyphPainter(
          kind,
          subType,
          hasAtmosphere,
          landable,
          rings,
          highlightedRing: highlightedRing,
          hasSurfaceFacilities: hasSurfaceFacilities,
        ),
      ),
    );
  }
}

List<(BodyRing, double, double)> _ringBands(
  List<BodyRing> rings,
  double radius,
  double size,
) {
  if (rings.isEmpty) return const [];
  final sorted = rings.where((ring) => !ring.isBelt).toList()
    ..sort((a, b) {
      final byRadius = (a.innerRadiusKm ?? double.infinity).compareTo(
        b.innerRadiusKm ?? double.infinity,
      );
      return byRadius == 0 ? a.name.compareTo(b.name) : byRadius;
    });
  if (sorted.isEmpty) return const [];
  final innerRadius = radius * 1.07;
  final width = (size * .49 - innerRadius) / sorted.length;
  final gap = math.min(.65, width * .22);
  return [
    for (final (i, ring) in sorted.indexed)
      (
        ring,
        innerRadius + i * width + gap / 2,
        innerRadius + (i + 1) * width - gap / 2,
      ),
  ];
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(
    this.kind,
    this.subType,
    this.hasAtmosphere,
    this.landable,
    this.rings, {
    this.projected = false,
    this.hasSurfaceFacilities = false,
    this.ringOpacity = 1,
    this.highlightedRing,
    this.bandAngle = 0,
    this.shade,
  });

  final bool projected;
  final double ringOpacity;
  final BodyRing? highlightedRing;
  final double bandAngle;
  final void Function(Canvas, Offset, double)? shade;
  final BodyKind kind;
  final String? subType;
  final bool hasAtmosphere;
  final bool landable;
  final bool hasSurfaceFacilities;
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
    final starColour = kind == BodyKind.star ? _starColour(t) : null;
    final halo = projected
        ? r + math.min(7.0, r * .43)
        : BodyGlyph._atmosphereRadius(size.shortestSide);
    if (starColour != null) {
      final glow = t.contains('neutron') ? const Color(0xFF7FE7FF) : starColour;
      // A mask blur allocates a texture for the entire transformed path,
      // even when only a sliver of an oblique star is on screen.
      final extent = BodyGlyph._starGlowExtent(r, projected: projected);
      final outer = r + extent;
      circle(
        outer,
        Paint()
          ..shader = RadialGradient(
            colors: [
              for (final alpha in const [.29, .23, .15, .076, .026, .006, 0.0])
                glow.withValues(alpha: alpha),
            ],
            stops: [
              for (var i = 0; i <= 6; i++) (r + extent * (i / 6)) / outer,
            ],
          ).createShader(Rect.fromCircle(center: c, radius: outer)),
      );
    } else if (hasAtmosphere) {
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
    Rect ellipse(double r) => Rect.fromCenter(
      center: Offset.zero,
      width: r * 2,
      height: r * 2 * _ringAspect,
    );
    final bands = [
      for (final (ring, inner, outer) in _ringBands(
        rings,
        r,
        size.shortestSide,
      ))
        (
          ring,
          Path()
            ..fillType = PathFillType.evenOdd
            ..addOval(ellipse(outer))
            ..addOval(ellipse(inner)),
        ),
    ];
    _drawRings(canvas, c, bands, front: false);
    if (starColour != null) {
      circle(r, Paint()..color = starColour);
      if (t.contains('black hole')) {
        circle(
          r * 1.15,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.min(2, r / 6)
            ..color = EdnaTheme.orange,
        );
      }
    } else {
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
        canvas.translate(c.dx, c.dy);
        canvas.rotate(bandAngle);
        final band = Paint()..color = dark.withValues(alpha: 0.45);
        for (var i = -2; i <= 2; i++) {
          canvas.drawRect(
            Rect.fromLTWH(-r, i * r * 0.4 - r * 0.07, 2 * r, r * 0.14),
            band,
          );
        }
        canvas.restore();
      }
      shade?.call(canvas, c, r);
    }
    _drawRings(canvas, c, bands, front: true);
    if (landable && starColour == null) {
      _drawLandingArc(canvas, c, halo + _landingGap);
    }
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
    final paint = Paint()..color = _landingColour;
    canvas.drawPath(path, paint);
    if (!hasSurfaceFacilities) return;
    // Three vertical bars rooted in the arc, just left of twelve o'clock.
    paint.strokeWidth = (inner * .085).clamp(1.0, 2.0);
    for (final (x, height) in const [(-.55, .28), (-.4, .45), (-.25, .21)]) {
      final base = center + Offset(x, -math.sqrt(1 - x * x)) * inner;
      canvas.drawLine(
        base.translate(0, -0.5),
        base.translate(0, -height * inner),
        paint,
      );
    }
  }

  void _drawRings(
    final Canvas canvas,
    final Offset center,
    final List<(BodyRing, Path)> bands, {
    required final bool front,
  }) {
    if (bands.isEmpty) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_ringAngle);
    if (front) {
      canvas.clipRect(Rect.fromLTRB(-center.dx, 0, center.dx, center.dy));
    }
    for (final (ring, band) in bands) {
      final colour = BodyGlyph.ringColour(ring);
      canvas.drawPath(
        band,
        Paint()..color = colour.withValues(alpha: ringOpacity),
      );
      if (ring.name == highlightedRing?.name) {
        canvas.drawPath(
          band,
          Paint()
            ..color = EdnaTheme.orange.withValues(alpha: ringOpacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .8,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(final _GlyphPainter old) =>
      old.kind != kind ||
      old.subType != subType ||
      old.hasAtmosphere != hasAtmosphere ||
      old.landable != landable ||
      old.hasSurfaceFacilities != hasSurfaceFacilities ||
      old.highlightedRing != highlightedRing ||
      old.rings != rings;
}
