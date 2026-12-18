import 'dart:typed_data' show Uint8List;

import 'package:edna/input/display_keys.dart';
import 'package:edna/input/input_bindings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('each ship action has its own icon and game binding', () {
    final actions = DisplayKeyFunction.values.where(
      (f) => f != DisplayKeyFunction.none,
    );
    expect(actions.map((f) => f.icon ?? f.drawing!).toSet(), hasLength(19));
    expect(actions.map((f) => f.bindingName!).toSet(), hasLength(19));
  });

  testWidgets('custom symbols reach the display in the mounted orientation', (
    tester,
  ) async {
    Future<img.Image> key(DisplayKeyFunction action) async {
      final jpeg = await tester.runAsync(() => renderDisplayKey(action));
      return img.copyRotate(img.decodeJpg(jpeg!)!, angle: -90);
    }

    final lights = await key(DisplayKeyFunction.shipLights);
    // Sample the five beams and the four gaps between them.
    for (var i = 0; i < 9; i++) {
      final red = lights.getPixel(32, 32 + i * 7).r;
      expect(red, i.isEven ? greaterThan(200) : lessThan(100));
    }
    expect(lights.getPixel(76, 60).r, lessThan(100));
    final galaxy = await key(DisplayKeyFunction.galaxyMap);
    expect(galaxy.getPixel(60, 60).r, greaterThan(200));
    final orbit = await key(DisplayKeyFunction.orbitLines);
    expect(orbit.getPixel(60, 60).r, greaterThan(200));
    expect(orbit.getPixel(82, 38).r, greaterThan(200));
    expect(orbit.getPixel(60, 38).r, lessThan(100));
  });

  test('all 26 letters use the Dark Mount Setup USB keyboard usages', () {
    for (var index = 0; index < 26; index++) {
      final letter = String.fromCharCode(65 + index);
      final preset = InputPreset.parse(
        '<Root><NightVisionToggle><Primary Device="Keyboard" Key="Key_$letter"/></NightVisionToggle></Root>',
      );
      expect(DisplayKeyFunction.nightVision.assignment(preset), (
        label: letter,
        shortcut: (usage: 4 + index, modifiers: 0),
      ), reason: letter);
    }
  });

  test('all eight modifiers have distinct bits and can be combined', () {
    const names = [
      'LeftControl',
      'LeftShift',
      'LeftAlt',
      'LeftWin',
      'RightControl',
      'RightShift',
      'RightAlt',
      'RightWindows',
    ];
    for (final mask in [1, 2, 4, 8, 16, 32, 64, 128, 0x03, 0x46, 0x90]) {
      final modifiers = [
        for (final (bit, name) in names.indexed)
          if (mask & (1 << bit) != 0)
            '<Modifier Device="{Keyboard}" Key="Key_$name"/>',
      ].join();
      final preset = InputPreset.parse(
        '<Root><Supercruise><Primary Device="Keyboard" Key="Key_J">'
        '$modifiers</Primary></Supercruise></Root>',
      );
      expect(DisplayKeyFunction.supercruise.assignment(preset).shortcut, (
        usage: 13,
        modifiers: mask,
      ), reason: modifiers);
    }
  });

  test('unsupported modifiers never produce a partial shortcut', () {
    for (final (device, key) in [
      ('Mouse', 'Mouse_1'),
      ('SaitekX52Pro', 'Joy_3'),
      ('Keyboard', 'Key_R'),
      ('Keyboard', 'Key_Unsupported'),
    ]) {
      final preset = InputPreset.parse('''
        <Root>
          <Supercruise>
            <Primary Device="Keyboard" Key="Key_J">
              <Modifier Device="Keyboard" Key="Key_LeftShift" />
              <Modifier Device="$device" Key="$key" />
            </Primary>
          </Supercruise>
          <NightVisionToggle>
            <Primary Device="Keyboard" Key="Key_J">
              <Modifier Device="$device" Key="$key" />
            </Primary>
            <Secondary Device="Keyboard" Key="Key_N"/>
          </NightVisionToggle>
        </Root>
      ''');
      expect(
        DisplayKeyFunction.supercruise.assignment(preset).shortcut,
        isNull,
      );
      expect(DisplayKeyFunction.nightVision.assignment(preset).shortcut, (
        usage: 17,
        modifiers: 0,
      ));
    }
  });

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

  testWidgets('the display shows a fixed orange frame or a blank key', (
    tester,
  ) async {
    final jpeg = await tester.runAsync(
      () => renderDisplayKey(DisplayKeyFunction.landingGear),
    );
    final picture = img.decodeJpg(jpeg!)!;
    expect((picture.width, picture.height), (displayKeySize, displayKeySize));
    for (final (x, y) in [(5, 60), (60, 5), (115, 60), (60, 115)]) {
      final colour = picture.getPixel(x, y);
      expect(colour.r, greaterThan(230));
      expect(colour.g, inInclusiveRange(90, 135));
      expect(colour.b, lessThan(25));
    }
    final blank = await tester.runAsync(
      () => renderDisplayKey(DisplayKeyFunction.none),
    );
    expect(img.decodeJpg(blank!)!.every((p) => p.luminance == 0), isTrue);
  });
}
