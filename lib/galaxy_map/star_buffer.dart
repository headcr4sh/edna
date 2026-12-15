import 'dart:typed_data';

import 'package:edna/galaxy_map/galaxy_model.dart';

/// XYZ, arrival time, RGB and relative size, shared by both GPU backends.
const starStride = 8;
const starStrideBytes = starStride * Float32List.bytesPerElement;

/// Spectral colours and size factors from edmap. The fourth channel is a
/// visual weight for the stellar class.
(double, double, double, double) starColor(final String? starClass) {
  final name = starClass?.trim().toUpperCase() ?? '';
  if (name.startsWith('T TAURI')) return (1, 0.55, 0.33, 0.89);
  if (name.startsWith('WHITE DWARF')) return (0.75, 0.83, 1, 0.94);
  final family = name.split(RegExp('[ _]')).first;
  return switch (family) {
    'O' => (0.48, 0.64, 1, 1.38),
    'B' => (0.51, 0.66, 1, 1.26),
    'A' => (0.66, 0.61, 1, 1.14),
    'F' => (0.9, 0.93, 1, 1.08),
    'G' => (1, 0.93, 0.62, 1),
    'K' => (1, 0.64, 0.37, 0.94),
    'M' => (1, 0.4, 0.26, 0.83),
    'L' => (0.99, 0.24, 0.3, 0.72),
    'T' => (0.91, 0.22, 0.33, 0.64),
    'Y' => (0.81, 0.17, 0.36, 0.59),
    'TTS' => (1, 0.55, 0.33, 0.89),
    'AEBE' || 'HERBIG' => (0.62, 0.71, 1.0, 1.18),
    'S' || 'MS' => (1, 0.53, 0.32, 1.03),
    'N' || 'NEUTRON' => (0.52, 0.81, 1, 1.13),
    'H' ||
    'BLACK' ||
    'SUPERMASSIVE' ||
    'SUPERMASSIVEBLACKHOLE' => (0.66, 0.56, 1, 0.81),
    _ when family.startsWith('D') => (0.75, 0.83, 1, 0.94),
    _ when family.startsWith('W') => (0.57, 0.67, 1, 1.35),
    _ when family.startsWith('C') => (1, 0.4, 0.28, 1.14),
    _ => (0.76, 0.8, 0.88, 0.87),
  };
}

/// One tightly packed star per database row. The slider values are uniforms,
/// so changing them leaves the cached cell buffers intact.
Float32List packStars(
  final List<GalaxySystem> stars, {
  final double arrival = -1,
  final Set<String?>? previous,
}) {
  final colors = <String?, (double, double, double, double)>{};
  final data = Float32List(stars.length * starStride);
  var offset = 0;
  for (final star in stars) {
    final type = star.starClass;
    final (r, g, b, size) = colors[type] ??= starColor(type);
    data[offset++] = star.x;
    data[offset++] = star.y;
    data[offset++] = star.z;
    data[offset++] = previous?.contains(star.addressKey) == true ? -1 : arrival;
    data[offset++] = r;
    data[offset++] = g;
    data[offset++] = b;
    data[offset++] = size;
  }
  return data;
}
