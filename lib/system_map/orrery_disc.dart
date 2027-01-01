import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/widgets.dart' show Matrix4;

/// The perspective silhouette of a spherical body, in logical pixels.
/// The old overview symbol is the minimum size, even for an unknown radius.
final class OrreryDisc {
  OrreryDisc._(
    this.center,
    this.radius,
    this._axis,
    this._stretch, {
    this.enlarged = false,
  });

  final Offset center;
  final double radius;
  final bool enlarged;
  final Offset _axis;
  final double _stretch;

  static OrreryDisc? project(
    ViewProjection view,
    GalaxyPoint position,
    SystemBody body,
  ) {
    final p = view.project(position, clipDepth: false, clipViewport: false);
    if (p == null || !p.isFinite) return null;
    final depth = view.depth(position);
    final star = body.kind == BodyKind.star;
    final km = body.physicalRadiusKm;
    final known = km != null && km.isFinite && km > 0;
    final size = known ? km : (star ? 500000 : 5000);
    final base = star
        ? (14 + math.log(1 + size / 150000) * 2).clamp(14.0, 23.0)
        : (3 + math.log(1 + size / 1200) * 2).clamp(3.0, 12.0);
    final minimum =
        base *
        math.sqrt(view.distance / depth).clamp(.65, 1.6) *
        (body.isBlackHole
            ? diagramShadowScale
            : switch (StellarJets.of(body)) {
                Pulsar() => .30,
                WhiteDwarfJets() => .60,
                null => 1.0,
              });

    // Tangents from the eye give a circle on axis. Off axis the apparent
    // centre moves outwards and the silhouette stretches in that direction.
    final ratio = known ? km / depth : 0.0;
    final k = 1 - ratio * ratio;
    if (k <= 0 || !k.isFinite) return null;
    final focal = view.size.height * view.focalLength / 2;
    final radius = focal * ratio / math.sqrt(k);
    if (radius <= minimum) {
      return OrreryDisc._(p, minimum, Offset.zero, 1, enlarged: true);
    }
    final origin = view.center;
    final offset = p - origin;
    if (offset == Offset.zero) {
      return OrreryDisc._(p, radius, Offset.zero, 1);
    }
    final stretch = math.sqrt(1 + offset.distanceSquared / (focal * focal * k));
    if (!(stretch * radius).isFinite) return null;
    return OrreryDisc._(
      origin + offset / k,
      radius,
      offset / offset.distance,
      stretch,
    );
  }

  /// Half-width on screen, also for an obliquely viewed sphere.
  double get extentX =>
      radius * math.sqrt(1 + (_stretch * _stretch - 1) * _axis.dx * _axis.dx);
  double get extentY =>
      radius * math.sqrt(1 + (_stretch * _stretch - 1) * _axis.dy * _axis.dy);
  double get outerRadius => radius * _stretch;

  /// The axis-aligned bounds of the stretched disc plus any local halo.
  /// Keep layer sizes in screen space, even at grazing camera angles.
  Rect visibleBounds(Size size, {double margin = 0}) {
    final scale = 1 + margin / radius;
    return Rect.fromCenter(
      center: center,
      width: 2 * extentX * scale,
      height: 2 * extentY * scale,
    ).intersect(Offset.zero & size);
  }

  /// Projected limb in the local coordinates of a foreground widget.
  Path silhouette(Offset origin) {
    final oval = Path()
      ..addOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 2 * outerRadius,
          height: 2 * radius,
        ),
      );
    final offset = center - origin;
    final transform = Matrix4.translationValues(offset.dx, offset.dy, 0)
      ..rotateZ(_axis.direction);
    return oval.transform(transform.storage);
  }

  /// Grow the diagram's circular symbol into its projected silhouette.
  OrreryDisc fromDiagram(Offset start, double startRadius, double t) =>
      OrreryDisc._(
        Offset.lerp(start, center, t)!,
        lerpDouble(startRadius, radius, t)!,
        _axis,
        lerpDouble(1, _stretch, t)!,
      );

  /// Use the same transform for the glyph, its outline and pointer picking.
  void transform(Canvas canvas) {
    canvas.translate(center.dx, center.dy);
    _scaleAxis(canvas, _stretch);
  }

  /// Return to viewport coordinates while keeping the planet's clip.
  void untransform(Canvas canvas) {
    _scaleAxis(canvas, 1 / _stretch);
    canvas.translate(-center.dx, -center.dy);
  }

  void _scaleAxis(Canvas canvas, double scale) {
    if (_stretch == 1) return;
    final angle = _axis.direction;
    canvas.rotate(angle);
    canvas.scale(scale, 1);
    canvas.rotate(-angle);
  }

  double distanceTo(Offset point) => localPoint(point).distance;

  /// Invert the sphere sampling in body.frag, including the perspective
  /// horizon and the off-axis stretch applied to the entire disc. Angles
  /// are in radians, longitude measured eastwards from the rotating meridian.
  ({Offset point, double facing})? surfacePoint(
    SurfaceView view,
    double latitude,
    double longitude,
  ) {
    final delta = longitude - view.longitude;
    final x = math.cos(latitude) * math.sin(delta);
    final y = math.sin(latitude);
    final depth = math.cos(latitude) * math.cos(delta);
    final c = math.cos(view.latitude), s = math.sin(view.latitude);
    final up = y * c - depth * s;
    final towardEye = y * s + depth * c;
    final k = view.perspective;
    if (towardEye <= k) return null;
    final east = Offset.fromDirection(view.roll);
    final normal = east * x + Offset(east.dy, -east.dx) * up;
    final w = 1 - k * towardEye;
    final local = normal * (radius * math.sqrt(1 - k * k) / w);
    return (point: center + projectOffset(local), facing: (towardEye - k) / w);
  }

  /// Stretch a displacement along the apparent major axis, as in [transform].
  Offset projectOffset(Offset local) {
    final along = local.dx * _axis.dx + local.dy * _axis.dy;
    return local + _axis * (along * (_stretch - 1));
  }

  Offset localPoint(Offset point) {
    final delta = point - center;
    final along = delta.dx * _axis.dx + delta.dy * _axis.dy;
    return delta + _axis * (along / _stretch - along);
  }
}

/// Shared by the apparent spin axis and the day/night boundary.
({OrbitPoint right, OrbitPoint down}) discAxes(
  ViewProjection view,
  OrbitPoint towardEye,
) {
  final m = view.matrix;
  // Rotate the camera's right and down vectors to face the planet. This
  // also gives the correct phase away from the centre of the viewport.
  final forward = (x: m[3], y: m[7], z: m[11]);
  final bisector = towardEye - forward;
  OrbitPoint tangent(OrbitPoint axis) =>
      axis - bisector * (axis.dot(towardEye) / bisector.dot(towardEye));
  final right =
      tangent((x: m[0], y: m[4], z: m[8])) *
      (view.size.aspectRatio / view.focalLength);
  final down = tangent((x: m[1], y: m[5], z: m[9])) * (-1 / view.focalLength);
  return (right: right, down: down);
}
