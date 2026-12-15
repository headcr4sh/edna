import 'package:edna/galaxy_map/sector_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one-word sectors alternate syllables and preserve the Y index', () {
    expect(sectorName(38, 31, 9), 'Soad');
    expect(sectorName(39, 31, 18), 'Synuefe');
    expect(sectorName(39, 32, 18), 'Wregoe');
    expect(sectorName(39, 32, 39), 'Stuemeae');
    expect(sectorName(38, 31, 69), 'Ceeckia');
  });

  test('two-word sectors use alternate bits for their two parts', () {
    expect(sectorName(31, 31, 34), 'Eol Prou');
    expect(sectorName(39, 32, 33), 'Dryau Aowsy');
    expect(sectorName(43, 31, 13), 'Phroea Hype');
    expect(sectorName(32, 31, 32), 'Eoch Flyuae');
  });

  test('out-of-range indices do not wrap into adjacent sectors', () {
    expect(sectorName(-1, 32, 18), isEmpty);
    expect(sectorName(128, 32, 18), isEmpty);
    expect(sectorName(39, 64, 18), isEmpty);
    expect(sectorName(39, 32, 128), isEmpty);
  });
}
