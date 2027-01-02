import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/procedural_names.dart';
import 'package:flutter_test/flutter_test.dart';

String _procedural(({double x, double y, double z}) position, double extent) {
  final (:name, :procedural) = boxelNameAt(position, extent);
  return procedural ?? name;
}

void main() {
  test('hand-named sectors name and count their boxels themselves', () {
    for (final (name, x, y, z) in [
      ('Col 285 Sector AA-A a30-1', 97.75, -40.0625, -32.125),
      ('Col 285 Sector AA-Z d100', -63.53125, 16.53125, -289.21875),
      ('ICZ AA-Z b1', 39.40625, -135.71875, -19.5625),
      ('ICZ BQ-Y d101', 84.625, -79.0625, 24.6875),
      ('Pegasi Sector AQ-Y d39', -226.0625, -37.78125, -35.5),
      ('Horsehead Dark Region AB-W c2-0', 481.65625, -312.5625, -1298.09375),
      ('NGC 2264 Sector KH-V e2-0', 977.25, 108.3125, -2083.46875),
    ]) {
      final prefix = name.replaceFirst(RegExp(r'(?<=[a-h])\d+$|-\d+$'), '');
      final code = 'abcdefgh'.indexOf(prefix.split(' ').last[0]);
      final boxel = boxelNameAt((x: x, y: y, z: z), 10.0 * (1 << code));
      expect(boxel.name, prefix);
      expect(boxel.procedural, isNot(prefix));
    }
    const taurus = (x: -62.0, y: -103.0, z: -443.0);
    expect(boxelNameAt(taurus, 1e5).procedural, isNotNull);
    const core = (x: 25.0, y: -21.0, z: 25900.0);
    expect(boxelNameAt(core, 1e5), (name: 'Stuemeae', procedural: null));
  });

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
      // The position alone names the boxel the system is in.
      final boxel = _procedural((x: x, y: y, z: z), 10.0 * (1 << (id & 7)));
      expect(
        boxel,
        id & 7 == 7
            ? 'Stuemeae'
            : name.replaceFirst(RegExp(r'(?<=[a-h])\d+$|-\d+$'), ''),
      );
      final (first, last) = boxelCells(id);
      expect(galaxyCell(x, y, z), inInclusiveRange(first, last), reason: name);
      expect(last - first + 1, [1, 1, 1, 1, 8, 64, 512, 4096][id & 7]);
    }
  });

  test('the boxel named is the largest that fits', () {
    const sol = (x: 0.0, y: 0.0, z: 0.0);
    String mass(double extent) => _procedural(sol, extent).split(' ').last[0];
    expect([1.0, 19.0, 20.0, 159.0, 160.0, 1279.0].map(mass).join(), 'aabdeg');
    expect(_procedural(sol, 1280), 'Wregoe');
    expect(_procedural(sol, 200000), 'Wregoe');
    // As in the address of Sol.
    expect(systemName(10477373803, null), startsWith(_procedural(sol, 80)));
    for (final x in [-49986.0, 120000.0]) {
      expect(boxelNameAt((x: x, y: 0, z: 0), 80).name, isEmpty);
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
