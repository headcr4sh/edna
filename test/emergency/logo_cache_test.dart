import 'dart:convert' show jsonDecode;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/emergency/logo_cache.dart';
import 'package:edna/emergency/logo_server.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
final _png2 = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 4, 5, 6]);

void main() {
  late Directory dir;
  late List<http.Request> asked;
  late DateTime now;
  late http.Response Function(http.Request) answer;
  final rats = emergencyServices.first;

  LogoCache cache() => LogoCache(
    directory: () => Directory('${dir.path}/logos'),
    client: MockClient((request) async {
      asked.add(request);
      return answer(request);
    }),
    now: () => now,
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_logos');
    asked = [];
    now = DateTime.utc(3312, 1, 1, 12);
    answer = (_) => http.Response.bytes(
      _png,
      200,
      headers: {'content-type': 'image/png', 'etag': '"v1"'},
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('keeps a logo for a day, then asks with its ETag', () async {
    expect(await cache().logo(rats), _png);
    expect(asked.single.url, rats.logo);
    expect(asked.single.headers.containsKey('If-None-Match'), isFalse);
    expect(asked.single.headers['User-Agent'], ednaUserAgent);

    // Within the day, also after a restart: from disk, nobody asked.
    now = now.add(const Duration(hours: 23));
    expect(await cache().logo(rats), _png);
    expect(asked, hasLength(1));

    // A day later: asked whether it changed; it did not.
    now = now.add(const Duration(hours: 2));
    answer = (_) => http.Response('', 304);
    expect(await cache().logo(rats), _png);
    expect(asked, hasLength(2));
    expect(asked.last.headers['If-None-Match'], '"v1"');
    // ... which renews the day.
    now = now.add(const Duration(hours: 12));
    expect(await cache().logo(rats), _png);
    expect(asked, hasLength(2));

    // Another day later it changed: downloaded again, with its new ETag.
    now = now.add(const Duration(hours: 13));
    answer = (_) => http.Response.bytes(
      _png2,
      200,
      headers: {'content-type': 'image/png', 'etag': '"v2"'},
    );
    expect(await cache().logo(rats), _png2);
    final meta = jsonDecode(
      File('${dir.path}/logos/fuelRats.json').readAsStringSync(),
    );
    expect(meta['etag'], '"v2"');
  });

  test('keeps the old logo while the website does not answer', () async {
    final c = cache();
    expect(await c.logo(rats), _png);
    now = now.add(const Duration(days: 2));
    answer = (_) => http.Response('suspended', 403);
    expect(await c.logo(rats), _png);
    expect(asked, hasLength(2));
    // Not asked again right away.
    expect(await c.logo(rats), _png);
    expect(asked, hasLength(2));
  });

  test('has nothing for a website which never answered', () async {
    answer = (_) =>
        http.Response('<html>', 200, headers: {'content-type': 'text/html'});
    expect(await cache().logo(rats), isNull);
    expect(File('${dir.path}/logos/fuelRats.img').existsSync(), isFalse);
  });

  test('asks no website without external access, keeps what it has', () async {
    expect(await cache().logo(rats), _png);
    addTearDown(() => ExternalAccess.allowed = true);
    ExternalAccess.allowed = false;
    now = now.add(const Duration(days: 2));
    expect(await cache().logo(rats), _png);
    expect(await cache().logo(emergencyServices.last), isNull);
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
    expect(await c.logo(rats), _png);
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
      if (!await serveEmergencyLogo(request, paired: () => paired, cache: c)) {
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

    expect((await http.get(Uri.parse('$base/nobody'))).statusCode, 404);
    answer = (_) => http.Response('', 500);
    expect((await http.get(Uri.parse('$base/hullSeals'))).statusCode, 502);

    paired = false;
    final refused = await http.get(Uri.parse('$base/fuelRats'));
    expect(refused.statusCode, 403);
    expect(refused.bodyBytes, isEmpty);
  });
}
