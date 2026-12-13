import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:flutter/services.dart';

/// Order in tool/nebula_atlas.py. Tile 15 is reserved for periodic detail.
enum _Field {
  emission,
  dark,
  bipolar,
  planetary,
  ring,
  veil,
  reflection,
  remnant,
  orion,
  horsehead,
  loop,
  rosette,
  pillars,
  flame,
  california,
}

/// The texture is shared across visits to the map. Only the volume layer
/// requests it. No network access or texture generation during navigation.
final class NebulaAtlas {
  NebulaAtlas._(this.width, this.height, this.pixels, this._profiles);

  final int width;
  final int height;
  final Uint8List pixels;
  final Map<String, dynamic> _profiles;
  static const _path = 'assets/galaxy/nebulae';
  static Future<NebulaAtlas>? _loaded;

  static Future<NebulaAtlas> load() => _loaded ??= _read();

  static Future<NebulaAtlas> _read() async {
    try {
      final profiles = await rootBundle.loadString('$_path/profiles.json');
      final bytes = await rootBundle.load('$_path/fields.png');
      final codec = await ui.instantiateImageCodec(
        Uint8List.sublistView(bytes),
      );
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return NebulaAtlas._(
            image.width,
            image.height,
            Uint8List.sublistView(data!),
            jsonDecode(profiles) as Map<String, dynamic>,
          );
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      _loaded = null;
      rethrow;
    }
  }

  /// Positions always come from the live system catalogue, even for the
  /// well-known objects. The profiles contain illustrative parameters only.
  Nebula? resolve(GalaxySystem star, String title) {
    final address = star.addressKey!;
    final row = _profiles[address] as List<dynamic>?;
    if (row == null) return null;
    final field = _Field.values.byName(row[0] as String);
    final diameter =
        (row[3] as num?)?.toDouble() ??
        switch (field) {
          _Field.bipolar ||
          _Field.planetary ||
          _Field.ring ||
          _Field.remnant => 6.0,
          _ => 80.0,
        };
    List<double> rgb(String hex) => [
      for (var i = 1; i < 7; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16) / 255,
    ];
    // Use only the last digits so rotation is identical on JS and native.
    final phase =
        int.parse(address.substring(math.max(0, address.length - 6))) / 1e6;
    return Nebula._(
      star,
      title,
      diameter / 2,
      field,
      rgb(row[1] as String),
      rgb(row[2] as String),
      phase,
      row.length > 4 ? (row[4] as num).toDouble() : phase * 2 * math.pi,
    );
  }
}

/// One gas volume in light years. The initial view faces it from Sol.
final class Nebula {
  Nebula._(
    this.star,
    this.title,
    this.radius,
    this._field,
    this._outer,
    this._inner,
    this._phase,
    this._roll,
  );

  final GalaxySystem star;
  final String title;
  GalaxyPoint get center => star.position;
  final double radius;
  final _Field _field;
  final List<double> _outer;
  final List<double> _inner;
  final double _phase;
  final double _roll;
  late final double azimuth = math.atan2(-center.x, center.z);
  late final double elevation = math.atan2(
    -center.y,
    math.sqrt(center.x * center.x + center.z * center.z),
  );

  /// Submit only the screen rectangle spanned by the sphere's tangents.
  /// A sphere crossing the eye plane may cover the entire screen.
  Float32List? project(
    ViewProjection view,
    double depth,
    double dpr, {
    required bool moving,
  }) {
    if (depth <= -radius) return null;
    final diameter =
        view.size.height *
        view.focalLength *
        radius *
        dpr /
        math.max(radius, depth);
    if (diameter <= 2) return null;
    final eye = view.frustum.eye;
    final x = (eye.x - center.x) / radius,
        y = (eye.y - center.y) / radius,
        z = (eye.z - center.z) / radius;
    final m = view.matrix;
    final d = depth / radius;
    (double, double) bounds(int row, double focal) {
      final a = -(m[row] * x + m[row + 4] * y + m[row + 8] * z) / focal;
      if (d <= 1) {
        final limit = math.sqrt(focal * focal + 1);
        if (a.abs() * focal > d + limit) return (1, -1);
        return (-1, 1);
      }
      final scale = focal / (d * d - 1);
      final half = math.sqrt(a * a + d * d - 1);
      return (
        math.max(-1.0, (a * d - half) * scale),
        math.min(1.0, (a * d + half) * scale),
      );
    }

    final (left, right) = bounds(0, view.focalLength / view.size.aspectRatio);
    if (left >= right) return null;
    final (bottom, top) = bounds(1, view.focalLength);
    if (bottom >= top) return null;
    return Float32List.fromList([
      ...m,
      left,
      bottom,
      right,
      top,
      x,
      y,
      z,
      diameter,
      ..._outer,
      _field.index.toDouble(),
      ..._inner,
      _phase,
      azimuth,
      elevation,
      _roll,
      moving ? 20 : 64,
    ]);
  }
}
