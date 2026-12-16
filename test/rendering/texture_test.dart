import 'package:edna/rendering/texture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('texture assets fit within 2K without upscaling or stretching', () {
    for (final (width, height, expectedWidth, expectedHeight) in const [
      (192, 192, 192, 192),
      (2048, 2048, 2048, 2048),
      (8192, 4096, 2048, 1024),
      (2160, 3840, 1152, 2048),
      (1, 100000, 1, 2048),
    ]) {
      final size = textureSize(width, height);
      expect((size.width, size.height), (expectedWidth, expectedHeight));
    }
  });
}
