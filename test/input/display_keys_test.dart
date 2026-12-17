import 'dart:typed_data' show Uint8List;

import 'package:edna/input/display_keys.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('the picture is turned a quarter clockwise', () {
    const side = 16;
    final pixels = Uint8List(side * side * 4);
    // Red in the top left quarter, black elsewhere.
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final red = x < side / 2 && y < side / 2;
        pixels.setRange((y * side + x) * 4, (y * side + x) * 4 + 4, [
          red ? 255 : 0,
          0,
          0,
          255,
        ]);
      }
    }
    final picture = img.decodeJpg(encodeDisplayKey(pixels, side))!;
    expect((picture.width, picture.height), (side, side));
    // Now in the top right quarter.
    expect(picture.getPixel(side - 4, 3).r, greaterThan(150));
    expect(picture.getPixel(3, 3).r, lessThan(100));
    expect(picture.getPixel(side - 4, side - 4).r, lessThan(100));
  });

  test('states come from the status file; none while the game is off', () {
    final status = Status.fromJson({
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      // Landing gear down, flight assist off.
      'Flags': 4 | 32,
    });
    expect(DisplayKeyFunction.landingGear.stateIn(status), isTrue);
    expect(DisplayKeyFunction.flightAssist.stateIn(status), isFalse);
    expect(DisplayKeyFunction.cargoScoop.stateIn(status), isFalse);
    final old = Status.fromJson({
      'timestamp': DateTime.now()
          .subtract(const Duration(hours: 1))
          .toUtc()
          .toIso8601String(),
      'Flags': 4,
    });
    expect(DisplayKeyFunction.landingGear.stateIn(old), isNull);
    expect(DisplayKeyFunction.landingGear.stateText(null), '—');
  });

  testWidgets('paints a picture for the keyboard', (tester) async {
    final jpeg = await tester.runAsync(
      () => renderDisplayKey(
        const DisplayKeyFace(
          DisplayKeyFunction.landingGear,
          true,
          0xFFFF8000,
          0xFFFF0000,
        ),
      ),
    );
    final picture = img.decodeJpg(jpeg!)!;
    expect((picture.width, picture.height), (displayKeySize, displayKeySize));
  });
}
