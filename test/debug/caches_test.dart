import 'dart:io' show Directory, File;

import 'package:edna/debug/caches.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmCache;
import 'package:edna/network/response_cache.dart'
    show
        ednaCacheDirectory,
        ednaDataFile,
        mobileCacheDirectory,
        mobileDataDirectory;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clearing every cache leaves the data of the player alone', () async {
    final dir = Directory.systemTemp.createTempSync('edna_caches');
    addTearDown(() => dir.deleteSync(recursive: true));
    mobileDataDirectory = '${dir.path}/data';
    mobileCacheDirectory = '${dir.path}/cache';
    addTearDown(() => mobileDataDirectory = mobileCacheDirectory = null);
    final own = [
      for (final name in ['galaxy.db', 'commanders.db', 'bookmarks.json'])
        ednaDataFile(name)..createSync(recursive: true),
      File('${ednaCacheDirectory('frontier').path}/visited_stars.json')
        ..createSync(recursive: true),
    ];
    final image = File('${ednaCacheDirectory('images').path}/galnet/a.img')
      ..createSync(recursive: true)
      ..writeAsStringSync('image');
    await EdsmCache().write('bodies:sol', {'name': 'Sol'});
    addTearDown(EdsmCache().close);

    final caches = {for (final c in appCaches()) c.id: c};
    expect((await caches['edsm']!.usage()).entries, 1);
    expect(await caches['images']!.usage(), (entries: 1, bytes: 5));

    for (final c in caches.values) {
      await c.clear();
      expect(await c.usage(), (entries: 0, bytes: 0), reason: c.id);
    }
    expect(image.existsSync(), isFalse);
    expect(own.every((f) => f.existsSync()), isTrue);
  });
}
