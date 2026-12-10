import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' show join;

import 'package:edna/frontier/frontier_cache.dart'
    show
        FrontierCache,
        ednaFrontierCacheFile,
        frontierCacheFile,
        frontierCacheTtl;

void main() {
  const String url = 'https://auth.frontierstore.net/me';
  late Directory dir;

  setUp(() async {
    // The file of the player is not touched by these tests, and every test
    // starts with an empty cache of its own.
    dir = Directory.systemTemp.createTempSync('edna_frontier_cache_');
    frontierCacheFile = () => File(join(dir.path, 'frontier_cache.db'));
    await FrontierCache().close();
    addTearDown(() async {
      await FrontierCache().close();
      frontierCacheFile = ednaFrontierCacheFile;
      dir.deleteSync(recursive: true);
    });
  });

  test('an answer comes back and so does it outlive this run', () async {
    await FrontierCache().write(url, <String, Object?>{'firstname': 'Hull'});

    expect(await FrontierCache().read(url), <String, Object?>{
      'firstname': 'Hull',
    });
    expect(await FrontierCache().keys(), <String>[url]);
    expect(
      await FrontierCache().read('https://api.frontierstore.net/other'),
      isNull,
    );

    // The same file after the app was closed and opened again.
    await FrontierCache().close();
    expect(await FrontierCache().read(url), containsPair('firstname', 'Hull'));
  });

  test('an answer which ran out is not believed any longer', () async {
    await FrontierCache().write(url, <String, Object?>{'firstname': 'Hull'});

    // Nothing is kept longer than [frontierCacheTtl] - the interval the refresh
    // of `FrontierAuth` runs at - and nothing written just now is older.
    expect(frontierCacheTtl, const Duration(minutes: 30));
    expect(await FrontierCache().read(url), isNotNull);
    expect(await FrontierCache().read(url, maxAge: Duration.zero), isNull);
  });

  test('a fresh answer of the same address replaces the old one', () async {
    await FrontierCache().write(url, <String, Object?>{'firstname': 'Old'});
    await FrontierCache().write(url, <String, Object?>{'firstname': 'New'});

    expect(await FrontierCache().read(url), containsPair('firstname', 'New'));
    expect(await FrontierCache().keys(), <String>[url]);
  });

  test('logging out throws every answer away', () async {
    await FrontierCache().write(url, <String, Object?>{'firstname': 'Hull'});

    await FrontierCache().clear();

    expect(await FrontierCache().read(url), isNull);
    expect(await FrontierCache().keys(), isEmpty);
  });

  test(
    'a cache which cannot be opened stays empty without complaining',
    () async {
      // A directory where the file of the cache belongs, nothing can be opened.
      frontierCacheFile = () => File(dir.path);

      expect(await FrontierCache().read(url), isNull);
      expect(await FrontierCache().keys(), isEmpty);
      await FrontierCache().write(url, <String, Object?>{'firstname': 'Hull'});
    },
  );
}
