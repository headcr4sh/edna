import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/procedural_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('address, name and cell range agree for every mass code', () {
    for (final (id, name, x, y, z) in [
      (
        7388954255256,
        'Grea Drye RK-D a108-0',
        18826.6875,
        -33.46875,
        6486.40625,
      ),
      (745039993665, 'Phroea Hype FB-M b37-0', 5518.65625, -824.3125, -6664.25),
      (81973396946, 'Ceeckia ZQ-L c24-0', -1111.5625, -134.21875, 65269.75),
      (3309179996515, 'Synuefe EN-H d11-96', 757.125, -179.3125, -96.0625),
      (
        18224617842820,
        'Eol Prou BP-A e4243',
        -9105.03125,
        -816.3125,
        19424.625,
      ),
      (130532421, 'Eol Prou AA-A f0', -10038.8125, -1237.0, 19732.90625),
      (
        58133969478,
        'Schee Flyuae ZE-A g866',
        -6989.53125,
        -506.15625,
        22186.6875,
      ),
      (10977599, 'Stuemeae AA-A h1', 1051.25, 873.65625, 26928.0625),
    ]) {
      expect(systemName(id, null), name);
      expect(storedSystemName(id, name), isNull);
      final parsed = ProceduralPrefix.parse(name.toUpperCase())!;
      expect(parsed.address(systemSector(id)), id);
      final (first, last) = boxelCells(id);
      expect(galaxyCell(x, y, z), inInclusiveRange(first, last), reason: name);
      expect(last - first + 1, [1, 1, 1, 1, 8, 64, 512, 4096][id & 7]);
    }
  });

  test('only exactly reversible names can be omitted', () {
    for (final (id, name) in [
      (81973396946, 'Beagle Point'),
      (10477373803, 'Sol'),
      (3309179996515, 'SYNUEFE EN-H D11-96'),
      (3309179996515, 'Synuefe EN-H d11-097'),
      (3309179996515 | (1 << 55), 'Synuefe EN-H d11-96'),
    ]) {
      expect(storedSystemName(id, name), name);
      expect(systemName(id, name), name);
    }
  });

  test('a wide address stays exact and an overflowing number never wraps', () {
    final wide = 10977599 | (1 << 53);
    final sector = systemSector(wide);
    expect(
      ProceduralPrefix.parse(systemName(wide, null))!.address(sector),
      wide,
    );
    for (final suffix in ['h4294967296', 'h00', 'h1-1', 'h', 'h-1']) {
      expect(
        ProceduralPrefix.parse('Stuemeae AA-A $suffix')!.address(sector),
        isNull,
      );
    }
  });
}
