import 'dart:io' show Directory, File;

import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  test('boxes cover cell boundaries on all axes', () {
    final cells = galaxyCellsInBox(-65, -25, -25, 15, 55, 55);
    expect(cells, hasLength(8));
    expect(cells, contains(galaxyCell(0, 0, 0)));
    expect(cells, contains(galaxyCell(15, 55, 55)));
    expect(
      galaxyCellsInBox(
        -65,
        -25,
        -25,
        15,
        55,
        55,
        include: (x, y, z, edge) => x + edge <= 15 && y < 0 && z < 0,
      ),
      [galaxyCell(0, 0, 0)],
    );
    expect(galaxyCellsInBox(-50000, -41000, -24200, -49985, -40985, -24105), [
      0,
    ]);
  });

  test(
    'camera movement only asks for newly visible cells, even empty ones',
    () async {
      final requests = <List<int>>[];
      final data = RemoteData(persist: false)
        ..remote = (kind, params) async {
          expect(kind, DataKind.galaxyStars);
          final cells = params['cells'] as List<int>;
          requests.add(cells);
          return {
            'rows': [
              if (cells.contains(0)) [25, 'A', -49985, -40985, -24105, null],
            ],
          };
        };
      final stars = GalaxyStars(data: data);
      final initial = await stars.cells([0, 1, 0]);
      expect(initial.map((cell) => cell.id), [0, 1]);
      expect(initial.first.stars.single.name, 'A');
      final moved = await stars.cells([0, 1, 2]);
      expect(moved.first, same(initial.first));
      expect(moved.first.stars.single.address, 25);
      final empty = await stars.cells([1, 2]);
      expect(empty.first, same(initial.last));
      expect(empty.every((cell) => cell.stars.isEmpty), isTrue);
      expect(requests, [
        [0, 1],
        [2],
      ]);
    },
  );

  test('active cells stay pinned beyond both inactive LRU limits', () async {
    final asked = <int>[];
    final data = RemoteData(persist: false)
      ..remote = (kind, params) async {
        final cells = params['cells'] as List<int>;
        asked.addAll(cells);
        return {
          'rows': [
            if (cells.contains(0))
              for (var i = 0; i < 150001; i++)
                [i, 'A', -49985, -40985, -24105, null],
          ],
        };
      };
    final stars = GalaxyStars(data: data);
    final ids = List.generate(258, (i) => i);
    final full = await stars.cells(ids);
    expect(full, hasLength(ids.length));
    expect(full.first.stars, hasLength(150001));
    expect(await stars.cells(ids), full);
    expect(asked, ids);
    asked.clear();
    // Of the 257 cells leaving the view, only cell 1 is evicted.
    expect((await stars.cells([0])).single, same(full.first));
    expect(await stars.cells([0, 2, 257]), [full.first, full[2], full.last]);
    expect(asked, isEmpty);
    await stars.cells([0, 1]);
    expect(asked, [1]);
    // The oversized cell can be evicted as soon as it leaves the view.
    await stars.cells([]);
    await stars.cells([0]);
    expect(asked, [1, 0]);
  });

  test('only invalidated cells reload and keep unchanged data', () async {
    final source = <List<Object?>>[
      [10, 'A', -49985, -40985, -24105, null],
      [11, 'B', -49984, -40985, -24105, 'K'],
    ];
    final data = RemoteData(persist: false)
      ..remote = (kind, params) async => {'rows': source};
    final stars = GalaxyStars(data: data);
    final first = await stars.cells([0, 1]);
    source.add(source.removeAt(0));
    stars.invalidate({0});
    expect(await stars.cells([0, 1]), first);
    source.first.last = 'G';
    expect(await stars.cells([0, 1]), first);
    stars.invalidate({0});
    final changed = await stars.cells([0, 1]);
    expect(changed.first, isNot(same(first.first)));
    expect(changed.first.stars.first.starClass, 'G');
    expect(changed.last, same(first.last));
    source.add([12, 'C', -49905, -40985, -24105, 'M']);
    stars.invalidate({1});
    final added = await stars.cells([0, 1]);
    expect(added.first, same(changed.first));
    expect(added.last, isNot(same(first.last)));
    expect(added.last.stars.single.address, 12);
  });

  File useTestCatalogue() {
    final directory = Directory.systemTemp.createTempSync('edna_map');
    final file = File('${directory.path}/galaxy.db');
    final previous = visitedSystemsFile;
    visitedSystemsFile = () => file;
    final db = VisitedSystems.instance;
    addTearDown(() async {
      await db.close();
      visitedSystemsFile = previous;
      directory.deleteSync(recursive: true);
    });
    return file;
  }

  test('new catalogues ignore case and retain the journal spelling', () async {
    final file = useTestCatalogue();
    final db = VisitedSystems.instance;
    final stars = GalaxyStars();
    await db.upsertSystems([
      const GalaxySystem(name: 'ZETA', address: 1, x: 1, y: 2, z: 3),
    ]);
    final sql = sqlite3.open(file.path);
    addTearDown(sql.close);
    expect(
      sql.select('PRAGMA index_xinfo(system_name)').first['coll'],
      'NOCASE',
    );
    expect((await stars.complete('zE')).single.system.name, 'ZETA');
    expect((await stars.complete('Z')).single.system.address, 1);
    await db.upsertSystems([
      const GalaxySystem(name: 'Zeta', address: 1, x: 1, y: 2, z: 3),
    ]);
    expect((await stars.byName('zeTA', unique: true))?.name, 'Zeta');
  });

  test(
    'completion merges literal names, boxels and addresses without inventing stars',
    () async {
      useTestCatalogue();
      final db = VisitedSystems.instance;
      const first = GalaxySystem(
        name: 'Synuefe EN-H d11-9',
        address: 319882758499,
        x: 804.71875,
        y: -129.53125,
        z: -57.09375,
      );
      const second = GalaxySystem(
        name: 'Synuefe EN-H d11-96',
        address: 3309179996515,
        x: 757.125,
        y: -179.3125,
        z: -96.0625,
      );
      const third = GalaxySystem(
        name: 'Phroea Hype FB-M b37-0',
        address: 745039993665,
        x: 5518.65625,
        y: -824.3125,
        z: -6664.25,
      );
      await db.writeCatalogueBatch(
        VisitedSystems.encodeCatalogueBatch([first, second, third]),
      );
      await db.upsertSystems(const [
        GalaxySystem(
          name: 'Synuefe EN-H d11-91',
          address: 101,
          x: 0,
          y: 1,
          z: 2,
        ),
        GalaxySystem(name: 'Sol', address: 10477373803, x: 0, y: 0, z: 0),
      ]);
      await db.close();
      final stars = GalaxyStars();
      expect(
        (await stars.complete(
          ' synUEfe EN-H D11-9 ',
        )).map((hit) => hit.system.address),
        [first.address, 101, second.address],
      );
      expect(await stars.complete('Synuefe EN-H d11-97'), isEmpty);
      expect(await stars.complete('Synuefe EN-H d11-9%'), isEmpty);
      for (final prefix in [
        'Phroe',
        'phroea hy',
        'PHROEA HYPE F',
        'Phroea Hype FB-',
        'Phroea Hype FB-M',
        'Phroea Hype FB-M b3',
        'Phroea Hype FB-M b37-',
        '745039993665',
      ]) {
        expect(
          (await stars.complete(prefix)).single.system.name,
          third.name,
          reason: prefix,
        );
      }
      expect(
        (await stars.byName(second.name.toUpperCase(), unique: true))?.address,
        second.address,
      );
      expect(
        (await stars.byAddress(first.address.toString()))?.name,
        first.name,
      );
      for (final query in ['sOl', '10477373803']) {
        final hit = (await stars.complete(query)).single;
        expect((hit.system.name, hit.alias), ('Sol', null));
      }
      expect(
        (await stars.nearest(third.x, third.y, third.z))?.name,
        third.name,
      );
      final cell = galaxyCell(first.x, first.y, first.z)!;
      expect(
        (await stars.cells([cell])).single.stars.map((s) => s.name),
        unorderedEquals([first.name, second.name]),
      );
      await db.upsertSystems([
        GalaxySystem(name: first.name, address: 100, x: 1, y: 1, z: 1),
      ]);
      expect(await stars.byName(first.name, unique: true), isNull);
      expect(
        (await stars.complete(first.name)).map((hit) => hit.system.address),
        [100, first.address, 101, second.address],
      );
    },
  );

  test(
    'exact lookup ignores bad catalogue coordinates and follows later renames',
    () async {
      useTestCatalogue();
      final db = VisitedSystems.instance;
      const beagle = 81973396946;
      const procedural = 'Ceeckia ZQ-L c24-0';
      final stars = GalaxyStars();
      await db.upsertSystems(const [
        GalaxySystem(name: procedural, address: beagle, x: 0, y: 0, z: 0),
      ]);
      final before = (await stars.complete(procedural)).single;
      expect((before.system.address, before.alias), (beagle, null));
      await db.upsertSystems(const [
        GalaxySystem(
          name: 'Beagle Point',
          address: beagle,
          x: -1111,
          y: -134,
          z: 65269,
        ),
      ]);
      final after = (await stars.complete(procedural)).single;
      expect((after.system.name, after.alias), ('Beagle Point', procedural));
      expect((await stars.byName(procedural))?.address, beagle);
      final direct = (await stars.complete('beagle p')).single;
      expect((direct.system.address, direct.alias), (beagle, null));
    },
  );

  test(
    'a sector with only a renamed system is searchable after a catalogue import',
    () async {
      useTestCatalogue();
      final db = VisitedSystems.instance;
      const beagle = GalaxySystem(
        name: 'Beagle Point',
        address: 81973396946,
        x: -1111.5625,
        y: -134.21875,
        z: 65269.75,
      );
      await db.writeCatalogueBatch(
        VisitedSystems.encodeCatalogueBatch([beagle]),
      );
      await db.close();
      final stars = GalaxyStars();
      for (final prefix in [
        'Ceeckia',
        'Ceeckia ZQ-L c24-',
        'CEECKIA ZQ-L C24-0',
      ]) {
        final hit = (await stars.complete(prefix)).single;
        expect(
          (hit.system.address, hit.system.name),
          (beagle.address, beagle.name),
        );
        expect(hit.alias, 'Ceeckia ZQ-L c24-0');
      }
      final legacy =
          await RemoteData.instance.get(DataKind.galaxyStars, {
                'prefix': 'Ceeckia',
              })
              as List<Object?>;
      expect(legacy.single, hasLength(6));
      expect(
        (await stars.byName('ceeckia zq-l c24-0', unique: true))?.name,
        beagle.name,
      );
      expect(await stars.complete('Ceeckia ZQ-L c24-1'), isEmpty);
    },
  );

  test(
    'an exact alias survives the result cap and collisions are resolved by address',
    () async {
      useTestCatalogue();
      final db = VisitedSystems.instance;
      const alias = 'Wregoe AC-D d12-0';
      const sol = 10477373803;
      await db.upsertSystems([
        const GalaxySystem(name: 'Zenith', address: sol, x: 0, y: 0, z: 0),
        for (var i = 1; i <= 12; i++)
          GalaxySystem(name: '$alias extra $i', address: i, x: 1, y: 2, z: 3),
      ]);
      final stars = GalaxyStars();
      expect((await stars.complete(alias)).first.system.name, 'Zenith');
      await db.upsertSystems(const [
        GalaxySystem(name: alias, address: 42, x: 1, y: 2, z: 3),
      ]);
      final collisions = await stars.complete(alias);
      expect(collisions.take(2).map((hit) => (hit.system.address, hit.alias)), [
        (42, null),
        (sol, alias),
      ]);
      expect(await stars.byName(alias, unique: true), isNull);
      await db.upsertSystems([
        GalaxySystem(name: alias.toUpperCase(), address: sol, x: 0, y: 0, z: 0),
        const GalaxySystem(name: 'Renamed', address: 42, x: 1, y: 2, z: 3),
      ]);
      expect((await stars.byName(alias, unique: true))?.address, sol);
      final same = (await stars.complete(
        alias,
      )).singleWhere((hit) => hit.system.address == sol);
      expect(same.alias, isNull);
    },
  );

  test('the server and clients see committed cells during an import', () async {
    final file = useTestCatalogue();
    final db = VisitedSystems.instance;
    final server = GalaxyStars();
    expect((await server.cells([0])).single.stars, isEmpty);
    expect(file.existsSync(), isFalse);
    await db.upsertSystems([
      const GalaxySystem(
        name: 'A',
        x: 1.125,
        y: 1,
        z: 2,
        address: 234,
        starClass: 'K',
      ),
      const GalaxySystem(name: 'A', x: 950, y: 1, z: -9, address: 235),
    ]);
    final writer = sqlite3.open(file.path);
    addTearDown(writer.close);
    writer.execute("INSERT INTO system (address, name) VALUES (10, 'Unknown')");
    writer.execute('BEGIN IMMEDIATE');
    writer.execute(
      'INSERT INTO system (address, name, x, y, z, cell) '
      "VALUES (99, 'Pending', 1, 1, 1, ?)",
      [galaxyCell(1, 1, 1)],
    );

    var cellTransfers = 0;
    final data = RemoteData(persist: false)
      ..remote = (kind, params) async {
        final wire = DataRequestMessage('1', kind, params).encode();
        final request = DataRequestMessage.tryDecode(wire)!;
        final response = await RemoteData.instance.get(
          request.kind,
          request.params,
        );
        if (response is Map && response.containsKey('rows')) cellTransfers++;
        final answer = DataResultMessage(request.id, data: response).encode();
        return DataResultMessage.tryDecode(answer)!.data;
      };
    final client = GalaxyStars(data: data);
    expect(await client.byName('Unknown'), isNull);
    expect((await client.byName('A'))?.address, 234);
    expect(await client.byName('A', unique: true), isNull);
    expect((await client.complete('A')).map((hit) => hit.system.address), [
      234,
      235,
    ]);
    expect(await client.complete('Unk'), isEmpty);
    expect(await client.complete('A%'), isEmpty);
    final local = await client.cells([galaxyCell(0, 0, 0)!]);
    expect(local.single.stars.single.x, 1.125);
    expect(local.single.stars.single.starClass, 'K');
    expect(await client.cells([galaxyCell(0, 0, 0)!]), local);
    expect(cellTransfers, 1);
    expect(await client.byName('Pending'), isNull);
    writer.execute('COMMIT');
    expect((await client.byName('Pending'))?.address, 99);
    expect((await client.byName('Pending', unique: true))?.address, 99);
    expect(
      (await server.cells([galaxyCell(0, 0, 0)!])).single.stars,
      hasLength(2),
    );
    client.invalidate({galaxyCell(0, 0, 0)!});
    final reread = await client.cells([galaxyCell(0, 0, 0)!]);
    expect(reread.single.stars, hasLength(2));
    expect(cellTransfers, 2);
    await db.upsertSystems([
      const GalaxySystem(name: 'Boundary', x: 15, y: 1, z: 1, address: 236),
      const GalaxySystem(
        name: 'Edge',
        x: 113854,
        y: 40934,
        z: 139734,
        address: 237,
      ),
    ]);
    // The true nearest may be across a cell boundary, or many empty cells away.
    expect((await client.nearest(14.9, 1, 1))?.address, 236);
    expect((await client.nearest(1800, 0, 0))?.address, 235);
    expect((await client.nearest(110000, 40000, 135000))?.address, 237);

    const wide = 19919648686512641;
    await db.upsertSystems([
      const GalaxySystem(name: 'Wide', address: wide, x: 2, y: 1, z: 1),
    ]);
    writer.execute(
      "INSERT INTO commander (id, fid) VALUES (1, 'F1'), (2, 'F2')",
    );
    writer.execute(
      'INSERT INTO visit (commander_id, system_address, at) '
      'VALUES (1, 234, 1), (1, 235, 8), (1, 10, 4), (1, 234, 9), '
      '(1, $wide, 9), (2, 99, 8)',
    );
    DateTime at(int seconds) =>
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    final visits = await client.history('F1', from: at(1), to: at(9));
    expect(visits.map((s) => s?.address), [234, null, 235, 234, wide]);
    expect(visits.map((s) => s?.lastVisit), [at(1), null, at(8), at(9), at(9)]);
    expect(visits.last?.addressKey, '$wide');
    expect(visits.first?.lastVisit?.isUtc, isTrue);
    expect((await client.byAddress('234'))?.lastVisit, isNull);
    final part = await client.history('F1', from: at(4), to: at(8));
    expect(part.map((s) => s?.address), [null, 235]);
    final other = await client.history('F2', from: at(8), to: at(8));
    expect(other.single?.address, 99);
    expect(await client.history('F3', from: at(1), to: at(9)), isEmpty);
    for (final (fid, range) in [
      ('', [1, 2]),
      ('F1', [8, 7]),
      ('F1', [1, '2']),
      ('F1', [1]),
    ]) {
      await expectLater(
        data.get(DataKind.galaxyStars, {'commander': fid, 'history': range}),
        throwsFormatException,
      );
    }
  });
}
