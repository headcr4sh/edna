// Draws a box diagram from the layout dump written by
// `test/ui/layout_report_test.dart`:
//
//     dart run tool/boxes.dart DUMPFILE [maxrows]

import 'dart:io';

import 'src/generate.dart' show fail;

typedef Box = (
  String kind,
  double x,
  double y,
  double w,
  double h,
  String label,
);

void main(final List<String> args) {
  if (args.isEmpty) fail('dart run tool/boxes.dart DUMPFILE [maxrows]');
  final maxRows = args.length > 1 ? int.parse(args[1]) : 78;
  var surface = (360.0, 640.0);
  final boxes = <Box>[];
  for (final line in File(args[0]).readAsLinesSync()) {
    if (line.startsWith('#surface ')) {
      final v = line.split(RegExp(r'\s+'));
      surface = (double.parse(v[1]), double.parse(v[2]));
    } else if (!line.startsWith('#')) {
      final p = line.split('\t');
      if (p.length < 6) continue;
      boxes.add((
        p[0],
        double.parse(p[1]),
        double.parse(p[2]),
        double.parse(p[3]),
        double.parse(p[4]),
        p[5],
      ));
    }
  }
  stdout.write(draw(boxes, surface, maxRows));
}

/// The diagram of [boxes] on a screen of [surface], and its legend.
String draw(
  final List<Box> boxes,
  final (double, double) surface,
  final int maxRows,
) {
  final (width, height) = surface;
  const cols = 150;
  final rows = maxRows;
  final sx = cols / width, sy = rows / height;
  final grid = List.generate(rows, (_) => List.filled(cols, ' '));
  void put(final int c, final int r, final String ch) {
    if (c >= 0 && c < cols && r >= 0 && r < rows) grid[r][c] = ch;
  }

  final out = StringBuffer()
    ..writeln(
      '# surface ${_g(width)}x${_g(height)}, 1 char = '
      '${(width / cols).toStringAsFixed(1)}x'
      '${(height / rows).toStringAsFixed(1)}px',
    );
  final marks = <String>[];
  for (final (i, (kind, x, y, w, h, label)) in boxes.indexed) {
    final c0 = (x * sx).truncate(), c1 = ((x + w) * sx).truncate();
    final r0 = (y * sy).truncate(), r1 = ((y + h) * sy).truncate();
    final ch = String.fromCharCode('A'.codeUnitAt(0) + i % 26);
    for (var c = c0; c < (c1 + 1 < cols ? c1 + 1 : cols); c++) {
      put(c, r0, '-');
      put(c, r1, '-');
    }
    for (var r = r0; r < (r1 + 1 < rows ? r1 + 1 : rows); r++) {
      put(c0, r, '|');
      put(c1, r, '|');
    }
    put(c0, r0, ch);
    var flag = '';
    if (x + w > width + 0.5) flag = '  <<< beyond right edge';
    if (x < -0.5) flag = '  <<< beyond left edge';
    if (y + h > height + 0.5) flag += '  <<< below bottom edge';
    String f(final double v, final int pad) => _fixed1(v).padLeft(pad);
    marks.add(
      '$ch  ${kind.padRight(22)} x=${f(x, 7)} y=${f(y, 7)} w=${f(w, 7)} '
      'h=${f(h, 6)}  $label$flag',
    );
  }
  for (final r in grid) {
    out.writeln(r.join().trimRight());
  }
  out
    ..writeln('\n# legend: letter, kind, x, y, width, height, label')
    ..writeAll(marks.map((m) => '$m\n'));
  return out.toString();
}

/// [v] with one decimal, an exact tie rounded to even as Python does:
/// 60.25 as `60.2`.
String _fixed1(final double v) {
  // The exact decimal digits of v: a tie is ...x5 and nothing after it.
  final exact = v.abs().toStringAsFixed(20);
  final fraction = exact.substring(exact.indexOf('.') + 1);
  if (fraction[1] == '5' && fraction.substring(2).replaceAll('0', '').isEmpty) {
    final up = int.parse(fraction[0]).isOdd;
    final rounded = up ? v.toStringAsFixed(1) : _truncate1(v);
    return rounded;
  }
  return v.toStringAsFixed(1);
}

/// [v] cut after one decimal.
String _truncate1(final double v) {
  final s = v.toStringAsFixed(2);
  return s.substring(0, s.length - 1);
}

/// 360 as `360`, 360.5 as `360.5`: as the dump has it.
String _g(final double v) =>
    v == v.truncateToDouble() ? '${v.truncate()}' : '$v';
