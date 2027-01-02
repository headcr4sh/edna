import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/rate_limiter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';

List<int> _dump(int address) => gzip.encode(
  utf8.encode(
    '[\n{"name":"Local test","id64":$address,"coords":{"x":1,"y":2,"z":3},'
    '"mainStar":"Neutron Star","updateTime":"2026-10-12T10:00:00Z"}\n]\n',
  ),
);

void main() {
  late Directory dir;
  late VisitedSystems db;
  late DateTime now;
  late RateLimiter limiter;
  late List<http.BaseRequest> requests;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_catalogue');
    db = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    now = DateTime.utc(2026, 12, 15, 12);
    limiter = RateLimiter('Test downloads', clock: () => now);
    requests = [];
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  StarCatalogue catalogue(FutureOr<http.StreamedResponse> Function() respond) =>
      StarCatalogue(
        systems: db,
        clock: () => now,
        limiter: limiter,
        client: () => MockClient.streaming((request, _) async {
          requests.add(request);
          return respond();
        }),
      );

  http.StreamedResponse ok(int address) {
    final bytes = _dump(address);
    return http.StreamedResponse(
      Stream.value(bytes),
      200,
      contentLength: bytes.length,
      headers: {'last-modified': HttpDate.format(now)},
    );
  }

  test(
    'selects one overlapping static file and never upgrades to a full dump automatically',
    () {
      for (final (days, name) in [
        (0, '1day'),
        (1, '1week'),
        (6, '1week'),
        (7, '2weeks'),
        (13, '2weeks'),
        (14, '1month'),
        (25, '1month'),
        (40, '6months'),
        (175, '6months'),
      ]) {
        final last = now.subtract(Duration(days: days));
        expect(
          StarCatalogue.updateDump(last, now).toString(),
          'https://downloads.spansh.co.uk/systems_$name.json.gz',
          reason: '$days days',
        );
      }
      expect(StarCatalogue.updateDump(DateTime.utc(2026, 5), now), isNull);
    },
  );

  test(
    'daily checks survive 304 and restart, long gaps require a manual download',
    () async {
      final first = now;
      final stars = catalogue(() => ok(1));
      await stars.updateIfDue();
      expect(requests, isEmpty);
      await stars.install();
      expect(stars.state.value.error, isNull);
      expect(stars.state.value.dumpOf, first);
      expect((await db.position(1))?.starClass, 'N');
      expect(
        requests.single.url.toString(),
        'https://downloads.spansh.co.uk/systems.json.gz',
      );
      expect(requests.single.headers['user-agent'], startsWith('E.D.N.A./'));
      expect(requests.single.headers['if-modified-since'], isNull);
      expect(
        dir.listSync().map((f) => f.path.split(Platform.pathSeparator).last),
        everyElement(isIn(['galaxy.db', 'galaxy.db-wal', 'galaxy.db-shm'])),
      );
      now = first.add(const Duration(hours: 23));
      await stars.updateIfDue();
      expect(requests, hasLength(1));
      now = first.add(const Duration(days: 1));
      final unchanged = catalogue(
        () => http.StreamedResponse(const Stream.empty(), 304),
      );
      await unchanged.load();
      await unchanged.updateIfDue();
      expect(requests.last.url.path, '/systems_1week.json.gz');
      expect(
        requests.last.headers['if-modified-since'],
        HttpDate.format(first),
      );
      expect(unchanged.state.value.dumpOf, first);
      expect(unchanged.state.value.error, isNull);
      final fresh = catalogue(() => ok(2));
      await fresh.load();
      await fresh.updateIfDue();
      expect(requests, hasLength(2));
      now = first.add(const Duration(days: 17));
      await fresh.updateIfDue();
      expect(requests.last.url.path, '/systems_1month.json.gz');
      expect(fresh.state.value.systems, 2);
      expect(fresh.state.value.dumpOf, now);
      now = now.add(const Duration(days: 190));
      await fresh.updateIfDue();
      await fresh.updateIfDue(force: true);
      expect(requests, hasLength(3));
      await fresh.install();
      expect(requests.last.url, StarCatalogue.fullDump);
    },
  );

  test(
    'v5 upgrades to v21 with offline EDSM lookups intact and resets the journal cursor',
    () async {
      const centre = GalaxySystem(address: 1, name: 'Sol', x: 0, y: 0, z: 0);
      await db.insertExternalSystems([centre]);
      await db.close();
      // Reproduce the released v5 schema, before either Spansh table existed.
      final seed = sqlite3.open(db.databaseFile.path);
      expect(seed.userVersion, VisitedSystems.schemaVersion);
      const newer = [
        'carrier_name',
        'colony_blueprint',
        'planned_demolition',
        'planned_facility',
        'colony_slots',
      ];
      for (final table in [
        ...newer,
        'fleet_carrier_order',
        'fleet_carrier_observation',
        'fleet_carrier_move',
        'fleet_carrier_history',
        'fleet_carrier_frontier',
        'fleet_carrier',
      ]) {
        seed.execute('DROP TABLE $table');
      }
      seed.execute('ALTER TABLE journal_read DROP COLUMN telepresence');
      seed.execute('ALTER TABLE journal_read DROP COLUMN res_drop');
      seed.execute('DROP TABLE station');
      seed.execute('ALTER TABLE journal_read DROP COLUMN encounter_context');
      seed.execute('ALTER TABLE journal_read DROP COLUMN station_types');
      seed.execute('ALTER TABLE journal_read DROP COLUMN station_drop');
      seed.execute('DROP TABLE res');
      seed.execute('ALTER TABLE journal_read DROP COLUMN importer_version');
      seed.execute('ALTER TABLE journal_read DROP COLUMN full_read_started');
      seed.execute('ALTER TABLE journal_read DROP COLUMN full_read_at');
      seed.execute('DROP TABLE spansh_catalogue');
      seed.execute('DROP TABLE spansh_resume');
      seed.execute(
        'CREATE TABLE edsm_catalogue(id INTEGER PRIMARY KEY, systems INTEGER, dump_of TEXT)',
      );
      seed.execute("INSERT INTO edsm_catalogue VALUES(1,1,'2026-10-01')");
      seed.execute("INSERT INTO commander(fid) VALUES('F1')");
      seed.execute(
        "INSERT INTO visit (commander_id, system_address, at) VALUES('F1',1,123)",
      );
      seed.execute(
        "INSERT INTO journal_read(id,file,offset,commander_id) VALUES(1,'Journal.210103125647.01.log',456,'F1')",
      );
      seed.execute(
        'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
      );
      seed.userVersion = 5;
      seed.close();
      final stars = catalogue(() => ok(1));
      await stars.load();
      final reader = sqlite3.open(
        db.databaseFile.path,
        mode: OpenMode.readOnly,
      );
      expect(reader.userVersion, VisitedSystems.schemaVersion);
      for (final table in newer) {
        expect(reader.select('SELECT * FROM $table'), isEmpty);
      }
      expect(reader.select('SELECT * FROM res'), isEmpty);
      expect(reader.select('SELECT * FROM journal_read'), isEmpty);
      expect(reader.select('SELECT * FROM spansh_catalogue'), isEmpty);
      expect(reader.select('SELECT * FROM spansh_resume'), isEmpty);
      reader.close();
      expect((await db.all(commander: 'F1')).single.name, 'Sol');
      expect(stars.state.value.installed, isFalse);
      await stars.updateIfDue(force: true);
      expect(requests, isEmpty);
      expect((await stars.around(centre))!.single.name, 'Sol');
      await stars.install();
      expect(stars.state.value.systems, 1);
      expect((await db.position(1))?.toJson(), centre.toJson());
    },
  );

  test(
    'a broken connection resumes at the compressed byte offset with the same decoder',
    () async {
      final bytes = _dump(37);
      final offset = bytes.length ~/ 2;
      final headers = {'etag': '"v1"', 'last-modified': HttpDate.format(now)};
      final stars = catalogue(() {
        if (requests.length == 1) {
          return http.StreamedResponse(
            Stream.value(bytes.take(offset).toList()),
            200,
            headers: headers,
            contentLength: bytes.length,
          );
        }
        return http.StreamedResponse(
          Stream.value(bytes.skip(offset).toList()),
          206,
          headers: {
            ...headers,
            'content-range':
                'bytes $offset-${bytes.length - 1}/${bytes.length}',
          },
        );
      });
      await stars.install();
      expect(stars.state.value.error, isNull);
      expect(requests, hasLength(2));
      expect(requests.last.headers['range'], 'bytes=$offset-');
      expect(requests.last.headers['if-range'], '"v1"');
      expect(stars.state.value.systems, 1);
      expect((await db.position(37))?.starClass, 'N');
    },
  );

  test(
    'a new generation after interruption never gets spliced into the old gzip stream',
    () async {
      final stars = catalogue(
        () => requests.length == 1
            ? http.StreamedResponse(
                Stream.value([31, 139]),
                200,
                headers: {'last-modified': HttpDate.format(now)},
                contentLength: 900,
              )
            : ok(2),
      );
      await stars.install();
      expect(stars.state.value.error, isNotNull);
      expect(requests.last.headers['if-range'], HttpDate.format(now));
      expect(stars.state.value.installed, isFalse);
      expect(await db.position(2), isNull);
    },
  );

  List<int> largeDump() => gzip.encode(
    utf8.encode(
      [
        '[',
        for (var i = 1; i <= 56000; i++)
          '{"name":"Léon 🌍 n° $i","id64":$i,"coords":{"x":$i,"y":2,"z":1}}${i == 56000 ? '' : ','}',
        ']',
      ].join('\r\n'),
    ),
  );

  test(
    'resume twice from a saved gzip boundary across database restarts',
    () async {
      final bytes = largeDump();
      final headers = {
        'etag': '"file-a"',
        'last-modified': HttpDate.format(now),
      };
      var offset = 0;
      http.StreamedResponse respond() {
        return http.StreamedResponse(
          Stream.value(bytes.sublist(offset)),
          offset == 0 ? 200 : 206,
          contentLength: bytes.length - offset,
          headers: {
            ...headers,
            if (offset > 0)
              'content-range':
                  'bytes $offset-${bytes.length - 1}/${bytes.length}',
          },
        );
      }

      for (var i = 0; i < 2; i++) {
        final stars = catalogue(respond);
        await stars.load();
        final subscription = db.cellChanges.stream.listen((_) => stars.pause());
        await stars.install();
        await subscription.cancel();
        expect(stars.state.value.error, isNull);
        expect(stars.state.value.paused, isTrue);
        if (i > 0) expect(requests.last.headers['range'], 'bytes=$offset-');
        final stats = stars.state.value.stats!;
        expect(stats.receivedBytes, greaterThan(offset));
        expect(stats.receivedBytes, lessThan(bytes.length));
        expect(stats.processed, stats.added);
        offset = stats.receivedBytes;
        final path = db.databaseFile;
        await db.close();
        // A paused import from a development v5 or a released v6 survives.
        final previous = sqlite3.open(path.path);
        previous.execute('ALTER TABLE journal_read DROP COLUMN telepresence');
        previous.execute('ALTER TABLE journal_read DROP COLUMN res_drop');
        previous.execute('DROP TABLE station');
        previous.execute(
          'ALTER TABLE journal_read DROP COLUMN encounter_context',
        );
        previous.execute('ALTER TABLE journal_read DROP COLUMN station_types');
        previous.execute('ALTER TABLE journal_read DROP COLUMN station_drop');
        previous.execute('DROP TABLE res');
        previous.execute(
          'ALTER TABLE journal_read DROP COLUMN importer_version',
        );
        previous.execute(
          'ALTER TABLE journal_read DROP COLUMN full_read_started',
        );
        previous.execute('ALTER TABLE journal_read DROP COLUMN full_read_at');
        previous.execute(
          'ALTER TABLE commander_system ADD COLUMN non_body_count INTEGER',
        );
        previous.userVersion = i == 0 ? 5 : 6;
        previous.close();
        db = VisitedSystems(file: () => path);
      }

      final fresh = catalogue(respond);
      await fresh.load();
      expect(fresh.state.value.paused, isTrue);
      expect(
        fresh.state.value.progress,
        closeTo(offset / bytes.length, 0.00001),
      );
      expect(fresh.state.value.stats?.megabytesPerSecond, 0);
      await fresh.updateIfDue(force: true);
      expect(requests, hasLength(2));
      CatalogueStats? last;
      fresh.state.addListener(() {
        if (fresh.state.value.stats?.finishing == true) {
          last = fresh.state.value.stats;
        }
      });
      await fresh.resume();
      expect(requests, hasLength(3));
      expect(requests.last.headers['if-range'], '"file-a"');
      expect(requests.last.headers['range'], 'bytes=$offset-');
      expect(fresh.state.value.error, isNull);
      expect(fresh.state.value.paused, isFalse);
      expect(fresh.state.value.systems, 56000);
      expect(last?.processed, 56000);
      expect(last?.added, 56000);
      expect((await db.position(56000))?.name, 'Léon 🌍 n° 56000');
      final reader = sqlite3.open(
        db.databaseFile.path,
        mode: OpenMode.readOnly,
      );
      expect(reader.select('SELECT * FROM spansh_resume'), isEmpty);
      expect(
        reader
            .select('SELECT COUNT(*) AS n FROM system WHERE address != x')
            .single['n'],
        0,
      );
      reader.close();
    },
  );

  test(
    'a stopped update survives startup and can be discarded without losing systems',
    () async {
      final bytes = largeDump();
      final stars = catalogue(
        () => requests.length == 1
            ? ok(1)
            : http.StreamedResponse(
                Stream.value(bytes),
                200,
                contentLength: bytes.length,
                headers: {'last-modified': HttpDate.format(now)},
              ),
      );
      await stars.install();
      final initial = now;
      now = now.add(const Duration(days: 2));
      final subscription = db.cellChanges.stream.listen((_) => stars.pause());
      await stars.updateIfDue();
      await subscription.cancel();
      expect(stars.state.value.paused, isTrue);
      final fresh = catalogue(() => ok(3));
      await fresh.load();
      now = now.add(const Duration(days: 1));
      await fresh.updateIfDue();
      expect(requests, hasLength(2));
      expect(fresh.state.value.dumpOf, initial);
      await fresh.cancel();
      expect(fresh.state.value.paused, isFalse);
      expect(fresh.state.value.dumpOf, initial);
      expect(await db.position(10000), isNotNull);
    },
  );

  test('a changed nightly dump invalidates the paused position', () async {
    final bytes = largeDump();
    final stars = catalogue(
      () => requests.length == 1
          ? http.StreamedResponse(
              Stream.value(bytes),
              200,
              contentLength: bytes.length,
              headers: {'last-modified': HttpDate.format(now)},
            )
          : ok(70000),
    );
    final subscription = db.cellChanges.stream.listen((_) => stars.pause());
    await stars.install();
    await subscription.cancel();
    expect(stars.state.value.paused, isTrue);
    now = now.add(const Duration(days: 1));
    await stars.resume();
    expect(stars.state.value.paused, isFalse);
    expect(stars.state.value.error, contains('changed'));
    expect(stars.state.value.installed, isFalse);
    expect(await db.position(70000), isNull);
    expect(await db.position(10000), isNotNull);
  });

  test('the downloader respects Retry-After even for a manual retry', () async {
    final stars = catalogue(
      () => requests.length == 1
          ? http.StreamedResponse(
              const Stream.empty(),
              503,
              headers: {'retry-after': '120'},
            )
          : ok(1),
    );
    await stars.install();
    expect(stars.state.value.error, contains('503'));
    now = now.add(const Duration(seconds: 90));
    await stars.install();
    expect(requests, hasLength(1));
    now = now.add(const Duration(seconds: 31));
    await stars.install();
    expect(requests, hasLength(2));
    expect(stars.state.value.installed, isTrue);
  });

  test(
    'only one download runs and cancelling before the response leaves no metadata',
    () async {
      final response = Completer<http.StreamedResponse>();
      final sent = Completer<void>();
      final stars = catalogue(() {
        sent.complete();
        return response.future;
      });
      final first = stars.install();
      await sent.future;
      await stars.install();
      expect(requests, hasLength(1));
      stars.cancel();
      response.complete(ok(1));
      await first;
      expect(stars.state.value.task, StarCatalogueTask.idle);
      expect(stars.state.value.error, isNull);
      expect(stars.state.value.installed, isFalse);
    },
  );

  test('the writer commits before the download has finished', () async {
    final lines = [
      for (var i = 1; i <= 35000; i++)
        '{"name":"Test $i","id64":$i,"coords":{"x":1,"y":2,"z":3}}',
      '{"name":"Duplicate","id64":1,"coords":{"x":3,"y":2,"z":1}}',
      '{"name":"Missing address","coords":{"x":3,"y":2,"z":1}}',
    ];
    final bytes = gzip.encode(utf8.encode('[\n${lines.join(',\n')}\n]'));
    final firstCommit = db.cellChanges.stream.first;
    final running = Completer<CatalogueStats>();
    CatalogueStats? finishing;
    Stream<List<int>> delayedTail() async* {
      yield bytes.sublist(0, bytes.length - 16);
      await firstCommit.timeout(const Duration(seconds: 6));
      await running.future.timeout(const Duration(seconds: 6));
      yield bytes.sublist(bytes.length - 16);
    }

    final stars = catalogue(
      () => http.StreamedResponse(
        delayedTail(),
        200,
        contentLength: bytes.length,
        headers: {'last-modified': HttpDate.format(now)},
      ),
    );
    stars.state.addListener(() {
      final stats = stars.state.value.stats;
      if (stats == null) return;
      if (stats.finishing) {
        finishing = stats;
      } else if (stats.processed > 0 && !running.isCompleted) {
        running.complete(stats);
      }
    });
    await stars.install();
    expect(stars.state.value.error, isNull);
    final stats = await running.future;
    expect(stats.totalBytes, bytes.length);
    expect(stats.receivedBytes, bytes.length - 16);
    expect(stats.megabytesPerSecond, greaterThan(0));
    expect(stats.systemsPerSecond, greaterThan(0));
    expect(stats.processed, lessThan(35000));
    expect(finishing?.processed, 35001);
    expect(finishing?.added, 35000);
    expect(finishing?.receivedBytes, bytes.length);
    expect(stars.state.value.stats, isNull);
    expect(stars.state.value.systems, 35000);
  });

  test('invalid downloads retain the last successful catalogue date', () async {
    final previous = now;
    await catalogue(() => ok(1)).install();
    now = now.add(const Duration(days: 3));
    for (final body in ['[\n{}\n]', '[\n{"bad":\n]', '[\n]']) {
      final bytes = gzip.encode(utf8.encode(body));
      final stars = catalogue(
        () => http.StreamedResponse(
          Stream.value(bytes),
          200,
          contentLength: bytes.length,
          headers: {'last-modified': HttpDate.format(now)},
        ),
      );
      await stars.load();
      await stars.updateIfDue(force: true);
      expect(stars.state.value.error, isNotNull);
      expect(stars.state.value.dumpOf, previous);
      expect(stars.state.value.systems, 1);
    }
  });

  test('clients never request a dump', () async {
    final allowed = ExternalAccess.allowed;
    addTearDown(() => ExternalAccess.allowed = allowed);
    ExternalAccess.allowed = false;
    final stars = catalogue(() => ok(1));
    await stars.install();
    expect(requests, isEmpty);
    expect(stars.state.value.installed, isFalse);
  });
}
