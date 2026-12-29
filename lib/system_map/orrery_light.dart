import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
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

  static bool isSun(OrreryNode node) =>
      node.visible &&
      node.body.kind == BodyKind.star &&
      node.body.subType?.toLowerCase().contains('black hole') != true;

  static List<OrbitPoint> stars(Map<OrreryNode, OrbitPoint> positions) => [
    for (final entry in positions.entries)
      if (isSun(entry.key)) entry.value,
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

  // Each missing sun dims the surface by its share. Black preserves 30% of
  // the original colour at full night without brightening dark materials.
  double get _darkness => .7 * fade / sources.length;

  Paint shadowPaint() => Paint()
    ..color = Color.fromRGBO(0, 0, 0, _darkness)
    ..blendMode = sources.length > 1 ? BlendMode.plus : BlendMode.srcOver;

  // At the tangent point the normal has a constant component towards
  // the eye. Project each sun once rather than per pixel of the halo.
  Iterable<OrbitPoint> get limbLights sync* {
    final eye = view.frustum.eye - position;
    final distance = math.sqrt(eye.dot(eye));
    if (!distance.isFinite || distance <= radius) return;
    final towardEye = eye * (1 / distance);
    final (:right, :down) = discAxes(view, towardEye);
    final k = radius / distance;
    final scale = math.sqrt(1 - k * k);
    for (final sun in sources.take(32)) {
      yield (
        x: sun.dot(right) * scale,
        y: sun.dot(down) * scale,
        z: sun.dot(towardEye) * k,
      );
    }
  }

  void paintSurface(Canvas canvas, Offset center, double r) {
    final eye = view.frustum.eye - position;
    final distance = math.sqrt(eye.dot(eye));
    if (!distance.isFinite || distance <= radius) return;
    final towardEye = eye * (1 / distance);
    final ratio = (radius / distance).clamp(0.0, 1.0);
    final shader = terminatorProgram.value?.fragmentShader();
    if (shader == null) return;
    final (:right, :down) = discAxes(view, towardEye);
    shader
      ..setFloat(0, center.dx)
      ..setFloat(1, center.dy)
      ..setFloat(2, r)
      ..setFloat(3, ratio)
      ..setFloat(4, _darkness);
    final disc = BodyGlyph.discPath(center, r);
    final pen = Paint()..shader = shader;
    if (sources.length > 1) {
      // Accumulate each star's share of darkness before compositing once.
      canvas.save();
      canvas.clipRect(Rect.fromCircle(center: center, radius: r));
      canvas.saveLayer(null, Paint());
      pen.blendMode = BlendMode.plus;
    }
    for (final sun in sources) {
      shader
        ..setFloat(5, sun.dot(right))
        ..setFloat(6, sun.dot(down))
        ..setFloat(7, sun.dot(towardEye));
      canvas.drawPath(disc, pen);
    }
    if (sources.length > 1) {
      canvas.restore();
      canvas.restore();
    }
    shader.dispose();
  }
}
