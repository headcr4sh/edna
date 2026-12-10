import 'dart:convert';

import 'package:edna/debug/error_log.dart';
import 'package:edna/debug/log_store.dart';
import 'package:edna/debug/logging_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(() async {
    await LogStore.instance.reset();
    ErrorLog.instance.clear();
  });

  test('requests and answers are logged in the stream of the service, '
      'without secrets', () async {
    final client = LoggingClient(
      MockClient(
        (req) async => http.Response(
          '{"eventStatus":200,"access_token":"abc"}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final response = await client.post(
      Uri.parse('https://inara.cz/inapi/v1/?apiKey=SECRET1&x=1'),
      headers: {'Authorization': 'Bearer SECRET2'},
      body: jsonEncode({
        'header': {'APIkey': 'SECRET3', 'appName': 'E.D.N.A.'},
      }),
    );
    // The answer still reaches the caller.
    expect(response.body, contains('eventStatus'));

    final entries = await LogStore.instance.query(LogStream.inara);
    expect(entries, hasLength(2));
    final all = entries.map((e) => '${e.message}\n${e.detail}').join('\n');
    expect(all, isNot(contains('SECRET')));
    expect(all, isNot(contains('"abc"')));
    expect(all, contains('appName'));
    expect(all, contains('x=1'));
    expect(entries.first.message, startsWith('← 200 POST'));
    expect(entries.last.message, startsWith('→ POST'));
  });

  test('forms are redacted too', () {
    expect(
      LoggingClient.redactBody('grant_type=refresh_token&refresh_token=abc'),
      'grant_type=refresh_token&refresh_token=***',
    );
  });

  test('failures are logged and counted as errors', () async {
    final client = LoggingClient(
      MockClient((req) async => throw http.ClientException('offline')),
    );
    for (var i = 0; i < 3; i++) {
      await expectLater(
        client.get(Uri.parse('https://www.edsm.net/api-v1/systems')),
        throwsA(isA<http.ClientException>()),
      );
    }
    final entries = await LogStore.instance.query(LogStream.edsm);
    expect(entries.first.level, LogLevel.error);
    expect(ErrorLog.instance.records, hasLength(1));
    expect(ErrorLog.instance.records.single.count, 3);
  });

  test('errors naming an address with a key are redacted', () async {
    final client = LoggingClient(
      MockClient((req) async => throw http.ClientException('offline', req.url)),
    );
    await expectLater(
      client.get(
        Uri.parse(
          'https://www.edsm.net/api-commander-v1/get-credits'
          '?commanderName=Jameson&apiKey=SECRET',
        ),
      ),
      throwsA(isA<http.ClientException>()),
    );
    final entries = await LogStore.instance.query(LogStream.edsm);
    expect(entries.map((e) => e.message).join('\n'), isNot(contains('SECRET')));
    expect(ErrorLog.instance.records.single.message, isNot(contains('SECRET')));
    expect(ErrorLog.instance.records.single.message, contains('apiKey=***'));
    expect(
      LoggingClient.redactText('x, uri=https://a.b/c?apiKey=k1&name=n'),
      'x, uri=https://a.b/c?apiKey=***&name=n',
    );
  });

  test('hosts are told apart', () {
    expect(LogStream.ofHost('www.edsm.net'), LogStream.edsm);
    expect(LogStream.ofHost('eddn.edcd.io'), LogStream.eddn);
    expect(LogStream.ofHost('companion.orerve.net'), LogStream.frontier);
    expect(LogStream.ofHost('cms.zaonce.net'), LogStream.galnet);
    expect(LogStream.ofHost('evil-inara.cz.example'), LogStream.other);
  });
}
