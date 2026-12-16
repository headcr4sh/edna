import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// Per-edge limit for EDNA's texture assets and generated sprites.
/// Render targets use the physical size of their viewport instead.
const maxTextureSize = 2048;

ui.TargetImageSize textureSize(int width, int height) {
  final scale = math.min(1.0, maxTextureSize / math.max(width, height));
  return ui.TargetImageSize(
    width: math.max(1, (width * scale).round()),
    height: math.max(1, (height * scale).round()),
  );
}

/// Limit the decoded pixels before building a texture or extracting its parts.
Future<ui.Image> loadTextureAsset(String asset) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await rootBundle.loadBuffer(asset),
    getTargetSize: textureSize,
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
