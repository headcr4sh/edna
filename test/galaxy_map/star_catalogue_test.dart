import 'dart:convert' show utf8;
import 'dart:io' show Directory, File, gzip;

import 'package:edna/galaxy_map/galaxy_cells.dart' show galaxyCell;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show OpenMode, sqlite3;

/// A dump as Spansh writes it: a JSON list, one system a line.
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
    '    {"name":"$name","coords":{"x":$x,"y":$y,"z":$z},'
    '"id64":$id64,"updateTime":"2026-12-05T00:00:00Z"}';

void main() {
  late Directory dir;
  late VisitedSystems systems;
  late StarCatalogue stars;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_stars');
    systems = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    stars = StarCatalogue(systems: systems);
  });
  tearDown(() async {
    await systems.close();
    dir.deleteSync(recursive: true);
  });

  test('lines of the dump', () {
    expect(StarCatalogue.parseDumpLine('['), isNull);
    expect(StarCatalogue.parseDumpLine(']'), isNull);
    expect(
      StarCatalogue.parseDumpLine('${_system(7, 'Sol', 0, 0, 0)},')?.toJson(),
      {'address': 7, 'name': 'Sol', 'x': 0.0, 'y': 0.0, 'z': 0.0},
    );
    expect(
      StarCatalogue.parseDumpLine(
        _system(8, 'Lave', 75.75, 48.75, 70.75),
      )?.toJson(),
      {'address': 8, 'name': 'Lave', 'x': 75.75, 'y': 48.75, 'z': 70.75},
    );
    // Without id64 a system cannot be kept apart from its namesakes.
    expect(
      StarCatalogue.parseDumpLine(
        '{"name":"X","coords":{"x":1,"y":2,"z":3},"id":1}',
      ),
      isNull,
    );
    expect(
      () => StarCatalogue.parseDumpLine('{"name":"cut sho'),
      throwsFormatException,
    );
  });

  test('the nightly dump parser skips internal game systems by address', () {
    for (final address in [
      349203072180,
      353498039476,
      357793006772,
      4099286239595,
      7780433924818,
      7780433957586,
      8055311864530,
      9154823459538,
      9704579273426,
      31457280075177,
    ]) {
      expect(
        StarCatalogue.parseDumpLine(_system(address, 'Renamed', 0, 2, 0)),
        isNull,
        reason: '$address',
      );
    }
    expect(
      StarCatalogue.parseDumpLine(_system(23, 'Test', 1, 2, 3))?.address,
      23,
    );
  });

  test(
    'the 80 ly cells use the game grid and fit in an unsigned 32-bit ID',
    () {
      expect(galaxyCell(0, 0, 0), galaxyCell(-65, -25, -25));
      expect(galaxyCell(15, 0, 0), isNot(galaxyCell(0, 0, 0)));
      expect(galaxyCell(-49985, -40985, -24105), 0);
      expect(galaxyCell(113854, 40934, 139734), 0xFFFFFFFF);
    },
  );

  test('no catalogue: nothing around, so EDSM is asked', () async {
    await stars.load();
    expect(stars.state.value.installed, isFalse);
    const sol = GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0);
    expect(await stars.around(sol), isNull);
  });

  test(
    'loading v4 never treats the discarded EDSM catalogue as installed',
    () async {
      final db = sqlite3.open(systems.databaseFile.path);
      db.execute('PRAGMA user_version = 4');
      db.execute(
        'CREATE TABLE edsm_catalogue (id INTEGER PRIMARY KEY, systems INTEGER, dump_of TEXT)',
      );
      db.execute("INSERT INTO edsm_catalogue VALUES(1, 23, '2026-12-01')");
      db.close();
      await stars.load();
      expect(stars.state.value.installed, isFalse);
      expect(stars.state.value.systems, 0);
      const name = 'Phroea Hype FB-M b37-0';
      await stars.importDump(
        _dump(dir, 'fresh.json.gz', [
          _system(745039993665, name, 5518.65625, -824.3125, -6664.25),
        ]),
        dumpOf: DateTime.utc(2026, 12, 14),
      );
      await stars.load();
      expect(stars.state.value.systems, 1);
      final near = await stars.around(
        const GalaxySystem(name: name, x: 5518, y: -824, z: -6664),
      );
      expect(near!.single.name, name);
      final catalogue = sqlite3.open(
        systems.databaseFile.path,
        mode: OpenMode.readOnly,
      );
      addTearDown(catalogue.close);
      expect(
        catalogue.select('SELECT name FROM system').single['name'],
        isNull,
      );
      expect(
        catalogue.select('SELECT name FROM sector').single['name'],
        'Phroea Hype',
      );
    },
  );

  test(
    'the first valid row for a wide address wins across dump batches',
    () async {
      const wide = 9007199254740993;
      final lines = [
        _system(wide, 'Placeholder', 0, 0, 0),
        // A single UTF-8 record spanning several decompression buffers.
        '{"id64":"$wide","extra":"${'🌑' * 17000}","name":"Léon",'
            '"coords":{"x":-150.25,"y":0,"z":0},"mainStar":"K (Yellow-Orange) Star"}',
        for (var i = 1; i <= 10000; i++) _system(i, 'Star $i', 1, 0, 0),
        _system(wide, 'Duplicate', 800, 0, 0),
      ];
      // CRLF records and no newline after the closing bracket.
      final dump = File('${dir.path}/wide.json.gz')
        ..writeAsBytesSync(
          gzip.encode(utf8.encode('[\r\n${lines.join(',\r\n')}\r\n]')),
        );
      final changed = <int>{};
      final subscription = systems.cellChanges.stream.listen(changed.addAll);
      addTearDown(subscription.cancel);
      await stars.importDump(dump, dumpOf: DateTime.utc(2026, 12, 14));
      await stars.load();
      expect(stars.state.value.systems, 10001);
      final first = (await systems.position(wide))!;
      expect(
        (first.address, first.name, first.x, first.starClass),
        (wide, 'Léon', -150.25, 'K'),
      );
      expect(changed, {galaxyCell(-150.25, 0, 0), galaxyCell(1, 0, 0)});
    },
  );

  test(
    'both dumps add only unknown systems to the shared galaxy database',
    () async {
      final journal = Directory('${dir.path}/journal')..createSync();
      File(
        '${journal.path}/Journal.2026-12-01T110000.01.log',
      ).writeAsStringSync(
        '{"event":"Commander","FID":"F1","Name":"Cmdr"}\n'
        '{"event":"FSDTarget","SystemAddress":7,"Name":"Unvisited","StarClass":"M"}\n'
        '{"timestamp":"2026-12-01T11:05:00Z","event":"FSDJump",'
        '"SystemAddress":2,"StarSystem":"Alpha Centauri","StarPos":[3.03125,-0.09375,3.15625],'
        '"StarClass":"G"}\n',
      );
      expect(await systems.importJournals(journal), 1);

      final made = DateTime.utc(2026, 12, 11);
      final changedCells = systems.cellChanges.stream.first.timeout(
        const Duration(seconds: 4),
      );
      await stars.importDump(
        _dump(dir, 'all.json.gz', [
          _system(1, 'Sol', 0, 0, 0),
          _system(2, 'Wrong name', 800, 14, 15),
          _system(3, 'Lave', 75.75, 48.75, 70.75),
          _system(4, 'Beagle Point', -1111.5625, -134.21875, 65269.75),
          _system(5, 'Far side', -150, 0, 0),
          _system(7, 'Unvisited', 1, 2, 1),
        ]),
        dumpOf: made,
      );
      expect(await changedCells, {
        galaxyCell(0, 0, 0),
        galaxyCell(75.75, 48.75, 70.75),
        galaxyCell(-1111.5625, -134.21875, 65269.75),
        galaxyCell(-150, 0, 0),
      });
      await stars.load();
      expect(stars.state.value.systems, 5);
      expect(stars.state.value.dumpOf, made);

      const sol = GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0);
      final near = await stars.around(sol, radius: 100);
      expect(near!.map((s) => s.name), ['Sol', 'Alpha Centauri']);
      expect(near[1].x, 3.03125);
      expect(near[1].starClass, 'G');
      expect((await systems.all()).single.name, 'Alpha Centauri');
      expect((await stars.around(sol, radius: 160))!.map((s) => s.name), [
        'Sol',
        'Alpha Centauri',
        'Lave',
        'Far side',
      ]);
      expect(await stars.around(sol, radius: 160, limit: 1), hasLength(1));

      // The weekly dump reports a rename and a new address.
      await stars.importDump(
        _dump(dir, 'week.json.gz', [
          _system(2, 'Rigil Kentaurus', 3.03125, -0.09375, 3.15625),
          _system(6, 'New one', 1, 1, 1),
        ]),
        dumpOf: made.add(const Duration(days: 1)),
      );
      await stars.load();
      expect(stars.state.value.systems, 6);
      expect((await stars.around(sol, radius: 10))!.map((s) => s.name), [
        'Sol',
        'New one',
        'Alpha Centauri',
      ]);
      expect((await systems.all()).single.visits, 1);
      expect(File('${dir.path}/galaxy.db').existsSync(), isTrue);
      expect(File('${dir.path}/stars.db').existsSync(), isFalse);
    },
  );

  test('an incomplete dump does not mark the catalogue ready', () async {
    final truncated = File('${dir.path}/incomplete.json.gz')
      ..writeAsBytesSync(
        gzip.encode(utf8.encode('[\n${_system(1, 'Sol', 0, 0, 0)}')),
      );
    await expectLater(
      stars.importDump(truncated, dumpOf: DateTime.utc(2026, 12, 11)),
      throwsA(isA<Exception>()),
    );
    await stars.load();
    expect(stars.state.value.installed, isFalse);
    expect(await systems.position(1), isNull);
  });

  test(
    'cancelling between catalogue batches keeps committed systems',
    () async {
      final dump = _dump(dir, 'many.json.gz', [
        // Even an unsorted file must be committed in input order.
        for (var address = 20000; address >= 1; address--)
          _system(address, 'System $address', 1, 0, 0),
      ]);
      final subscription = systems.cellChanges.stream.listen(
        (_) => stars.cancel(),
      );
      addTearDown(subscription.cancel);
      final made = DateTime.utc(2026, 12, 11);

      await stars.importDump(dump, dumpOf: made);
      // The first batch ends at a DEFLATE block boundary. Check the
      // complete descending prefix, regardless of the compressor's blocks.
      final check = sqlite3.open(
        systems.databaseFile.path,
        mode: OpenMode.readOnly,
      );
      final ids = check.select(
        'SELECT address FROM system ORDER BY address DESC',
      );
      check.close();
      expect(ids.length, inInclusiveRange(10000, 13000));
      expect(
        ids.map((row) => row['address']),
        List.generate(ids.length, (i) => 20000 - i),
      );
      await stars.load();
      expect(stars.state.value.installed, isFalse);

      await subscription.cancel();
      final retry = StarCatalogue(systems: systems);
      await retry.importDump(dump, dumpOf: made);
      await retry.load();
      expect(retry.state.value.systems, 20000);
      expect(retry.state.value.dumpOf, made);
    },
  );
}
