import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/response_cache.dart' show Refused, isRefusal;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// How E.D.N.A. asks services for data, whichever they are; their limits
/// are tested in `test/network/rate_limiter_test.dart`.
void main() {
  test('the same question asked twice at once is sent once', () async {
    var asked = 0;
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async {
        asked++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return {'n': asked};
      },
    );
    final answers = await Future.wait([
      data.get(DataKind.spanshSystems, {'a': 1}),
      data.get(DataKind.spanshSystems, {'a': 1}),
      data.get(DataKind.spanshSystems, {'a': 2}),
    ]);
    expect(asked, 2);
    expect(answers[0], answers[1]);
  });

  test('errors name the host, never the address with its key', () async {
    final fetchers = DirectFetchers(
      client: MockClient(
        (request) async =>
            throw http.ClientException('Connection refused', request.url),
      ),
      minGap: Duration.zero,
    );
    for (final kind in [DataKind.edsmSystem, DataKind.spanshStations]) {
      final error = await fetchers
          .fetch(kind, {'name': 'Sol'})
          .then<Object?>((_) => null, onError: (final Object e) => e);
      expect(error, isA<http.ClientException>());
      expect((error! as http.ClientException).uri, isNull);
      expect('$error', isNot(contains('?')));
      expect('$error', contains('Connection refused'));
    }
  });

  group('refusals', () {
    test('are 4xx, but for a timeout and too many requests', () {
      for (final status in [400, 401, 403, 404, 410, 422]) {
        expect(isRefusal(status), isTrue, reason: '$status');
      }
      for (final status in [200, 204, 304, 408, 429, 500, 503]) {
        expect(isRefusal(status), isFalse, reason: '$status');
      }
    });

    test('are kept like answers: the source is not asked again', () async {
      var asked = 0;
      final fetchers = DirectFetchers(
        client: MockClient((request) async {
          asked++;
          return http.Response('no', 400);
        }),
        minGap: Duration.zero,
      );
      final data = RemoteData(persist: false, direct: fetchers.fetch);
      for (var i = 0; i < 3; i++) {
        await expectLater(
          data.get(DataKind.edsmSystem, {'name': 'Nowhere'}),
          throwsA(isA<Refused>().having((e) => e.status, 'status', 400)),
        );
      }
      expect(asked, 1);
    });

    test('a failure which is no refusal is asked again', () async {
      var asked = 0;
      final data = RemoteData(
        persist: false,
        direct: (kind, params) async {
          asked++;
          throw http.ClientException('www.edsm.net answered 503');
        },
      );
      for (var i = 0; i < 2; i++) {
        await expectLater(
          data.get(DataKind.edsmSystem, {'name': 'Sol'}),
          throwsA(isA<http.ClientException>()),
        );
      }
      expect(asked, 2);
    });
  });
}
