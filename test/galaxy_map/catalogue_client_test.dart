import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:edna/galaxy_map/catalogue_client.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  late HttpServer server;
  late CatalogueClient client;
  late Uri url;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    url = Uri.http('127.0.0.1:${server.port}', '/systems.json.gz');
    client = CatalogueClient();
    addTearDown(client.close);
  });

  test('preserves headers and bytes across repeated consumer pauses', () async {
    final bytes = Uint8List(3 * 1024 * 1024 + 19);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = i ^ (i >> 8) ^ (i >> 16);
    }
    server.listen((request) async {
      expect(request.uri.path, url.path);
      expect(request.headers.value('user-agent'), ednaUserAgent);
      expect(request.headers.value('accept-encoding'), 'identity');
      request.response
        ..headers.set('etag', '"dump"')
        ..contentLength = bytes.length
        ..add(bytes);
      await request.response.close();
    });
    final response = await client.send(
      http.Request('GET', url)
        ..headers['User-Agent'] = ednaUserAgent
        ..headers['Accept-Encoding'] = 'identity',
    );
    expect(response.statusCode, 200);
    expect(response.headers['etag'], '"dump"');
    expect(response.contentLength, bytes.length);
    final received = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      received.add(chunk);
      await Future<void>.delayed(Duration.zero);
    }
    expect(received.takeBytes(), orderedEquals(bytes));
  });

  test('close interrupts a request waiting for headers', () async {
    final started = Completer<void>();
    server.listen((_) => started.complete());
    final pending = client.send(http.Request('GET', url));
    await started.future;
    client.close();
    await expectLater(pending, throwsA(isA<http.ClientException>()));
  });

  test('close interrupts a download stalled mid-body', () async {
    server.listen((request) async {
      request.response
        ..contentLength = 4 * 1024 * 1024
        ..add(Uint8List(512 * 1024));
      await request.response.flush();
    });
    final response = await client.send(http.Request('GET', url));
    var started = false;
    final reading = response.stream.forEach((_) {
      if (started) return;
      started = true;
      client.close();
    });
    await expectLater(reading, throwsA(isA<http.ClientException>()));
    expect(started, isTrue);
  });

  test('a truncated body allows a subsequent range request', () async {
    server.listen((request) async {
      if (request.headers.value('range') == null) {
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.write('HTTP/1.1 200 OK\r\nContent-Length: 6\r\n\r\nabc');
        await socket.close();
        socket.destroy();
        return;
      }
      expect(request.headers.value('range'), 'bytes=3-');
      expect(request.headers.value('if-range'), '"dump"');
      request.response
        ..statusCode = 206
        ..headers.set('content-range', 'bytes 3-5/6')
        ..write('def');
      await request.response.close();
    });
    final first = await client.send(http.Request('GET', url));
    final received = BytesBuilder();
    await expectLater(
      first.stream.forEach(received.add),
      throwsA(isA<http.ClientException>()),
    );
    expect(received.takeBytes(), 'abc'.codeUnits);
    final next = await client.send(
      http.Request('GET', url)
        ..headers['Range'] = 'bytes=3-'
        ..headers['If-Range'] = '"dump"',
    );
    expect(next.statusCode, 206);
    expect(next.headers['content-range'], 'bytes 3-5/6');
    expect(await next.stream.bytesToString(), 'def');
  });
}
