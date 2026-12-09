// Shows a coarse ASCII rendering of a screenshot region, so that layout
// problems can be read from a terminal:
//
//     dart run tool/ascii_view.dart IMAGE.png [y0 y1] [cols]
//
// Reads PNG files as Flutter writes them (8 bits per channel, not
// interlaced), without a package: zlib comes with dart:io.

import 'dart:io';
import 'dart:typed_data';

import 'src/generate.dart' show fail;

void main(final List<String> args) {
  if (args.isEmpty) {
    fail('dart run tool/ascii_view.dart IMAGE.png [y0 y1] [cols]');
  }
  final image = decodePng(File(args[0]).readAsBytesSync());
  final y0 = args.length > 1 ? int.parse(args[1]) : 0;
  final y1 = args.length > 2 ? int.parse(args[2]) : image.height;
  final cols = args.length > 3 ? int.parse(args[3]) : 150;
  stdout.writeln(
    '# ${args[0]} rows $y0-$y1 of ${image.height}, $cols cols, each char = '
    '${(image.width / cols).toStringAsFixed(1)}px',
  );
  stdout.write(
    asciiArt(image, y0, y1 < image.height ? y1 : image.height, cols),
  );
}

/// A grey image: one byte of luminance per pixel.
final class GreyImage {
  const GreyImage(this.width, this.height, this.pixels);
  final int width;
  final int height;
  final Uint8List pixels;

  int at(final int x, final int y) => pixels[y * width + x];
}

/// Rows [y0] to [y1] of [image] in [cols] characters per line, darkest ` `
/// to brightest `@`; characters are about twice as high as wide.
String asciiArt(
  final GreyImage image,
  final int y0,
  final int y1,
  final int cols,
) {
  const chars = ' .:-=+*#%@';
  final height = y1 - y0;
  final rows = (height / image.width * cols * 0.45).truncate().clamp(
    1,
    1 << 20,
  );
  final out = StringBuffer();
  for (var r = 0; r < rows; r++) {
    final top = y0 + r * height ~/ rows;
    final bottom = (y0 + (r + 1) * height ~/ rows).clamp(top + 1, y1);
    for (var c = 0; c < cols; c++) {
      final left = c * image.width ~/ cols;
      final right = ((c + 1) * image.width ~/ cols).clamp(
        left + 1,
        image.width,
      );
      var sum = 0;
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          sum += image.at(x, y);
        }
      }
      final mean = sum / ((bottom - top) * (right - left));
      out.write(chars[(mean / 256 * 10).truncate().clamp(0, 9)]);
    }
    out.writeln();
  }
  return out.toString();
}

/// The luminance of a PNG image with 8 bits per channel, not interlaced.
GreyImage decodePng(final Uint8List bytes) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) throw const FormatException('Not a PNG');
  }
  final data = ByteData.sublistView(bytes);
  var width = 0, height = 0, colourType = 0;
  Uint8List? palette;
  final idat = BytesBuilder(copy: false);
  for (var at = 8; at + 8 <= bytes.length;) {
    final length = data.getUint32(at);
    final type = String.fromCharCodes(bytes.sublist(at + 4, at + 8));
    final chunk = Uint8List.sublistView(bytes, at + 8, at + 8 + length);
    switch (type) {
      case 'IHDR':
        final h = ByteData.sublistView(chunk);
        width = h.getUint32(0);
        height = h.getUint32(4);
        colourType = chunk[9];
        if (chunk[8] != 8 || chunk[12] != 0) {
          throw const FormatException('Only 8 bits, not interlaced');
        }
      case 'PLTE':
        palette = Uint8List.fromList(chunk);
      case 'IDAT':
        idat.add(chunk);
    }
    if (type == 'IEND') break;
    at += 12 + length;
  }
  final channels = switch (colourType) {
    0 || 3 => 1,
    4 => 2,
    2 => 3,
    6 => 4,
    _ => throw FormatException('Colour type $colourType'),
  };
  final raw = Uint8List.fromList(zlib.decode(idat.takeBytes()));
  final stride = width * channels;
  final pixels = Uint8List(width * height);
  var previous = Uint8List(stride);
  for (var y = 0; y < height; y++) {
    final filter = raw[y * (stride + 1)];
    final line = Uint8List.sublistView(
      raw,
      y * (stride + 1) + 1,
      (y + 1) * (stride + 1),
    );
    _unfilter(filter, line, previous, channels);
    for (var x = 0; x < width; x++) {
      final p = x * channels;
      final (r, g, b) = switch (colourType) {
        0 || 4 => (line[p], line[p], line[p]),
        3 => (
          palette![line[p] * 3],
          palette[line[p] * 3 + 1],
          palette[line[p] * 3 + 2],
        ),
        _ => (line[p], line[p + 1], line[p + 2]),
      };
      // As PIL's "L": ITU-R 601-2 luma.
      pixels[y * width + x] = (r * 299 + g * 587 + b * 114) ~/ 1000;
    }
    previous = line;
  }
  return GreyImage(width, height, pixels);
}

/// Undoes the PNG filter of [line] in place.
void _unfilter(
  final int filter,
  final Uint8List line,
  final Uint8List above,
  final int bpp,
) {
  for (var i = 0; i < line.length; i++) {
    final a = i >= bpp ? line[i - bpp] : 0;
    final b = above[i];
    final c = i >= bpp ? above[i - bpp] : 0;
    line[i] =
        (line[i] +
            switch (filter) {
              0 => 0,
              1 => a,
              2 => b,
              3 => (a + b) >> 1,
              4 => _paeth(a, b, c),
              _ => throw FormatException('Filter $filter'),
            }) &
        0xFF;
  }
}

int _paeth(final int a, final int b, final int c) {
  final p = a + b - c;
  final pa = (p - a).abs(), pb = (p - b).abs(), pc = (p - c).abs();
  return pa <= pb && pa <= pc ? a : (pb <= pc ? b : c);
}
