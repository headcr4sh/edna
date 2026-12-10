import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:edna/ed_server_status/ed_server_status.dart';
import 'package:edna/version.dart' show ednaUserAgent;

void main() {
  test('names itself and keeps the pause Frontier asks for', () async {
    final agents = <String?>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      agents.add(request.headers.value('user-agent'));
      request.response
        ..statusCode = 429
        ..headers.set('retry-after', '600');
      await request.response.close();
    });
    final url = 'http://${server.address.address}:${server.port}/';
    final status = ServerStatus();

    status.refresh(url: url);
    for (var i = 0; i < 400 && status.lastRefreshed == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(agents, [ednaUserAgent]);
    expect(status.backoff.waiting, isTrue);

    // Within the pause, Frontier is not asked.
    status.refresh(url: url);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(agents, hasLength(1));
  });
}
