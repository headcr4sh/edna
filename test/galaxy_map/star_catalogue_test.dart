import 'dart:convert' show utf8;
import 'dart:io' show Directory, File, gzip;

import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:flutter_test/flutter_test.dart';

/// A dump as EDSM writes it: a JSON list, one system a line.
File _dump(final Directory dir, final String name, final List<String> lines) =>
    File(
      '${dir.path}/$name',
    )..writeAsBytesSync(gzip.encode(utf8.encode('[\n${lines.join(',\n')}\n]')));

String _system(
  final int id64,
  final String name,
  final double x,
  final double y,
  final double z,
) =>
    '    {"name":"$name","coords":{"x":$x,"y":$y,"z":$z},"id":$id64,'
    '"id64":$id64,"date":"2026-12-05 00:00:00"}';

void main() {
  late Directory dir;
  late StarCatalogue stars;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_stars');
    stars = StarCatalogue(file: () => File('${dir.path}/stars.db'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('lines of the dump', () {
    expect(StarCatalogue.parseDumpLine('['), isNull);
    expect(StarCatalogue.parseDumpLine(']'), isNull);
    expect(StarCatalogue.parseDumpLine('${_system(7, 'Sol', 0, 0, 0)},'), (
      id64: 7,
      name: 'Sol',
      x: 0,
      y: 0,
      z: 0,
    ));
    expect(
      StarCatalogue.parseDumpLine(_system(8, 'Lave', 75.75, 48.75, 70.75)),
      (id64: 8, name: 'Lave', x: 2424, y: 1560, z: 2264),
    );
    // Without id64 a system cannot be kept apart from its namesakes.
    expect(
      StarCatalogue.parseDumpLine(
        '{"name":"X","coords":{"x":1,"y":2,"z":3},"id":1}',
      ),
      isNull,
    );
    expect(StarCatalogue.parseDumpLine('{"name":"cut sho'), isNull);
  });

  test('cells are 64 ly, also on the negative side', () {
    expect(StarCatalogue.cellOf(0, 0, 0), StarCatalogue.cellOf(2047, 5, 2047));
    expect(
      StarCatalogue.cellOf(-1, 0, 0),
      isNot(StarCatalogue.cellOf(0, 0, 0)),
    );
    expect(
      StarCatalogue.cellOf(64 * 32, 0, 0),
      isNot(StarCatalogue.cellOf(0, 0, 0)),
    );
  });

  test('no catalogue: nothing around, so EDSM is asked', () async {
    await stars.load();
    expect(stars.state.value.installed, isFalse);
    const sol = GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0);
    expect(await stars.around(sol), isNull);
  });

  test('built of the dump, added to by the dump of the week', () async {
    final made = DateTime.utc(2026, 12, 11);
    await stars.importDump(
      _dump(dir, 'all.json.gz', [
        _system(1, 'Sol', 0, 0, 0),
        _system(2, 'Alpha Centauri', 3.03125, -0.09375, 3.15625),
        _system(3, 'Lave', 75.75, 48.75, 70.75),
        _system(4, 'Beagle Point', -1111.5625, -134.21875, 65269.75),
        _system(5, 'Far side', -150, 0, 0),
      ]),
      full: true,
      dumpOf: made,
    );
    await stars.load();
    expect(stars.state.value.systems, 5);
    expect(stars.state.value.dumpOf, made);

    const sol = GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0);
    final near = await stars.around(sol, radius: 100);
    expect(near!.map((s) => s.name), ['Sol', 'Alpha Centauri']);
    expect(near[1].x, 3.03125);
    expect((await stars.around(sol, radius: 160))!.map((s) => s.name), [
      'Sol',
      'Alpha Centauri',
      'Lave',
      'Far side',
    ]);
    expect(await stars.around(sol, radius: 160, limit: 1), hasLength(1));

    // The week: one system renamed, one new.
    await stars.importDump(
      _dump(dir, 'week.json.gz', [
        _system(2, 'Rigil Kentaurus', 3.03125, -0.09375, 3.15625),
        _system(6, 'New one', 1, 1, 1),
      ]),
      full: false,
      dumpOf: made.add(const Duration(days: 1)),
    );
    await stars.load();
    expect(stars.state.value.systems, 6);
    expect((await stars.around(sol, radius: 10))!.map((s) => s.name), [
      'Sol',
      'New one',
      'Rigil Kentaurus',
    ]);

    await stars.remove();
    expect(stars.state.value.installed, isFalse);
    expect(
      dir.listSync().whereType<File>().map((f) => f.uri.pathSegments.last),
      unorderedEquals(['all.json.gz', 'week.json.gz']),
    );
  });
}
