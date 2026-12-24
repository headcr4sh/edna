import 'dart:math' as math;

import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

const _landingGap = 1.0;
const _facilityBars = [(-.55, .28), (-.4, .45), (-.25, .21)];
// Keep the tapered arc and the three port marks distinct on small moons.
double _landingStroke(double inner) => math.min(2.0, inner * .095);
const _landingStart = 115 * math.pi / 180;
const _landingSweep = 200 * math.pi / 180;
const _landingColour = Color(0xFF3BA7C5);
final _ringAngle = diagramSurface.roll;
const _ringAspect = .36;

/// Corner strokes shared by the diagram and the projected Orrery disc.
class BodyBrackets extends CustomPainter {
  const BodyBrackets(this.color, {this.stroke});

  static const diagramStroke = 1.8;
  final double? stroke;

  final Color color;

  static const _strokeRatio = .035;

  static double strokeWidth(double span) =>
      (span * _strokeRatio).clamp(1.2, 1.8);

  /// The stroke sits inside the frame. Planets and facilities leave one
  /// more stroke clear. Solve for the width using the final padded span.
  static double paddingFor(double span, {bool clearance = false}) {
    final strokes = clearance ? 2 : 1;
    return strokes * strokeWidth(span / (1 - 2 * strokes * _strokeRatio));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = this.stroke ?? strokeWidth(size.shortestSide);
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
  bool shouldRepaint(BodyBrackets oldDelegate) =>
      color != oldDelegate.color || stroke != oldDelegate.stroke;
}

/// A body's schematic glyph, with a blue halo and landing arc where applicable.
class BodyGlyph extends StatelessWidget {
  /// Scale a normal label so its font size never exceeds the disc diameter.
  static double labelScale(double diameter) =>
      math.min(1.0, diameter / EdnaTheme.fontBody);

  const BodyGlyph({
    required this.kind,
    this.body,
    this.clock,
    this.subType,
    this.hasAtmosphere = false,
    this.landable = false,
    this.hasSurfaceFacilities = false,
    this.rings = const [],
    this.highlightedRing,
    this.size = 40,
    this.mesh = false,
    super.key,
  });

  final SystemBody? body;
  final SurfaceClock? clock;
  final BodyKind kind;
  final String? subType;
  final bool hasAtmosphere;
  final bool landable;
  final bool hasSurfaceFacilities;
  final List<BodyRing> rings;
  final BodyRing? highlightedRing;
  final double size;
  final bool mesh;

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
    bool decorationsOnly = false,
    double schematicRings = 1,
    double diagram = 0,
    BodyRing? highlightedRing,
    SurfaceView surfaceView = diagramSurface,
    DateTime? time,
    DateTime? activityTime,
    Iterable<OrbitPoint>? limbLights,
    void Function(Canvas, Offset, double)? shade,
  }) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    _GlyphPainter(
      body.kind,
      body.subType,
      body.hasSurfaceAtmosphere,
      false, // The landing arc belongs to the diagram only.
      schematicRings > 0 ? body.rings : const [],
      limbLights: limbLights,
      body: body,
      diagram: diagram,
      projected: true,
      decorationsOnly: decorationsOnly,
      ringOpacity: schematicRings,
      highlightedRing: highlightedRing,
      surfaceView: surfaceView,
      time: time,
      activityTime: activityTime,
      shade: shade,
    ).paint(canvas, Size.square(size));
    canvas.restore();
  }

  /// The visible disc's radius within a glyph of the given size.
  static double discRadius(final BodyKind kind, final double size) =>
      size * (kind == BodyKind.star ? 0.3 : 0.34);

  static double _starGlowExtent(double radius, {required bool projected}) =>
      projected ? math.min(96.0, radius * 1.8) : radius * 1.8;

  static double hazeExtent(double radius) =>
      math.min(64.0, math.min(radius * .43, 8 + radius * .12));

  // Diagram symbols and distant planets share the same radius ratio.
  // One gradient works at any map scale, without per-star draw calls.
  static const smallGlobeRadius = 24.0;
  static const atmosphereScale = 1.43;
  static const _sky = RadialGradient(
    colors: [
      Color(0xF5AFEAFF),
      Color(0xDF51C4FF),
      Color(0xA32A9BE6),
      Color(0x501767BE),
      Color(0x00144494),
    ],
    stops: [.699, .734, .813, .911, 1],
  );

  static void paintSky(Canvas canvas, Offset center, double radius) {
    final outer = radius * atmosphereScale;
    canvas.drawCircle(
      center,
      (radius + outer) / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outer - radius
        ..shader = _sky.createShader(
          Rect.fromCircle(center: center, radius: outer),
        ),
    );
  }

  /// Extra space for the projected glyph. Measured rings have their own
  /// projection and can still be visible when the entire glyph is off screen.
  static double projectedMargin(
    SystemBody body,
    double radius, {
    required bool schematicRings,
  }) {
    var margin = body.hasSurfaceAtmosphere
        ? math.max(11.0, hazeExtent(radius))
        : 11.0;
    if (body.kind == BodyKind.star) {
      margin = _starGlowExtent(radius, projected: true);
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

  static double _limb(double disc, bool hasAtmosphere) =>
      hasAtmosphere ? disc * atmosphereScale : disc;

  /// Frame the whole landing arc. Only labels above a world need the extra
  /// height of the settlement bars, which sit between the two corners.
  static ({double outline, double top}) diagramRadii(
    BodyKind kind,
    double size, {
    required bool hasAtmosphere,
    required bool landable,
    required bool hasSurfaceFacilities,
  }) {
    final disc = discRadius(kind, size);
    if (kind != BodyKind.planet) return (outline: disc, top: disc);
    final limb = _limb(disc, hasAtmosphere);
    if (!landable && !hasSurfaceFacilities) return (outline: limb, top: limb);
    final inner = limb + _landingGap;
    final stroke = _landingStroke(inner);
    final outline = inner + stroke;
    var top = outline;
    if (hasSurfaceFacilities) {
      for (final (x, height) in _facilityBars) {
        top = math.max(top, (math.sqrt(1 - x * x) + height) * inner + stroke);
      }
    }
    return (outline: outline, top: top);
  }

  @override
  Widget build(final BuildContext context) {
    if (kind == BodyKind.barycentre) return const SizedBox.shrink();
    final glyph = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GlyphPainter(
          kind,
          subType,
          hasAtmosphere,
          landable,
          rings,
          body: body,
          clock: clock,
          decorationsOnly: mesh,
          highlightedRing: highlightedRing,
          hasSurfaceFacilities: hasSurfaceFacilities,
        ),
      ),
    );
    return clock == null ? glyph : RepaintBoundary(child: glyph);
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
    this.body,
    this.clock,
    this.projected = false,
    this.decorationsOnly = false,
    this.diagram = 1,
    this.hasSurfaceFacilities = false,
    this.ringOpacity = 1,
    this.highlightedRing,
    this.surfaceView = diagramSurface,
    this.time,
    this.activityTime,
    this.shade,
    this.limbLights,
  }) : super(
         repaint: Listenable.merge([
           bodyProgram,
           if (projected && hasAtmosphere) atmosphereProgram,
           clock,
         ]),
       );

  final double diagram;
  final Iterable<OrbitPoint>? limbLights;
  final bool projected;
  final bool decorationsOnly;
  final double ringOpacity;
  final BodyRing? highlightedRing;
  final SurfaceView surfaceView;
  final DateTime? time;
  final DateTime? activityTime;
  final void Function(Canvas, Offset, double)? shade;
  final SystemBody? body;
  final SurfaceClock? clock;
  final BodyKind kind;
  final String? subType;
  final bool hasAtmosphere;
  final bool landable;
  final bool hasSurfaceFacilities;
  final List<BodyRing> rings;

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

    final r = BodyGlyph.discRadius(kind, size.shortestSide);
    final surface = bodySurface(kind, subType, body);
    final starColour = kind == BodyKind.star ? surface.color : null;
    final halo = projected && hasAtmosphere
        ? r + math.min(7.0, r * .43)
        : BodyGlyph._limb(r, hasAtmosphere);
    final externalDisc = decorationsOnly && !projected;
    if (externalDisc) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(canvas.getLocalClipBounds())
          ..addOval(Rect.fromCircle(center: c, radius: r)),
      );
    }
    if (starColour != null) {
      // A mask blur allocates a texture for the entire transformed path,
      // even when only a sliver of an oblique star is on screen.
      final extent = BodyGlyph._starGlowExtent(r, projected: projected);
      final outer = r + extent;
      circle(
        outer,
        Paint()
          ..shader = RadialGradient(
            colors: [
              for (final alpha in const [.52, .28, .13, .082, .026, .004, 0.0])
                starColour.withValues(alpha: alpha),
            ],
            stops: [
              for (final t in const [0, .04, .13, .39, .58, .8, 1])
                (r + extent * t) / outer,
            ],
          ).createShader(Rect.fromCircle(center: c, radius: outer)),
      );
    } else if (hasAtmosphere && !projected) {
      // The schematic uses a broad, evenly lit blue rim at every zoom.
      // The globe itself covers the centre, or is clipped out above.
      circle(
        halo,
        Paint()
          ..shader = const RadialGradient(
            colors: [
              Color(0xB63CB4F0),
              Color(0x992180B9),
              Color(0xCC2B9DD4),
              Color(0x40338EB6),
            ],
            stops: [.699, .78, .92, 1],
          ).createShader(Rect.fromCircle(center: c, radius: halo)),
      );
    } else if (hasAtmosphere) {
      _drawAtmosphere(canvas, c, r, BodyGlyph.hazeExtent(r));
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
    if (externalDisc) canvas.restore();
    if (!decorationsOnly) {
      final color = surface.color;
      final shader = bodyProgram.value?.fragmentShader();
      final splitLava =
          shader != null && shade != null && surface.kind == SurfaceKind.lava;
      if (shader != null) {
        final temperature = body?.temperatureK ?? 290;
        final instant = time ?? clock?.value;
        final plasma = surface.kind == SurfaceKind.star
            ? activityTime ?? instant
            : null;
        shader
          ..setFloat(0, c.dx)
          ..setFloat(1, c.dy)
          ..setFloat(2, r)
          ..setFloat(3, surface.seed)
          ..setFloat(4, surface.kind.index.toDouble())
          ..setFloat(5, color.r)
          ..setFloat(6, color.g)
          ..setFloat(7, color.b)
          ..setFloat(8, surfaceView.roll)
          ..setFloat(9, starColour == null ? diagram : 0)
          ..setFloat(10, ((335 - temperature) / 400).clamp(0.0, .35))
          ..setFloat(11, surfaceView.latitude)
          ..setFloat(
            12,
            surfaceView.longitude -
                rotationAngle(body?.rotationPeriodDays, instant),
          )
          ..setFloat(13, surfaceView.perspective)
          // Integer harmonics in the shader join smoothly at each minute.
          ..setFloat(
            14,
            plasma == null
                ? 0
                : (plasma.microsecondsSinceEpoch %
                          Duration.microsecondsPerMinute) *
                      (2 * math.pi / Duration.microsecondsPerMinute),
          )
          ..setFloat(15, stellarDetail(clock?.radius ?? r))
          ..setFloat(16, surface.lavaExposure)
          ..setFloat(17, splitLava ? 1 : 0)
          ..setFloat(18, hasAtmosphere ? 1 : 0);
        circle(r, Paint()..shader = shader);
      } else if (starColour != null) {
        circle(r, Paint()..color = color);
      } else {
        circle(
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [color, Color.lerp(color, Colors.black, .16 * diagram)!],
            ).createShader(Rect.fromCircle(center: c, radius: r)),
        );
      }
      if (subType?.toLowerCase().contains('black hole') == true) {
        final width = math.min(1.0, r / 30);
        circle(
          r - width / 2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = const Color(0xFF41464A),
        );
      }
      if (starColour == null) shade?.call(canvas, c, r);
      if (splitLava) {
        // Add self-emission after shading the crust, before the near rings.
        shader.setFloat(17, 2);
        circle(
          r,
          Paint()
            ..shader = shader
            ..blendMode = BlendMode.plus,
        );
      }
      shader?.dispose();
    }
    _drawRings(canvas, c, bands, front: true);
    if (landable && starColour == null) {
      _drawLandingArc(canvas, c, halo + _landingGap);
    }
  }

  void _drawAtmosphere(Canvas canvas, Offset c, double r, double extent) {
    if (extent <= 0) return;
    if (r <= BodyGlyph.smallGlobeRadius) {
      BodyGlyph.paintSky(canvas, c, r);
      return;
    }
    final shader = atmosphereProgram.value?.fragmentShader();
    if (shader == null) return;
    // Restrict shading to the annulus even when the planet fills the viewport.
    final shell = BodyGlyph.discPath(c, r + extent)
      ..fillType = PathFillType.evenOdd
      ..addPath(BodyGlyph.discPath(c, r * .995), Offset.zero);
    final lights = limbLights?.toList(growable: false);
    final count = math.max(1, lights?.length ?? 0);
    shader
      ..setFloat(0, c.dx)
      ..setFloat(1, c.dy)
      ..setFloat(2, r)
      ..setFloat(3, extent)
      ..setFloat(7, 1 / count);
    final paint = Paint()..shader = shader;
    if (count > 1) paint.blendMode = BlendMode.plus;
    for (int i = 0; i < count; i++) {
      final sun = lights == null || lights.isEmpty
          ? (x: 0.0, y: 0.0, z: 1.0)
          : lights[i];
      shader
        ..setFloat(4, sun.x)
        ..setFloat(5, sun.y)
        ..setFloat(6, sun.z);
      canvas.drawPath(shell, paint);
    }
    shader.dispose();
  }

  void _drawLandingArc(
    final Canvas canvas,
    final Offset center,
    final double inner,
  ) {
    final start = center + Offset.fromDirection(_landingStart, inner);
    final path = Path()..moveTo(start.dx, start.dy);
    final stroke = _landingStroke(inner);
    const segments = 32;
    for (var i = 1; i <= segments; i++) {
      final fraction = i / segments;
      final angle = _landingStart + _landingSweep * fraction;
      final thickness = stroke * math.sin(math.pi * fraction);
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
    paint.strokeWidth = math.min(inner * .085, 2.0);
    for (final (x, height) in _facilityBars) {
      final base = center + Offset(x, -math.sqrt(1 - x * x)) * inner;
      canvas.drawLine(
        base.translate(0, -stroke * .25),
        base.translate(0, -height * inner - stroke),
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
      old.decorationsOnly != decorationsOnly ||
      old.body != body ||
      old.kind != kind ||
      old.subType != subType ||
      old.hasAtmosphere != hasAtmosphere ||
      old.landable != landable ||
      old.hasSurfaceFacilities != hasSurfaceFacilities ||
      old.highlightedRing != highlightedRing ||
      old.rings != rings;
}
