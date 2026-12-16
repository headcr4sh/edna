import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/system_body.dart';

/// Directional light for the simulated instant. Each positioned sun has the
/// same weight so that even a distant companion's day side is readable.
final class OrreryLight {
  OrreryLight._(this.sources, this.view, this.position, this.radius, this.fade);

  final List<OrbitPoint> sources;
  final ViewProjection view;
  final OrbitPoint position;
  final double radius;
  final double fade;

  static List<OrbitPoint> stars(Map<OrreryNode, OrbitPoint> positions) => [
    for (final entry in positions.entries)
      if (entry.key.visible &&
          entry.key.body.kind == BodyKind.star &&
          entry.key.body.subType?.toLowerCase().contains('black hole') != true)
        entry.value,
  ];

  static OrreryLight? at(
    SystemBody body,
    OrbitPoint position,
    List<OrbitPoint> stars,
    ViewProjection view,
    double fade,
  ) {
    if (body.kind != BodyKind.planet || stars.isEmpty || fade == 0) return null;
    final sources = <OrbitPoint>[];
    for (final star in stars) {
      final delta = star - position;
      final length = math.sqrt(delta.dot(delta));
      if (length > 0 && length.isFinite) sources.add(delta * (1 / length));
    }
    if (sources.isEmpty) return null;
    return OrreryLight._(
      sources,
      view,
      position,
      body.physicalRadiusKm ?? 0,
      fade,
    );
  }

  // Accumulate the missing fractions of daylight on transparent pixels.
  // Two overlapping half-strength shadows then give one full night side.
  Paint shadowPaint() => Paint()
    ..color = const Color(
      0xFF2C3037,
    ).withValues(alpha: .93 * fade / sources.length)
    ..blendMode = sources.length > 1 ? BlendMode.plus : BlendMode.srcOver;

  void paintSurface(Canvas canvas, Offset center, double r) {
    final eye = view.frustum.eye - position;
    final distance = math.sqrt(eye.dot(eye));
    if (!distance.isFinite || distance <= radius) return;
    final towardEye = eye * (1 / distance);
    final ratio = (radius / distance).clamp(0.0, 1.0);
    final limb = math.sqrt(1 - ratio * ratio);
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
    final pen = shadowPaint();
    final softness = r < 12 ? 0.0 : math.min(7.0, r * .035);
    final accumulate = sources.length > 1 || softness > 0;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.clipPath(BodyGlyph.discPath(Offset.zero, r));
    if (accumulate) {
      // Use the intersection of the viewport and the disc clip. A mask blur
      // would first rasterize the entire projected night side, even off screen.
      canvas.saveLayer(null, Paint());
      pen.blendMode = BlendMode.plus;
    }
    final shade = pen.color;
    for (final sun in sources) {
      final phase = sun.dot(towardEye);
      if (phase >= limb) continue;
      if (phase <= -limb) {
        canvas.drawColor(shade, pen.blendMode);
        continue;
      }
      canvas.save();
      canvas.rotate(math.atan2(sun.dot(down), sun.dot(right)));
      final night = _night(r, phase, ratio, limb);
      if (softness == 0) {
        canvas.drawPath(night, pen);
      } else {
        // Feather the terminator with weighted samples of the same path.
        // Their combined contribution is exactly one sun's share of night.
        canvas.translate(-2 * softness, 0);
        for (final weight in const [.06, .24, .4, .24, .06]) {
          pen.color = shade.withValues(alpha: shade.a * weight);
          canvas.drawPath(night, pen);
          canvas.translate(softness, 0);
        }
      }
      canvas.restore();
    }
    if (accumulate) canvas.restore();
    canvas.restore();
  }

  // The terminator is the great circle perpendicular to the light. Project
  // its visible arc as two rational quadratics. At close zoom the visible
  // surface ends at the tangent to the sphere, short of a full hemisphere.
  static Path _night(double r, double phase, double ratio, double limb) {
    final sine = math.sqrt(1 - phase * phase);
    final half = math.acos((ratio / sine).clamp(0.0, 1.0)) / 2;
    final depth = 1 - ratio * sine;
    final weight = math.cos(half) * math.sqrt(depth) / limb;
    final mid = -phase * limb * r / depth;
    final control = math.tan(half) * limb * r / depth;
    final angle = math.acos((-phase * ratio / (sine * limb)).clamp(-1.0, 1.0));
    final end = Offset.fromDirection(angle, r);
    // Extend the dark limb past the clip so the soft edge is confined to
    // the terminator, without adding a bright rim to the back of the planet.
    return Path()
      ..moveTo(end.dx, -end.dy)
      ..conicTo(mid, -control, mid, 0, weight)
      ..conicTo(mid, control, end.dx, end.dy, weight)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: r * 1.15),
        angle,
        2 * (math.pi - angle),
        false,
      )
      ..close();
  }
}
