import 'dart:io' show zlib;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/ascii_view.dart' show asciiArt, decodePng;
import '../../tool/boxes.dart' show draw;
import '../../tool/src/generate.dart';
import '../../tool/update_fdevids.dart' show spaced;

void main() {
  test('CSV: quoted fields, quotes in them, line endings', () {
    expect(parseCsv('a,b\r\n"x, y","say ""hi"""\n1,\n'), [
      ['a', 'b'],
      ['x, y', 'say "hi"'],
      ['1', ''],
    ]);
  });

  test('Dart strings escape quotes, backslashes and dollars', () {
    expect(
      dartString(r"Tod 'The Blaster' $5 \ "),
      r"'Tod \'The Blaster\' \$5 \\ '",
    );
  });

  test('sorting keeps the order of equal elements', () {
    final sorted = sortedStable([
      ('b', 1),
      ('a', 2),
      ('b', 0),
      ('a', 1),
    ], (x, y) => x.$1.compareTo(y.$1));
    expect(sorted, [('a', 2), ('a', 1), ('b', 1), ('b', 0)]);
    expect(compareTuples([1, 'b'], [1, 'a']), greaterThan(0));
  });

  test('numbers as the Python generators wrote them', () {
    // repr() of Python 3 for the same values.
    expect(pythonRepr(0.39), '0.39');
    expect(pythonRepr(1e-05), '1e-05');
    expect(pythonRepr(1.5e-05), '1.5e-05');
    expect(pythonRepr(0.0001), '0.0001');
    expect(pythonRepr(1e16), '1e+16');
    expect(pythonRepr(123456789012345.6), '123456789012345.6');
    expect(pythonRepr(2.0), '2.0');
    expect(pythonRepr(-0.25), '-0.25');
    expect(pythonRepr(0.1 + 0.2), '0.30000000000000004');
    expect(pythonRound6(2.0000004), '2.0');
    expect(pythonRound6(0.1234565), '0.123456');
    expect(pythonRound6(3), '3.0');
    expect(pythonStr(3), '3');
  });

  test('rank names get their spaces', () {
    expect(spaced('MostlyHarmless'), 'Mostly Harmless');
    expect(spaced(' Elite V '), 'Elite V');
  });

  test('boxes: marks what is beyond the screen', () {
    final out = draw([('Row', -4, 600, 100, 60.25, 'low')], (360, 640), 20);
    expect(out, contains('h=  60.2  low  <<< beyond left edge'));
    expect(out, contains('<<< below bottom edge'));
  });

  test('a PNG as ASCII: dark left, bright right', () {
    // 4 x 2 pixels, RGB, each line filtered with "Sub".
    final raw = <int>[
      for (var y = 0; y < 2; y++) ...[
        1,
        0,
        0,
        0,
        0,
        0,
        0,
        255,
        255,
        255,
        0,
        0,
        0,
      ],
    ];
    Uint8List chunk(String type, List<int> data) {
      final length = ByteData(4)..setUint32(0, data.length);
      return Uint8List.fromList([
        ...length.buffer.asUint8List(),
        ...type.codeUnits,
        ...data,
        0, 0, 0, 0, // CRC: not checked.
      ]);
    }

    final header = ByteData(13)
      ..setUint32(0, 4)
      ..setUint32(4, 2)
      ..setUint8(8, 8)
      ..setUint8(9, 2);
    final png = Uint8List.fromList([
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      ...chunk('IHDR', header.buffer.asUint8List()),
      ...chunk('IDAT', zlib.encode(raw)),
      ...chunk('IEND', []),
    ]);
    final image = decodePng(png);
    expect([image.width, image.height], [4, 2]);
    expect(image.pixels, [0, 0, 255, 255, 0, 0, 255, 255]);
    expect(asciiArt(image, 0, 2, 4), '  @@\n');
  });
}
