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
      final resolved =
          math.max(radius * _scale, _outer / 1.44) / (disc.radius * w);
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
    final u = eye.dot(axes.p), v = eye.dot(axes.q);
    final length = math.sqrt(u * u + v * v);
    x = length == 0 ? axes.p : (axes.p * v - axes.q * u) * (1 / length);
    y = length == 0 ? axes.q : (axes.p * u + axes.q * v) * (1 / length);
    if (light case final illumination? when radius > 0) {
      for (final sun in illumination.sources) {
        _addShadow(
          Offset(sun.dot(x), sun.dot(y)),
          sun.dot(axes.normal).abs(),
          radius * _scale,
        );
      }
    }
    _split = disc == null || length == 0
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
    final along = Offset(dx(x), dy(x)) * w - offset * (row(3, x) / focal);
    bandAngle =
        ((along.direction + math.pi / 2) % math.pi - math.pi / 2) * opacity;
  }

  final OrreryNode node;
  final ViewProjection view;
  final OrbitPoint position;
  late final OrbitPoint x, y;
  final OrreryLight? light;
  final _shadows = <Path>[];
  late final double opacity;
  double bandAngle = 0;
  late final double _scale, _outer, _split;
  late final Offset _origin;
  late final Float64List _projection;

  static const _near = .00001;
  double _depth(Offset p) =>
      _projection[3] * p.dx + _projection[7] * p.dy + _projection[15];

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
    void clip(double Function(Offset) distance) {
      if (points.isEmpty) return;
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

    final m = _projection;
    double dx(Offset p) => m[0] * p.dx + m[4] * p.dy + m[12];
    double dy(Offset p) => m[1] * p.dx + m[5] * p.dy + m[13];
    final viewport = Offset.zero & view.size;
    final edges = viewport.shift(-_origin);
    clip((p) => _depth(p) - _near);
    clip((p) => dx(p) - edges.left * _depth(p));
    clip((p) => edges.right * _depth(p) - dx(p));
    clip((p) => dy(p) - edges.top * _depth(p));
    clip((p) => edges.bottom * _depth(p) - dy(p));
    if (points.length < 3) return null;

    Rect? screen;
    for (final p in points) {
      final pixel = _origin + Offset(dx(p), dy(p)) / _depth(p);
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
    if (highlighted != null && highlighted.hasDimensions) {
      _outline(canvas, highlighted, front);
    }
  }

  // Stroke only the circular edges, never the straight cuts at the limb
  // or near plane. Project before stroking for a constant width in pixels.
  void _outline(Canvas canvas, BodyRing ring, bool front) {
    final shift = _origin - view.center;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = EdnaTheme.orange.withValues(alpha: opacity);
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
