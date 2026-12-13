import 'dart:typed_data';

import 'package:flutter/services.dart';

/// XYZ, RGB and diameter, in the order used by edmap's overview renderer.
const overviewStride = 7;

final class GalaxyOverview {
  const GalaxyOverview(this.clouds, this.stars);

  final Float32List clouds;
  final Float32List stars;

  static Future<GalaxyOverview> load() async {
    final data = await rootBundle.load('assets/galaxy/overview/occupied.bin');
    const cloudFloats = 28000 * overviewStride;
    const starFloats = 155000 * overviewStride;
    if (data.lengthInBytes != (cloudFloats + starFloats) * 4) {
      throw const FormatException('Invalid galaxy overview asset');
    }
    return GalaxyOverview(
      data.buffer.asFloat32List(data.offsetInBytes, cloudFloats),
      data.buffer.asFloat32List(
        data.offsetInBytes + cloudFloats * 4,
        starFloats,
      ),
    );
  }
}
