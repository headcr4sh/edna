import 'dart:typed_data';

import 'package:edna/galaxy_map/galaxy_model.dart';

/// XYZ, time of arrival and RGB, shared by both GPU backends.
const starStride = 7;

/// Spectral colours from edmap. The journal and EDSM use different spellings.
(double, double, double) starColor(final String? starClass) {
  final name = starClass?.trim().toUpperCase() ?? '';
  if (name.startsWith('T TAURI')) return (1, 0.55, 0.33);
  if (name.startsWith('WHITE DWARF')) return (0.75, 0.83, 1);
  final family = name.split(RegExp('[ _]')).first;
  return switch (family) {
    'O' => (0.48, 0.64, 1),
    'B' => (0.51, 0.66, 1),
    'A' => (0.66, 0.61, 1),
    'F' => (0.9, 0.93, 1),
    'G' => (1, 0.93, 0.62),
    'K' => (1, 0.64, 0.37),
    'M' => (1, 0.4, 0.26),
    'L' => (0.99, 0.24, 0.3),
    'T' => (0.91, 0.22, 0.33),
    'Y' => (0.81, 0.17, 0.36),
    'TTS' => (1, 0.55, 0.33),
    'AEBE' || 'HERBIG' => (0.62, 0.71, 1.0),
    'S' || 'MS' => (1, 0.53, 0.32),
    'N' || 'NEUTRON' => (0.52, 0.81, 1),
    'H' ||
    'BLACK' ||
    'SUPERMASSIVE' ||
    'SUPERMASSIVEBLACKHOLE' => (0.66, 0.56, 1),
    _ when family.startsWith('D') => (0.75, 0.83, 1),
    _ when family.startsWith('W') => (0.57, 0.67, 1),
    _ when family.startsWith('C') => (1, 0.4, 0.28),
    _ => (0.76, 0.8, 0.88),
  };
}

/// One tightly packed position, arrival time and RGB triple per database row.
Float32List packStars(
  final List<GalaxySystem> stars, {
  final double arrival = -1,
  final Set<String?>? previous,
}) {
  final colors = <String?, (double, double, double)>{};
  final data = Float32List(stars.length * starStride);
  var offset = 0;
  for (final star in stars) {
    final (r, g, b) = colors[star.starClass] ??= starColor(star.starClass);
    data[offset++] = star.x;
    data[offset++] = star.y;
    data[offset++] = star.z;
    data[offset++] = previous?.contains(star.addressKey) == true ? -1 : arrival;
    data[offset++] = r;
    data[offset++] = g;
    data[offset++] = b;
  }
  return data;
}
