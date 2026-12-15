import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:edna/galaxy_map/catalogue_gzip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('resume at a bit boundary with a split trailer and check the CRC', () {
    final random = Random(31);
    final data = Uint8List.fromList(
      List.generate(350000, (_) => random.nextInt(8)),
    );
    final compressed = Uint8List.fromList(gzip.encode(data));
    final reader = CatalogueGzip(null);
    final prefix = BytesBuilder();
    late final GzipPoint point;
    try {
      for (final chunk in reader.decode(compressed)) {
        prefix.add(chunk);
        if (reader.atBoundary) {
          final current = reader.checkpoint();
          if (current.bits > 0) {
            point = current;
            break;
          }
        }
      }
    } finally {
      reader.close();
    }

    Uint8List remaining(Uint8List bytes) {
      final next = CatalogueGzip(point);
      final output = BytesBuilder();
      try {
        final trailer = compressed.length - 8;
        for (final chunk in next.decode(
          Uint8List.sublistView(bytes, point.offset, trailer),
        )) {
          output.add(chunk);
        }
        for (var i = trailer; i < bytes.length; i++) {
          for (final chunk in next.decode(
            Uint8List.sublistView(bytes, i, i + 1),
          )) {
            output.add(chunk);
          }
        }
        next.finish();
        return output.takeBytes();
      } finally {
        next.close();
      }
    }

    expect(point.window.length, 32768);
    expect(prefix.length, point.length);
    prefix.add(remaining(compressed));
    expect(prefix.takeBytes(), data);
    expect(
      () => remaining(
        Uint8List.sublistView(compressed, 0, compressed.length - 1),
      ),
      throwsFormatException,
    );
    compressed[compressed.length - 8] ^= 1;
    expect(() => remaining(compressed), throwsFormatException);
  });
}
