import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;

import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/pulsar.dart';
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
const _ringAngle = -13.5 * math.pi / 180;
const _ringAspect = .125;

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

  static const maxRingScale = 2.2;

  /// Outer radius in disc radii, based on the HIP 95634 system map.
  /// Belts have separate symbols on the orbit lines.
  static double ringScale(List<BodyRing> rings) {
    var count = 0;
    for (final ring in rings) {
      if (!ring.isBelt && ++count == 2) return maxRingScale;
    }
    return count == 0 ? 0 : 2;
  }

  static double diagramWidth(
    BodyKind kind,
    double size,
    List<BodyRing> rings,
  ) => math.max(size, 2 * discRadius(kind, size) * ringScale(rings));

  /// Pick a visible schematic ring in glyph coordinates relative to the disc.
  static BodyRing? pickRing(
    Offset relativeToCenter,
    SystemBody body,
    double size,
  ) {
    if (body.kind == BodyKind.barycentre || body.rings.isEmpty) return null;
    final radius = discRadius(body.kind, size);
    final outerRadius = radius * ringScale(body.rings);
    if (relativeToCenter.distanceSquared > outerRadius * outerRadius) {
      return null;
    }
    final local = Offset.fromDirection(
      relativeToCenter.direction - _ringAngle,
      relativeToCenter.distance,
    );
    if (local.dy < 0 && relativeToCenter.distanceSquared <= radius * radius) {
      return null;
    }
    final distance = Offset(local.dx, local.dy / _ringAspect).distance;
    for (final (ring, inner, outer) in _ringBands(body.rings, radius)) {
      if (distance >= inner && distance <= outer) return ring;
    }
    return null;
  }

  /// A side view of one cone, also used during the flight into the Orrery.
  static void paintJet(
    Canvas canvas,
    Offset center,
    Offset tip,
    double width,
    StellarJets jet,
    double phase,
    double seed,
    double opacity,
  ) {
    final delta = tip - center;
    final length = delta.distance;
    if (length < .5 || !length.isFinite || !width.isFinite || width <= 0) {
      return;
    }
    final shader = jetProgram.value?.fragmentShader();
    if (shader == null) return;
    shader
      ..setFloat(0, phase)
      ..setFloat(1, jet is Pulsar ? jet.activity : 0)
      ..setFloat(2, seed)
      ..setFloat(3, opacity)
      ..setFloat(4, length)
      ..setFloat(5, width)
      ..setFloat(6, jet is WhiteDwarfJets ? 1 : 0)
      ..setFloat(7, 0);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(delta.direction);
    canvas.drawRect(
      Rect.fromLTRB(0, -width, length, width),
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.screen,
    );
    canvas.restore();
    shader.dispose();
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

  // An optical flare stays horizontal even on the stretched off-axis disc.
  static void _whiteDwarfFlare(Canvas canvas, Offset center, double radius) {
    final transform = canvas.getTransform();
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(math.atan2(-transform[1], transform[5]));
    const beam = RadialGradient(
      colors: [
        Color(0xFFFFFFFF),
        Color(0xFFAEEBFF),
        Color(0xA65AAEFF),
        Color(0x002C73FF),
      ],
      stops: [0, .28, .52, 1],
    );
    final width = WhiteDwarfJets.radii * radius;
    void streak(double height, double opacity) {
      canvas.save();
      canvas.scale(width, height);
      const rect = Rect.fromLTRB(-1, -1, 1, 1);
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: opacity)
          ..shader = beam.createShader(rect),
      );
      canvas.restore();
    }

    streak(radius * .29, .44);
    streak(math.max(1.0, radius * .047), 1);
    canvas.restore();
  }

  static double hazeExtent(double radius) =>
      math.min(64.0, math.min(radius * .43, 8 + radius * .12));

  /// Fade both the lit sky and the surface haze in logical screen pixels.
  static double atmosphereOpacity(double radius) {
    final t = ((radius - 16) / 16).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static const atmosphereScale = 1.43;
  static const _sky = RadialGradient(
    colors: [
      Color(0xD00E385E),
      Color(0xCD16547E),
      Color(0xDA23729A),
      Color(0x00215D78),
    ],
    stops: [.66, .82, .92, 1],
  );

  // The globe covers the centre. A separate inner cutout would leave
  // two antialiased edges and let the background show between them.
  static void paintSky(
    Canvas canvas,
    Offset center,
    double radius, {
    double opacity = 1,
  }) {
    final outer = radius * atmosphereScale;
    canvas.drawCircle(
      center,
      outer,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, opacity)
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
      margin = body.isBlackHole
          ? radius * (accretionExtent - 1)
          : WhiteDwarfJets.matches(body.subType)
          ? radius * (WhiteDwarfJets.radii - 1)
          : _starGlowExtent(radius, projected: true);
    }
    if (schematicRings) {
      margin = math.max(margin, radius * (ringScale(body.rings) - 1));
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
      width: diagramWidth(kind, size, rings),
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
  final innerRadius = radius * 1.35;
  final gap = radius * .06;
  final width =
      (radius * BodyGlyph.ringScale(sorted) - innerRadius + gap) /
      sorted.length;
  return [
    for (final (i, ring) in sorted.indexed)
      (ring, innerRadius + i * width, innerRadius + (i + 1) * width - gap),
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
           if (body != null && StellarJets.of(body) != null) jetProgram,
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
    final hole = surface.kind == SurfaceKind.blackHole;
    final jet = body == null ? null : StellarJets.of(body!);
    final scale = hole
        ? diagramShadowScale
        : jet != null
        ? jet.coreScale
        : 1.0;
    final core = r * (1 - (1 - scale) * diagram);
    if (jet != null && !decorationsOnly && !projected) {
      final reach = r * jet.diagramReach;
      final axis = Offset.fromDirection(StellarJets.diagramAngle, reach);
      for (final end in [c - axis, c + axis]) {
        BodyGlyph.paintJet(
          canvas,
          c,
          end,
          reach * jet.spread,
          jet,
          jet.phase(time ?? clock?.value),
          surface.seed,
          1,
        );
      }
    }
    final starColour = kind == BodyKind.star && !hole ? surface.color : null;
    final halo = projected && hasAtmosphere
        ? r + math.min(7.0, r * .43)
        : BodyGlyph._limb(r, hasAtmosphere);
    final externalDisc = decorationsOnly && !projected;
    if (externalDisc && starColour != null) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(canvas.getLocalClipBounds())
          ..addOval(
            Rect.fromCircle(
              center: c,
              radius: jet is WhiteDwarfJets ? core * .95 : core,
            ),
          ),
      );
    }
    if (starColour != null) {
      // A mask blur allocates a texture for the entire transformed path,
      // even when only a sliver of an oblique star is on screen.
      final extent = switch (jet) {
        WhiteDwarfJets() => core * 2.5,
        Pulsar() => math.min(core * 6.5, 96.0),
        null => BodyGlyph._starGlowExtent(core, projected: projected),
      };
      final outer = core + extent;
      circle(
        outer,
        Paint()
          ..shader = RadialGradient(
            colors: jet is WhiteDwarfJets
                ? const [
                    Color(0xF5E5FAFF),
                    Color(0xB590DCFF),
                    Color(0x7354B9FF),
                    Color(0x2A2F8CFF),
                    Color(0x141C68DF),
                    Color(0x041452C7),
                    Color(0x001452C7),
                  ]
                : jet != null
                ? const [
                    Color(0xDBBBE9FF),
                    Color(0x998DAEFF),
                    Color(0x615B6CFF),
                    Color(0x2F4857ED),
                    Color(0x133436AC),
                    Color(0x043234AD),
                    Color(0x003234AD),
                  ]
                : [
                    for (final alpha in const [
                      .52,
                      .28,
                      .13,
                      .082,
                      .026,
                      .004,
                      0.0,
                    ])
                      starColour.withValues(alpha: alpha),
                  ],
            stops: [
              for (final t in const [0, .04, .13, .39, .58, .8, 1])
                (core + extent * t) / outer,
            ],
          ).createShader(Rect.fromCircle(center: c, radius: outer)),
      );
      if (jet is WhiteDwarfJets) BodyGlyph._whiteDwarfFlare(canvas, c, core);
    } else if (hasAtmosphere && !projected) {
      if (!externalDisc) BodyGlyph.paintSky(canvas, c, r);
    } else if (hasAtmosphere) {
      _drawAtmosphere(canvas, c, r, BodyGlyph.hazeExtent(r));
    }
    if (externalDisc && starColour != null) canvas.restore();
    if (!decorationsOnly) {
      final color = surface.color;
      final shader = bodyProgram.value?.fragmentShader();
      final splitLava =
          shader != null && shade != null && surface.kind == SurfaceKind.lava;
      if (shader != null) {
        final view = hole && diagram == 1
            ? blackHoleDiagramSurface
            : surfaceView;
        final instant = time ?? clock?.value;
        final plasma = surface.kind.activeStar ? activityTime ?? instant : null;
        shader
          ..setFloat(0, c.dx)
          ..setFloat(1, c.dy)
          ..setFloat(2, core)
          ..setFloat(3, surface.seed)
          ..setFloat(4, surface.kind.index.toDouble())
          ..setFloat(5, color.r)
          ..setFloat(6, color.g)
          ..setFloat(7, color.b)
          ..setFloat(8, view.roll)
          ..setFloat(9, starColour == null ? diagram : 0)
          ..setFloat(10, surface.polarCap)
          ..setFloat(11, view.latitude)
          ..setFloat(
            12,
            hole
                ? view.longitude
                : view.longitude -
                      rotationAngle(body?.rotationPeriodDays, instant),
          )
          ..setFloat(13, view.perspective)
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
          ..setFloat(
            18,
            hasAtmosphere && projected ? BodyGlyph.atmosphereOpacity(r) : 0,
          );
        circle(hole ? core * accretionExtent : core, Paint()..shader = shader);
      } else if (starColour != null || hole) {
        circle(core, Paint()..color = color);
      } else {
        circle(
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [color, Color.lerp(color, Colors.black, .16 * diagram)!],
            ).createShader(Rect.fromCircle(center: c, radius: r)),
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
    _drawRings(canvas, c, r);
    if (landable && starColour == null) {
      _drawLandingArc(canvas, c, halo + _landingGap);
    }
  }

  void _drawAtmosphere(Canvas canvas, Offset c, double r, double extent) {
    final opacity = BodyGlyph.atmosphereOpacity(r);
    if (opacity == 0) return;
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
      ..setFloat(7, opacity / count);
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

  // The diagram has a fixed light from the left. The shadow falls across
  // the far, right-hand arc in the ring plane, before foreshortening.
  static const _ringShade = SweepGradient(
    colors: [
      Color(0x00000000),
      Color(0x00000000),
      Color(0xB700000A),
      Color(0xCB00000A),
      Color(0x00000000),
      Color(0x00000000),
    ],
    stops: [0, .60, .70, .875, .915, 1],
  );

  void _drawRings(Canvas canvas, Offset center, double radius) {
    final bands = _ringBands(rings, radius);
    if (bands.isEmpty) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_ringAngle);
    // Occlude just the far semicircle. This works for both a painted disc
    // and a globe already drawn by the GPU in the layer below.
    final extent = bands.last.$3 + 1;
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Rect.fromCircle(center: Offset.zero, radius: extent))
        ..addArc(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          math.pi,
          math.pi,
        )
        ..close(),
    );
    canvas.save();
    canvas.scale(1, _ringAspect);
    final shadow = Paint()
      ..color = Colors.white.withValues(alpha: ringOpacity)
      ..shader = _ringShade.createShader(
        Rect.fromCircle(center: Offset.zero, radius: extent),
      );
    for (final (ring, inner, outer) in bands) {
      final band = BodyGlyph.discPath(Offset.zero, outer)
        ..fillType = PathFillType.evenOdd
        ..addPath(BodyGlyph.discPath(Offset.zero, inner), Offset.zero);
      final material = ring.type?.toLowerCase();
      final colour = switch (material) {
        'icy' => const Color(0xFFE2ECFF),
        'metallic' => const Color(0xFFADB3D2),
        'metal rich' => const Color(0xFFC6C7E4),
        _ => const Color(0xFFB8ABB6),
      };
      final paint = Paint()
        ..color = colour.withValues(alpha: .84 * ringOpacity);
      if (material == 'rocky') {
        // Several fine strata within one selectable ring.
        paint.shader = ui.Gradient.radial(
          Offset.zero,
          outer,
          const [
            Color(0xFF746977),
            Color(0xFF8F8290),
            Color(0xFFB4A3AF),
            Color(0xFFB4A3AF),
            Color(0xFF8F818F),
            Color(0xFF746976),
          ],
          [
            for (final t in const [0, .28, .31, .56, .59, 1])
              1 - (1 - t) * (1 - inner / outer),
          ],
        );
      }
      canvas.drawPath(band, paint);
      canvas.drawPath(band, shadow);
    }
    canvas.restore();
    // Keep both rims the same stroke width even along the narrow axis.
    for (final (ring, inner, outer) in bands) {
      if (ring.name != highlightedRing?.name) continue;
      final outline = Paint()
        ..color = EdnaTheme.orange.withValues(alpha: ringOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8;
      for (final r in [inner, outer]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: 2 * r,
            height: 2 * r * _ringAspect,
          ),
          outline,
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
