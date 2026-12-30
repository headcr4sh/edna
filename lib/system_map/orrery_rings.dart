import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_light.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_path.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';

/// Project the measured annuli in the same frame as the body's satellites.
/// The journal gives the material and radii but no independent ring tilt.
final class OrreryRings {
  OrreryRings(
    this.node,
    this.view,
    this.position,
    OrreryDisc? disc,
    double progress,
    Offset? diagramCenter, {
    this.light,
    bool canvasShadows = true,
  }) {
    final depth = view.depth(position);
    final focal = view.size.height * view.focalLength / 2;
    // Keep local coordinates bounded even as the centre passes the eye.
    final unit = math.max(node.outerRingRadiusKm, depth);
    final w = depth / unit;
    _scale = focal / unit;
    final radius = node.body.physicalRadiusKm ?? 0;
    _outer = node.outerRingRadiusKm * _scale;
    // At overview scale a whole ring system may be smaller than the minimum
    // planet symbol. Blend out its compact glyph as the rings resolve.
    if (disc != null && disc.enlarged) {
      final glyphScale = BodyGlyph.ringScale(node.body.rings);
      final resolved =
          math.max(
            radius * _scale,
            _outer / (glyphScale == 0 ? 1.44 : glyphScale),
          ) /
          (disc.radius * w);
      opacity = progress * ((resolved - .65) / .35).clamp(0, 1);
    } else {
      opacity = progress;
    }
    if (opacity == 0) return;

    // Rotate the in-plane axes so +Y points towards the observer. The plane
    // through the sphere's limb satisfies dot(eye, point) = radius². Its
    // intersection with the rings splits the visible front from the back.
    final eye = view.frustum.eye - position;
    final axes = node.equator;
    final facing = axes.facing(eye);
    final length = facing.length;
    x = facing.x;
    y = facing.y;
    if (light case final illumination? when radius > 0 && canvasShadows) {
      for (final sun in illumination.sources) {
        _addShadow(
          Offset(sun.dot(x), sun.dot(y)),
          sun.dot(axes.normal).abs(),
          radius * _scale,
        );
      }
    }
    // At system scale a star can be an enlarged icon, with an entire
    // inner belt smaller than the icon while an outer belt is resolved.
    _split =
        disc == null ||
            length == 0 ||
            (disc.enlarged && node.body.kind == BodyKind.star)
        ? _outer
        : math.min(_outer, radius * radius * _scale / length);

    // Restrict the camera projection to the two axes. Keep the homogeneous
    // depth term so the near edge grows correctly even at close quarters.
    final m = view.matrix;
    double row(int i, OrbitPoint a) =>
        m[i] * a.x + m[i + 4] * a.y + m[i + 8] * a.z;
    double dx(OrbitPoint a) => row(0, a) * view.size.width / (2 * focal);
    double dy(OrbitPoint a) => -row(1, a) * view.size.height / (2 * focal);
    final delta = position - view.focus;
    final offset = Offset(dx(delta), dy(delta)) * _scale;
    _origin = diagramCenter == null || progress == 1 || disc == null
        ? view.center
        : view.center +
              (diagramCenter - view.center - offset / w) * (1 - progress);
    _projection = Float64List.fromList([
      dx(x),
      dy(x),
      0,
      row(3, x) / focal,
      dx(y),
      dy(y),
      0,
      row(3, y) / focal,
      0,
      0,
      1,
      0,
      offset.dx,
      offset.dy,
      0,
      w,
    ]);
  }

  final OrreryNode node;
  final ViewProjection view;
  final OrbitPoint position;
  late final OrbitPoint x, y;
  final OrreryLight? light;
  final _shadows = <Path>[];
  late final double opacity;
  late final double _scale, _outer, _split;
  late final Offset _origin;
  late final Float64List _projection;

  static const _near = .00001;
  double _depth(Offset p) =>
      _projection[3] * p.dx + _projection[7] * p.dy + _projection[15];
  double _dx(Offset p) =>
      _projection[0] * p.dx + _projection[4] * p.dy + _projection[12];
  double _dy(Offset p) =>
      _projection[1] * p.dx + _projection[5] * p.dy + _projection[13];
  Offset _pixel(Offset p) => _origin + Offset(_dx(p), _dy(p)) / _depth(p);

  // Clip both filled bands and wireframe spokes in the ring plane before
  // division by depth, even when the camera is inside a belt.
  late final _edges = (Offset.zero & view.size).shift(-_origin);
  late final _planes = <double Function(Offset)>[
    (p) => _depth(p) - _near,
    (p) => _dx(p) - _edges.left * _depth(p),
    (p) => _edges.right * _depth(p) - _dx(p),
    (p) => _dy(p) - _edges.top * _depth(p),
    (p) => _edges.bottom * _depth(p) - _dy(p),
  ];

  /// Inside the planet's silhouette only the foreground arc can be picked.
  BodyRing? pick(Offset screen, {required bool front}) {
    if (opacity == 0 || (front && _split == _outer)) return null;
    // Invert the two perspective equations at the pointer, in the same
    // plane as the measured bands. An edge-on plane has no pickable area.
    final p = screen - _origin, m = _projection;
    final a = m[0] - p.dx * m[3], b = m[4] - p.dx * m[7];
    final c = m[1] - p.dy * m[3], d = m[5] - p.dy * m[7];
    final det = a * d - b * c;
    if (det.abs() < 1e-12) return null;
    final x = p.dx * m[15] - m[12], y = p.dy * m[15] - m[13];
    final point = Offset(x * d - y * b, y * a - x * c) / det;
    if (_depth(point) < _near || (front && point.dy < _split)) return null;
    final km = point.distance / _scale;
    for (final ring in node.body.rings.reversed) {
      if (ring.hasDimensions &&
          km >= ring.innerRadiusKm! &&
          km <= ring.outerRadiusKm!) {
        return ring;
      }
    }
    return null;
  }

  // The planet blocks a cylinder of parallel rays. Its intersection with
  // the ring plane is a half ellipse pointing away from this sun.
  void _addShadow(Offset sun, double elevationSine, double radius) {
    if (sun.distanceSquared < 1e-12) return;
    final away = -sun / sun.distance;
    final side = Offset(-away.dy, away.dx) * radius;
    if (elevationSine * _outer < radius * .001) {
      final end = away * (_outer * 2);
      _shadows.add(
        Path()..addPolygon([side, side + end, end - side, -side], true),
      );
      return;
    }
    final tip = away * (radius / elevationSine);
    if (node.body.rings.every(
      (r) => !r.hasDimensions || r.innerRadiusKm! * _scale >= tip.distance,
    )) {
      return;
    }
    final a = tip + side, b = tip - side;
    _shadows.add(
      Path()
        ..moveTo(side.dx, side.dy)
        ..conicTo(a.dx, a.dy, tip.dx, tip.dy, math.sqrt1_2)
        ..conicTo(b.dx, b.dy, -side.dx, -side.dy, math.sqrt1_2)
        ..close(),
    );
  }

  // Clip in the ring plane before dividing by depth. A wide ring can cross
  // the eye plane, projecting even a small patch millions of pixels away.
  (Path, Rect)? _patch({required bool front}) {
    final bounds = Rect.fromLTRB(
      -_outer,
      front ? _split : -_outer,
      _outer,
      _outer,
    );
    var points = [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomRight,
      bounds.bottomLeft,
    ];
    for (final distance in _planes) {
      if (points.isEmpty) return null;
      final input = points;
      points = [];
      var a = input.last;
      var da = distance(a);
      for (final b in input) {
        final db = distance(b);
        if ((da >= 0) != (db >= 0)) {
          points.add(Offset.lerp(a, b, da / (da - db))!);
        }
        if (db >= 0) points.add(b);
        a = b;
        da = db;
      }
    }

    final viewport = Offset.zero & view.size;
    if (points.length < 3) return null;

    Rect? screen;
    for (final p in points) {
      final pixel = _pixel(p);
      if (!pixel.isFinite) return null;
      final box = Rect.fromPoints(pixel, pixel);
      screen = screen?.expandToInclude(box) ?? box;
    }
    final layer = screen!.inflate(1).intersect(viewport);
    if (layer.isEmpty) return null;
    return (Path()..addPolygon(points, true), layer);
  }

  void paint(
    Canvas canvas, {
    required bool front,
    ColorFilter? filter,
    BodyRing? highlighted,
    BodyRing? hovered,
  }) {
    if (opacity == 0 || (front && _split == _outer)) return;
    final visiblePatch = _patch(front: front);
    if (visiblePatch == null) return;
    final (patch, layer) = visiblePatch;
    // Keep the shadows within the translucent ring material. In particular,
    // neither the gaps between rings nor the grid should be shaded. Start
    // both layers in viewport coordinates, outside the perspective transform.
    final shadowed = _shadows.isNotEmpty;
    if (shadowed) canvas.saveLayer(layer, Paint()..colorFilter = filter);
    canvas.save();
    canvas.translate(_origin.dx, _origin.dy);
    canvas.transform(_projection);
    final paint = Paint()
      ..colorFilter = shadowed ? null : filter
      ..isAntiAlias = false;
    for (final ring in node.body.rings) {
      if (!ring.hasDimensions) continue;
      final inner = ring.innerRadiusKm! * _scale;
      final outer = ring.outerRadiusKm! * _scale;
      // Transparent gradient stops can still tint the surrounding rectangle
      // on the GPU. Submit only the measured band, clipped before projection.
      final band = BodyGlyph.discPath(Offset.zero, outer)
        ..fillType = PathFillType.evenOdd
        ..addPath(BodyGlyph.discPath(Offset.zero, inner), Offset.zero);
      final visible = Path.combine(PathOperation.intersect, band, patch);
      if (ring.isBelt) {
        canvas.drawPath(
          visible,
          Paint()
            ..colorFilter = shadowed ? null : filter
            ..color = _beltColor.withValues(alpha: .05 * opacity),
        );
        continue;
      }
      final colour = BodyGlyph.ringColour(ring);
      final start = inner / outer;
      final width = 1 - start;
      // Feather the measured edges by about one screen pixel at the centre.
      final edge = math.min(.9 * _projection[15].abs() / outer, width * .08);
      paint.shader = Gradient.radial(
        Offset.zero,
        outer,
        [
          for (final a in const [0, .66, .72, .68, .64, .51, .54, .46, 0])
            colour.withValues(alpha: a * opacity),
        ],
        [
          start,
          start + edge,
          for (final t in const [.12, .33, .64, .69, .83]) start + width * t,
          1 - edge,
          1,
        ],
      );
      canvas.drawPath(visible, paint);
    }
    if (shadowed) {
      final shadow = light!.shadowPaint();
      if (_shadows.length > 1) {
        canvas.restore();
        canvas.saveLayer(layer, Paint()..blendMode = BlendMode.srcATop);
        canvas.translate(_origin.dx, _origin.dy);
        canvas.transform(_projection);
      } else {
        shadow.blendMode = BlendMode.srcATop;
      }
      for (final path in _shadows) {
        canvas.drawPath(
          Path.combine(PathOperation.intersect, path, patch),
          shadow,
        );
      }
    }
    canvas.restore();
    if (shadowed) canvas.restore();
    for (final ring in node.body.rings) {
      if (!ring.hasDimensions) continue;
      final selected = ring.name == highlighted?.name;
      final over = ring.isBelt && ring.name == hovered?.name;
      if (ring.isBelt) {
        _spokes(canvas, ring, front, filter);
      } else if (!selected) {
        continue;
      }
      final stroke = outlineStyle(selected, over);
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke.width
        ..colorFilter = selected || over ? null : filter
        ..color = stroke.color;
      _outline(canvas, ring, front, pen);
    }
  }

  ({Color color, double width}) outlineStyle(bool selected, bool hovered) => (
    width: selected || hovered ? 1.5 : 1.2,
    color: selected
        ? EdnaTheme.orange.withValues(alpha: opacity)
        : hovered
        ? const Color(0xFFFFFFFF).withValues(alpha: opacity)
        : _beltColor.withValues(alpha: .67 * opacity),
  );

  static const _beltColor = Color(0xFFB75628);

  // Spokes mark the extent of the belt, not individual cluster positions.
  // Anchor them to the host's equator so they stay put as the camera turns.
  void _spokes(Canvas canvas, BodyRing ring, bool front, ColorFilter? filter) {
    final inner = ring.innerRadiusKm! * _scale;
    final outer = ring.outerRadiusKm! * _scale;
    final axis = node.equator.p;
    final phase = math.atan2(axis.dot(y), axis.dot(x));
    final lines = Path();
    const count = 40;
    spokes:
    for (var i = 0; i < count; ++i) {
      final direction = Offset.fromDirection(phase + 2 * math.pi * i / count);
      if (front && direction.dy * outer <= _split) continue;
      final start = front ? math.max(inner, _split / direction.dy) : inner;
      var a = direction * start, b = direction * outer;
      for (final distance in _planes) {
        final da = distance(a), db = distance(b);
        if (da < 0 && db < 0) continue spokes;
        if (da < 0) {
          a = Offset.lerp(a, b, da / (da - db))!;
        } else if (db < 0) {
          b = Offset.lerp(a, b, da / (da - db))!;
        }
      }
      final p = _pixel(a), q = _pixel(b);
      lines
        ..moveTo(p.dx, p.dy)
        ..lineTo(q.dx, q.dy);
    }
    canvas.drawPath(
      lines,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..colorFilter = filter
        ..color = _beltColor.withValues(alpha: .47 * opacity),
    );
  }

  // Stroke only the circular edges, never the straight cuts at the limb
  // or near plane. Project before stroking for a constant width in pixels.
  void _outline(Canvas canvas, BodyRing ring, bool front, Paint pen) {
    final shift = _origin - view.center;
    canvas.save();
    canvas.translate(shift.dx, shift.dy);
    for (final km in [ring.innerRadiusKm!, ring.outerRadiusKm!]) {
      final r = km * _scale;
      if (front && r <= _split) continue;
      final edge = OrreryPath.ellipse(
        view,
        position,
        x * km,
        y * km,
        start: front ? math.asin(_split / r) : null,
        offset: shift,
      );
      canvas.drawPath(edge.path, pen);
    }
    canvas.restore();
  }
}
