import 'dart:convert';
import 'dart:math' as math;

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

// Ben Peddell's hand-mapped EliteDangerousRegionMap. The first row is at
// minimum Z. The data describes positions, independent of system addresses.
const _minX = -49985.0;
const _minZ = -24105.0;
const _planeY = 0.0;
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

  static Future<GalaxyRegions> load() async {
    final json = await rootBundle.loadString(
      'assets/galaxy/regions/RegionMapData.json',
    );
    return compute(_decode, json);
  }

  static GalaxyRegions _decode(final String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    final names = data['regions'] as List<Object?>;
    final rows = <List<_Run>>[];
    final lines = <double>[];
    final area = List<int>.filled(names.length, 0);
    final sumX = Float64List(names.length);
    final sumZ = Float64List(names.length);

    // The grid shader uses 0 and 1 for minor and major grid lines, and 2
    // for the region boundaries, which are already in light years.
    void vertex(final int x, final int z) {
      lines.add(_minX + x * _step);
      lines.add(_planeY);
      lines.add(_minZ + z * _step);
      lines.add(2);
    }

    // Trace each shared edge just once, directly from the run-length data.
    // Comparing adjacent rows avoids expanding the 2048 x 2048 raster.
    for (final encoded in data['regionmap'] as List<Object?>) {
      final z = rows.length;
      final previous = rows.lastOrNull;
      final row = <_Run>[];
      var x = 0, above = 0;
      for (final run in encoded as List<Object?>) {
        final values = run as List<Object?>;
        final width = values[0] as int, id = values[1] as int;
        final end = x + width;
        row.add((end: end, id: id));
        area[id] += width;
        sumX[id] += width * (x + width / 2);
        sumZ[id] += width * (z + 0.5);
        if (x > 0) {
          vertex(x, z);
          vertex(x, z + 1);
        }
        while (previous != null && x < end) {
          final other = previous[above];
          final right = math.min(end, other.end);
          if (other.id != id) {
            vertex(x, z);
            vertex(right, z);
          }
          x = right;
          if (x == other.end) above++;
        }
        x = end;
      }
      rows.add(row);
    }
    // Region zero is outside the mapped area. Every other region's area
    // centroid falls inside its footprint in this dataset.
    return GalaxyRegions._(rows, [
      null,
      for (var i = 1; i < names.length; i++)
        (
          name: names[i] as String,
          x: _minX + _step * sumX[i] / area[i],
          z: _minZ + _step * sumZ[i] / area[i],
        ),
    ], Float32List.fromList(lines));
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
    final radius = GalaxyGrid(view).radius * 0.9;
    final occupied = [...controls];
    final color = const Color(0xfff3dfb6).withValues(alpha: opacity);
    final outline = const Color(0xff14151a).withValues(alpha: opacity);
    for (final label in _labels.nonNulls) {
      final dx = label.x - view.focus.x, dz = label.z - view.focus.z;
      if (dx * dx + dz * dz > radius * radius) continue;
      final anchor = (x: label.x, y: _planeY, z: label.z);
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
