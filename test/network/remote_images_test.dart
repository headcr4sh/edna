import 'dart:async' show Completer;
import 'dart:convert' show jsonDecode;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/host_environment.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/response_cache.dart';
import 'package:edna/network/remote_image_server.dart';
import 'package:edna/network/remote_images.dart';
import 'package:edna/news/news.dart' show galnetImage, galnetImageAt;
import 'package:edna/version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' show join;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
final _png2 = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 4, 5, 6]);

void main() {
  late Directory dir;
  late List<http.Request> asked;
  late DateTime now;
  late http.Response Function(http.Request) answer;
  final rats = emergencyServices.first.logoImage;
  final seals = emergencyServices.last.logoImage;

  RemoteImages cache() => RemoteImages(
    directory: () => Directory('${dir.path}/images'),
    client: MockClient((request) async {
      asked.add(request);
      return answer(request);
    }),
    now: () => now,
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_images');
    asked = [];
    now = DateTime.utc(3312, 1, 1, 12);
    answer = (_) => http.Response.bytes(
      _png,
      200,
      headers: {'content-type': 'image/png', 'etag': '"v1"'},
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('cleared: nothing kept, failures asked again, but no website which '
      'asked to wait', () async {
    final images = cache();
    expect(await images.usage(), (entries: 0, bytes: 0));
    await images.image(rats);
    final usage = await images.usage();
    expect(usage.entries, 1);
    expect(usage.bytes, greaterThan(_png.length));

    await images.clear();
    expect(await images.usage(), (entries: 0, bytes: 0));

    answer = (r) => http.Response('', r.url == rats.source ? 500 : 429);
    expect(await images.image(rats), isNull);
    expect(await images.image(seals), isNull);
    asked.clear();
    await images.clear();
    await images.image(rats);
    await images.image(seals);
    expect(asked.map((r) => r.url), [rats.source]);
  });

  test('keeps a logo for a day, then asks with its ETag', () async {
    expect(await cache().image(rats), _png);
    expect(asked.single.url, rats.source);
    expect(asked.single.headers.containsKey('If-None-Match'), isFalse);
    expect(asked.single.headers['User-Agent'], ednaUserAgent);

    // Within the day, also after a restart: from disk, nobody asked.
    now = now.add(const Duration(hours: 23));
    expect(await cache().image(rats), _png);
    expect(asked, hasLength(1));

    // A day later: asked whether it changed; it did not.
    now = now.add(const Duration(hours: 2));
    answer = (_) => http.Response('', 304);
    expect(await cache().image(rats), _png);
    expect(asked, hasLength(2));
    expect(asked.last.headers['If-None-Match'], '"v1"');
    // ... which renews the day.
    now = now.add(const Duration(hours: 12));
    expect(await cache().image(rats), _png);
    expect(asked, hasLength(2));

    // Another day later it changed: downloaded again, with its new ETag.
    now = now.add(const Duration(hours: 13));
    answer = (_) => http.Response.bytes(
      _png2,
      200,
      headers: {'content-type': 'image/png', 'etag': '"v2"'},
    );
    expect(await cache().image(rats), _png2);
    final meta = jsonDecode(
      File(
        '${dir.path}/images/emergency/logos/fuelRats.json',
      ).readAsStringSync(),
    );
    expect(meta['etag'], '"v2"');
  });

  test('shows an outdated image at once and renews it behind', () async {
    final c = cache();
    expect(await c.image(rats, keptFirst: true), _png);
    now = now.add(const Duration(days: 2));
    final website = Completer<void>();
    var requests = 0;
    final slow = RemoteImages(
      directory: () => Directory('${dir.path}/images'),
      client: MockClient((request) async {
        requests++;
        await website.future;
        return http.Response.bytes(_png2, 200);
      }),
      now: () => now,
    );
    // The website has not answered yet; it is asked only once.
    expect(await slow.image(rats, keptFirst: true), _png);
    expect(await slow.image(rats, keptFirst: true), _png);
    final renewed = slow.image(rats);
    website.complete();
    expect(await renewed, _png2);
    expect(await slow.image(rats, keptFirst: true), _png2);
    expect(requests, 1);
  });

  test('keeps the old logo while the website does not answer', () async {
    final c = cache();
    expect(await c.image(rats), _png);
    now = now.add(const Duration(days: 2));
    answer = (_) => http.Response('suspended', 403);
    expect(await c.image(rats), _png);
    expect(asked, hasLength(2));
    // Not asked again right away.
    expect(await c.image(rats), _png);
    expect(asked, hasLength(2));
  });

  test('has nothing for a website which never answered', () async {
    answer = (_) =>
        http.Response('<html>', 200, headers: {'content-type': 'text/html'});
    expect(await cache().image(rats), isNull);
    expect(
      File('${dir.path}/images/emergency/logos/fuelRats.img').existsSync(),
      isFalse,
    );
  });

  test('asks no website without external access, keeps what it has', () async {
    expect(await cache().image(rats), _png);
    addTearDown(() => ExternalAccess.allowed = true);
    ExternalAccess.allowed = false;
    now = now.add(const Duration(days: 2));
    expect(await cache().image(rats), _png);
    expect(await cache().image(seals), isNull);
    expect(asked, hasLength(1));
  });

  test('a client asks its server, never the website', () async {
    addTearDown(() => ExternalAccess.allowed = true);
    ExternalAccess.allowed = false;
    final c = cache()
      ..useServer(
        Uri.parse('https://192.168.1.2:7500'),
        MockClient((request) async {
          asked.add(request);
          return answer(request);
        }),
      );
    expect(await c.image(rats), _png);
    expect(
      asked.single.url.toString(),
      'https://192.168.1.2:7500/emergency/logos/fuelRats',
    );
    expect(asked.single.headers['User-Agent'], ednaUserAgent);
  });

  test('the server hands paired clients the logos to keep for a day', () async {
    final c = cache();
    var paired = true;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (!await serveRemoteImage(request, paired: () => paired, cache: c)) {
        request.response.statusCode = 418;
        await request.response.close();
      }
    });
    addTearDown(server.close);
    final base = 'http://127.0.0.1:${server.port}/emergency/logos';
    final first = await http.get(Uri.parse('$base/fuelRats'));
    expect(first.statusCode, 200);
    expect(first.bodyBytes, _png);
    expect(first.headers['content-type'], 'image/png');
    expect(first.headers['cache-control'], 'private, max-age=86400');
    final etag = first.headers['etag']!;

    final again = await http.get(
      Uri.parse('$base/fuelRats'),
      headers: {'If-None-Match': etag},
    );
    expect(again.statusCode, 304);
    expect(again.bodyBytes, isEmpty);

    // Not an image of the server: left to the others.
    expect((await http.get(Uri.parse('$base/nobody'))).statusCode, 418);
    answer = (_) => http.Response('', 500);
    expect((await http.get(Uri.parse('$base/hullSeals'))).statusCode, 502);

    paired = false;
    final refused = await http.get(Uri.parse('$base/fuelRats'));
    expect(refused.statusCode, 403);
    expect(refused.bodyBytes, isEmpty);
  });

  group('Galnet images', () {
    test('only names of letters, digits and _ make an image', () {
      final map = galnetImage('NewsImage_thargoids3')!;
      expect(map.path, '/galnet/images/NewsImage_thargoids3');
      expect(
        map.source.toString(),
        'https://hosting.zaonce.net/elite-dangerous/galnet/NewsImage_thargoids3.png',
      );
      expect(map.maxAge, isNull);
      expect(galnetImage('../secrets'), isNull);
      expect(galnetImage(''), isNull);
      expect(galnetImageAt('/galnet/images/a%2Fb'), isNull);
      expect(galnetImageAt('/galnet/images/NewsImageMap'), isNotNull);
    });

    test('are kept for good, also sent as octet-stream', () async {
      final image = galnetImage('NewsImageMap')!;
      answer = (_) => http.Response.bytes(
        _png,
        200,
        headers: {'content-type': 'binary/octet-stream'},
      );
      expect(await cache().image(image), _png);
      now = now.add(const Duration(days: 3650));
      expect(await cache().image(image), _png);
      expect(asked, hasLength(1));
      expect(
        File('${dir.path}/images/galnet/images/NewsImageMap.img').existsSync(),
        isTrue,
      );
    });

    test('the server tells clients to keep them for good', () async {
      final c = cache();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        if (!await serveRemoteImage(request, paired: () => true, cache: c)) {
          request.response.statusCode = 418;
          await request.response.close();
        }
      });
      addTearDown(server.close);
      final base = 'http://127.0.0.1:${server.port}/galnet/images';
      final first = await http.get(Uri.parse('$base/NewsImageMap'));
      expect(first.statusCode, 200);
      expect(first.headers['content-type'], 'image/png');
      expect(
        first.headers['cache-control'],
        'private, max-age=31536000, immutable',
      );
      expect((await http.get(Uri.parse('$base/no.png'))).statusCode, 418);
    });
  });

  test('on Linux, images are kept in the cache directory of XDG', () {
    final mobileData = mobileDataDirectory;
    final mobileCache = mobileCacheDirectory;
    final variables = HostEnvironment.variables;
    addTearDown(() {
      mobileDataDirectory = mobileData;
      mobileCacheDirectory = mobileCache;
      HostEnvironment.variables = variables;
    });
    mobileDataDirectory = null;
    mobileCacheDirectory = null;
    HostEnvironment.variables = () => {'HOME': '/home/cmdr'};
    expect(
      ednaCacheDirectory('images').path,
      join('/home/cmdr', '.cache', 'edna', 'images'),
    );
    HostEnvironment.variables = () => {
      'HOME': '/home/cmdr',
      'XDG_CACHE_HOME': '/var/cache/cmdr',
    };
    expect(
      ednaCacheDirectory('images').path,
      join('/var/cache/cmdr', 'edna', 'images'),
    );
    // A relative one is to be ignored.
    HostEnvironment.variables = () => {
      'HOME': '/home/cmdr',
      'XDG_CACHE_HOME': 'cache',
    };
    expect(
      ednaCacheDirectory('images').path,
      join('/home/cmdr', '.cache', 'edna', 'images'),
    );
  }, skip: !Platform.isLinux);
}
