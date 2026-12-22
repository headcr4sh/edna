import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:edna/network/response_cache.dart' show ResponseCache;

/// A cache of the test run, with a clock of its own: answers grow old when
/// the test says so, however slowly the machine runs it.
class _Caches {
  _Caches()
    : directory = Directory.systemTemp.createTempSync(
        'edna_response_cache_test',
      );

  static const Duration ttl = Duration(minutes: 10);

  final Directory directory;
  DateTime now = DateTime(2026, 12, 14);

  ResponseCache of(final String table) => ResponseCache(
    file: () => File('${directory.path}/$table.db'),
    table: table,
    maxAge: ttl,
    clock: () => now,
  );

  /// Lets what was stored before grow too old.
  Future<void> growOld() async =>
      now = now.add(ttl + const Duration(seconds: 1));

  void dispose() => directory.deleteSync(recursive: true);
}

void main() {
  late _Caches caches;

  setUp(() => caches = _Caches());
  tearDown(() => caches.dispose());

  test('an answer comes back until it has grown old', () async {
    final cache = caches.of('answers');
    await cache.write('https://example.test/one', <String, Object?>{
      'commander': 'Hull Serena',
    });

    expect(await cache.read('https://example.test/one'), <String, Object?>{
      'commander': 'Hull Serena',
    });

    await caches.growOld();
    expect(
      await cache.read('https://example.test/one'),
      isNull,
      reason: 'an answer which is too old is not believed any longer',
    );

    // And what was never there is answered without a word.
    expect(await cache.read('https://example.test/nothing'), isNull);
  });

  test('answers survive an instance and a run', () async {
    await caches.of('answers').write('one', <String, Object?>{'a': 1});

    // What a run stored, the next one reads out of the same file.
    expect(await caches.of('answers').read('one'), <String, Object?>{'a': 1});
  });

  test('caches in one file do not get in each others way', () async {
    final frontier = caches.of('frontier_response');
    final inara = caches.of('inara_response');

    await frontier.write(
      'https://companion.orerve.net/profile',
      <String, Object?>{'commander': 'Hull Serena'},
    );
    await inara.write('getCommanderProfile:{}', <String, Object?>{
      'eventStatus': 200,
    });

    expect(await inara.read('https://companion.orerve.net/profile'), isNull);
    expect(await frontier.read('getCommanderProfile:{}'), isNull);
    expect(await frontier.keys(), <String>[
      'https://companion.orerve.net/profile',
    ]);
    expect(await inara.keys(), <String>['getCommanderProfile:{}']);
  });

  test('every answer is thrown away at once', () async {
    final cache = caches.of('answers');
    await cache.write('one', <String, Object?>{'a': 1});
    await cache.clear();

    expect(await cache.read('one'), isNull);
    expect(await cache.keys(), isEmpty);
  });

  test('a cache of an older version of E.D.N.A. is replaced', () async {
    // How the file of `FrontierCache` looked before this table was shared:
    // another version of the file and a column of its own. What it holds is
    // fetched again, so nothing has to be moved over.
    final file = File('${caches.directory.path}/frontier_response.db');
    sqfliteFfiInit();
    final old = await databaseFactoryFfi.openDatabase(
      file.path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (final db, final _) => db.execute(
          'CREATE TABLE frontier_response ('
          'url TEXT PRIMARY KEY, body TEXT NOT NULL, '
          'fetched_at INTEGER NOT NULL)',
        ),
      ),
    );
    await old.insert('frontier_response', <String, Object?>{
      'url': 'https://companion.orerve.net/profile',
      'body': '{"commander":"Hull Serena"}',
      'fetched_at': DateTime.now().millisecondsSinceEpoch,
    });
    await old.close();

    final cache = caches.of('frontier_response');
    expect(
      await cache.read('https://companion.orerve.net/profile'),
      isNull,
      reason: 'the answers of the old table are gone with it',
    );

    await cache.write('https://companion.orerve.net/profile', <String, Object?>{
      'commander': 'Hull Serena',
    });
    expect(
      await cache.read('https://companion.orerve.net/profile'),
      <String, Object?>{'commander': 'Hull Serena'},
    );
  });

  test(
    'a cache which cannot be opened stays empty without complaining',
    () async {
      final cache = ResponseCache(
        file: () => File('${caches.directory.path}/does/not/exist.db'),
        maxAge: _Caches.ttl,
      );

      expect(await cache.read('https://example.test/one'), isNull);
      await cache.write('https://example.test/one', <String, Object?>{'a': 1});
      expect(
        await cache.keys(),
        <String>['https://example.test/one'],
        reason:
            'what cannot be stored is kept for as long as the instance lives, so '
            'that it is not lost for nothing',
      );
    },
  );

  test('answers older than keepFor are deleted, younger ones kept', () async {
    var now = DateTime(2026, 12, 10);
    ResponseCache open() => ResponseCache(
      file: () => File('${caches.directory.path}/kept.db'),
      maxAge: const Duration(hours: 1),
      keepFor: const Duration(days: 30),
      clock: () => now,
    );
    var cache = open();
    await cache.write('old', <String, Object?>{'a': 1});
    now = now.add(const Duration(days: 20));
    await cache.write('young', <String, Object?>{'b': 2});
    await cache.close();

    // Opened again 31 days after the first answer: that one goes.
    now = now.add(const Duration(days: 11));
    cache = open();
    expect(await cache.keys(), <String>['young']);
    expect(
      await cache.read('young', maxAge: const Duration(days: 365)),
      <String, Object?>{'b': 2},
    );
    await cache.close();
  });

  test('requests made at once share one connection', () async {
    final cache = caches.of('shared');
    await Future.wait([
      for (var i = 0; i < 5; i++) cache.write('k$i', <String, Object?>{'i': i}),
    ]);
    expect((await cache.keys()).length, 5);
    await cache.close();
  });

  test('tells how much is kept, and forgets what earlier runs kept', () async {
    final file = File('${caches.directory.path}/answers.db');
    final unused = caches.of('answers');
    expect(await unused.usage(), (entries: 0, bytes: 0));
    expect(file.existsSync(), isFalse, reason: 'none is made to look');

    final before = caches.of('answers');
    await before.write('a', <String, Object?>{'x': 'é'});
    await before.refuse('b', 404);
    expect(await before.usage(), (
      entries: 2,
      bytes:
          'a'.length +
          '{"x":"é"}'.length +
          1 +
          'refused:b{"status":404}'.length,
    ));
    await before.close();

    final next = caches.of('answers');
    await next.clear();
    await next.clear(unused: true);
    expect(await next.usage(), (entries: 0, bytes: 0));
    expect(await next.refusal('b'), isNull);
    await next.close();
  });
}
