import 'dart:convert';
import 'dart:math' as math;

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

// Ben Peddell's hand-mapped EliteDangerousRegionMap. The first row is at
// minimum Z. The data describes positions, independent of system addresses.
const _minX = -49985.0;
const _minZ = -24105.0;
const _step = 4096 / 83;
const _labelSize = 13.5; // Same 75% of edmap's text size as system names.

typedef _Run = ({int end, int id});
typedef _Label = ({String name, double x, double z});

/// One shared set of projected borders, label anchors and position lookups.
final class GalaxyRegions {
  GalaxyRegions._(this._rows, this._labels, this.vertices);

  final List<List<_Run>> _rows;
  final List<_Label?> _labels;
  final Float32List vertices;

  /// The Codex overlay follows the navigation grid within the galactic disc.
  static double planeY(final ViewProjection view) =>
      view.focus.y.clamp(-3500.0, 3500.0);

  /// Fade by the vertical span at the camera focus, in light years. This
  /// keeps the same framing on different screen sizes and pixel densities.
  static double borderOpacity(final ViewProjection view) {
    // Matched to the junction of Aquila's Halo and Errant Marches.
    const hidden = 7000.0, visible = 14750.0;
    final height = 2 * view.distance / view.focalLength;
    final t = ((height - hidden) / (visible - hidden)).clamp(0.0, 1.0);
    final horizon = (view.elevation.abs() / 0.15).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t) * horizon;
  }

  static Future<GalaxyRegions> load() async {
    const path = 'assets/galaxy/regions';
    final (raster, borders) = await (
      rootBundle
          .loadString('$path/RegionMapData.json')
          .then((source) => compute(_decode, source)),
      rootBundle.load('$path/borders.bin'),
    ).wait;
    // Two X/Z endpoints per line, precomputed by tool/galaxy_regions.py.
    if (borders.lengthInBytes == 0 || borders.lengthInBytes % 16 != 0) {
      throw const FormatException('Invalid Codex region borders');
    }
    final (rows, labels) = raster;
    return GalaxyRegions._(rows, labels, Float32List.sublistView(borders));
  }

  // Region membership and label centroids use the original run-length data.
  static (List<List<_Run>>, List<_Label?>) _decode(final String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    final names = data['regions'] as List<Object?>;
    final rows = <List<_Run>>[];
    final area = List<int>.filled(names.length, 0);
    final sumX = Float64List(names.length);
    final sumZ = Float64List(names.length);

    for (final encoded in data['regionmap'] as List<Object?>) {
      final z = rows.length;
      final row = <_Run>[];
      var x = 0;
      for (final run in encoded as List<Object?>) {
        final values = run as List<Object?>;
        final width = values[0] as int, id = values[1] as int;
        final end = x + width;
        row.add((end: end, id: id));
        area[id] += width;
        sumX[id] += width * (x + width / 2);
        sumZ[id] += width * (z + 0.5);
        x = end;
      }
      rows.add(row);
    }
    // Region zero is outside the mapped area. Every other region's area
    // centroid falls inside its footprint in this dataset.
    return (
      rows,
      [
        null,
        for (var i = 1; i < names.length; i++)
          (
            name: names[i] as String,
            x: _minX + _step * sumX[i] / area[i],
            z: _minZ + _step * sumZ[i] / area[i],
          ),
      ],
    );
  }

  String? regionAt(final GalaxyPoint position) {
    final x = (position.x - _minX) / _step;
    final z = ((position.z - _minZ) / _step).floor();
    if (x < 0 || z < 0 || z >= _rows.length) return null;
    for (final run in _rows[z]) {
      if (x < run.end) return _labels[run.id]?.name;
    }
    return null;
  }

  /// As in edmap, keep the names upright, avoid controls and hide labels at
  /// local scales and at grazing angles. The GPU draws the borders separately.
  void paint(
    final Canvas canvas,
    final ViewProjection view, {
    required TextPainter Function(String, double, Color, bool) layout,
    final List<Rect> controls = const [],
  }) {
    final height = 2 * view.distance / view.focalLength;
    final opacity = math.min(
      (height - 1500) / 4000,
      math.min(1.0, view.elevation.abs() / 0.15),
    );
    if (opacity <= 0) return;
    final y = planeY(view);
    final occupied = [...controls];
    final color = const Color(0xfff3dfb6).withValues(alpha: opacity);
    final outline = const Color(0xff14151a).withValues(alpha: opacity);
    for (final label in _labels.nonNulls) {
      final anchor = (x: label.x, y: y, z: label.z);
      if (view.project(anchor) == null) continue;
      final text = layout(label.name, _labelSize, color, false);
      // When a destination covers the name, try one line above or below
      // on the map plane. Keep the new anchor inside the same region.
      final step =
          (text.height + 8) *
          2 *
          view.depth(anchor) /
          (view.size.height *
              view.focalLength *
              math.sin(view.elevation).abs());
      for (final offset in [0.0, step, -step]) {
        final position = (
          x:
              label.x -
              offset *
                  view.matrix[8] *
                  view.size.aspectRatio /
                  view.focalLength,
          y: anchor.y,
          z:
              label.z +
              offset *
                  view.matrix[0] *
                  view.size.aspectRatio /
                  view.focalLength,
        );
        if (regionAt(position) != label.name) continue;
        final center = view.project(position);
        if (center == null) continue;
        final box = Rect.fromCenter(
          center: center,
          width: text.width,
          height: text.height,
        );
        if (box.left < 0 ||
            box.top < 0 ||
            box.right > view.size.width ||
            box.bottom > view.size.height ||
            occupied.any(box.inflate(4).overlaps)) {
          continue;
        }
        occupied.add(box);
        layout(
          label.name,
          _labelSize,
          outline,
          true,
        ).paint(canvas, box.topLeft);
        text.paint(canvas, box.topLeft);
        break;
      }
    }
  }
}
