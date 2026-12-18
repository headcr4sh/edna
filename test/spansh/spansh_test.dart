import 'dart:convert';

import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
import 'package:fake_async/fake_async.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

DirectFetchers fetchers(
  final Future<http.Response> Function(http.Request) handler,
  final List<http.Request> seen,
) => DirectFetchers(
  client: MockClient((request) {
    seen.add(request);
    return handler(request);
  }),
  spanshPollInterval: const Duration(milliseconds: 1),
  spanshJobTimeout: const Duration(milliseconds: 200),
  minGap: Duration.zero,
);

void main() {
  tearDown(() => ExternalAccess.allowed = true);

  test('colonies are asked for only while the player allows it', () async {
    var allowed = false;
    final seen = <http.Request>[];
    final f = DirectFetchers(
      client: MockClient((request) async {
        seen.add(request);
        return http.Response(
          jsonEncode({
            'count': 1,
            'results': [
              {
                'name': 'Colony',
                'distance': 1,
                'stations': [
                  {'name': 'Port'},
                ],
              },
            ],
          }),
          200,
        );
      }),
      minGap: Duration.zero,
      coloniesAllowed: () => allowed,
    );
    const colonies = {
      'filters': {
        'is_colonised': {'value': true},
      },
      'reference_coords': {'x': 0, 'y': 0, 'z': 0},
    };
    await expectLater(
      f.fetch(DataKind.spanshSystems, colonies),
      throwsA(isA<StateError>()),
    );
    expect(seen, isEmpty);
    // Scoopable stars are no colonisation data.
    await f.fetch(DataKind.spanshSystems, {'filters': <String, Object?>{}});
    expect(seen, hasLength(1));
    allowed = true;
    final data = await f.fetch(DataKind.spanshSystems, colonies);
    expect(seen, hasLength(2));
    expect(data, {
      'results': [
        {'name': 'Colony', 'distance': 1},
      ],
    }, reason: 'the stations are not kept');
  });

  test(
    'station search is a JSON POST to Spansh without personal data',
    () async {
      final seen = <http.Request>[];
      final f = fetchers(
        (_) async => http.Response(
          jsonEncode({
            'count': 1,
            'results': [
              {'name': 'Abraham Lincoln'},
            ],
          }),
          200,
        ),
        seen,
      );
      final body = {
        'filters': {
          'services': [
            {'name': 'UnderworldContact'},
          ],
        },
        'size': 5,
        'reference_system': 'Sol',
      };
      final data = await f.fetch(DataKind.spanshStations, body) as Map;
      expect(seen.single.method, 'POST');
      expect(
        seen.single.url,
        Uri.parse('https://spansh.co.uk/api/stations/search'),
      );
      expect(
        seen.single.headers['Content-Type'],
        startsWith('application/json'),
      );
      expect(jsonDecode(seen.single.body), body);
      expect(seen.single.headers['User-Agent'], startsWith('E.D.N.A./'));
      expect(seen.single.headers.values.join(), isNot(contains('@')));
      expect((data['results'] as List).single['name'], 'Abraham Lincoln');
    },
  );

  test('system search uses its own endpoint', () async {
    final seen = <http.Request>[];
    await fetchers(
      (_) async => http.Response('{"results":[]}', 200),
      seen,
    ).fetch(DataKind.spanshSystems, {'filters': {}});
    expect(seen.single.url.path, '/api/systems/search');
  });

  test('a route job is started and polled until it has a result', () async {
    final seen = <http.Request>[];
    var polls = 0;
    final f = fetchers((request) async {
      if (request.method == 'POST') {
        return http.Response('{"job":"J1","status":"queued"}', 202);
      }
      polls++;
      return http.Response(
        polls < 3
            ? '{"job":"J1","status":"queued"}'
            : '{"job":"J1","status":"ok","result":{"distance":42}}',
        200,
      );
    }, seen);
    final result = await f.fetch(DataKind.spanshRoute, {
      'route': 'neutron',
      'form': {'from': 'Sol', 'to': 'Colonia', 'range': 30, 'efficiency': 60},
    });
    expect(result, {'distance': 42});
    expect(polls, 3);
    expect(seen.first.url.path, '/api/route');
    expect(seen.first.bodyFields, {
      'from': 'Sol',
      'to': 'Colonia',
      'range': '30',
      'efficiency': '60',
    });
    expect(seen[1].url.path, '/api/results/J1');
  });

  test('plotters, refusals, failed and slow jobs', () async {
    final seen = <http.Request>[];
    await fetchers(
      (r) async => r.method == 'POST'
          ? http.Response('{"job":"C","status":"queued"}', 202)
          : http.Response('{"result":{}}', 200),
      seen,
    ).fetch(DataKind.spanshRoute, {
      'route': 'carrier',
      'form': {'source': 'Sol'},
    });
    expect(seen.first.url.path, '/api/fleetcarrier/route');

    await expectLater(
      fetchers(
        (_) async => http.Response('{"error":"ship details are invalid"}', 400),
        [],
      ).fetch(DataKind.spanshRoute, {'route': 'galaxy', 'form': {}}),
      throwsA(isA<http.ClientException>()),
    );
    await expectLater(
      fetchers(
        (r) async => r.method == 'POST'
            ? http.Response('{"job":"E"}', 202)
            : http.Response('{"status":"error","error":"no route"}', 200),
        [],
      ).fetch(DataKind.spanshRoute, {'route': 'neutron', 'form': {}}),
      throwsA(isA<http.ClientException>()),
    );
    await expectLater(
      fetchers(
        (r) async => r.method == 'POST'
            ? http.Response('{"job":"S"}', 202)
            : http.Response('{"status":"queued"}', 200),
        [],
      ).fetch(DataKind.spanshRoute, {'route': 'neutron', 'form': {}}),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      fetchers(
        (_) async => http.Response('{}', 200),
        [],
      ).fetch(DataKind.spanshRoute, {'route': 'nope', 'form': {}}),
      throwsArgumentError,
    );
  });

  test('route jobs are polled less and less often', () {
    fakeAsync((async) {
      final polled = <Duration>[];
      final f = DirectFetchers(
        client: MockClient((request) async {
          if (request.method == 'POST') {
            return http.Response('{"job":"J"}', 202);
          }
          polled.add(async.elapsed);
          return http.Response('{"status":"queued"}', 200);
        }),
        minGap: Duration.zero,
      );
      Object? error;
      f
          .fetch(DataKind.spanshRoute, {'route': 'neutron', 'form': {}})
          .catchError((final Object e) => error = e);
      async.elapse(const Duration(seconds: 40));
      final gaps = [
        for (var i = 1; i < polled.length; i++) polled[i] - polled[i - 1],
      ];
      expect(polled.first, const Duration(seconds: 2));
      expect(gaps.first, const Duration(seconds: 3));
      expect(gaps.last, const Duration(seconds: 10));
      expect(polled.length, lessThan(10));
      expect(error, isNull);
    });
  });

  test('an unknown route job is given up after a few tries', () async {
    var polls = 0;
    await expectLater(
      fetchers((r) async {
        if (r.method == 'POST') return http.Response('{"job":"X"}', 202);
        polls++;
        return http.Response('{"error":"Job not found"}', 404);
      }, []).fetch(DataKind.spanshRoute, {'route': 'neutron', 'form': {}}),
      throwsA(isA<http.ClientException>()),
    );
    expect(polls, DirectFetchers.spanshUnknownJobPolls);
  });

  test('a route job waits as long as Spansh asks', () {
    fakeAsync((async) {
      final polled = <Duration>[];
      final f = DirectFetchers(
        client: MockClient((request) async {
          if (request.method == 'POST') {
            return http.Response('{"job":"J"}', 202);
          }
          polled.add(async.elapsed);
          return polled.length == 1
              ? http.Response('', 429, headers: {'retry-after': '30'})
              : http.Response('{"result":{"ok":1}}', 200);
        }),
        minGap: Duration.zero,
        clock: () => DateTime.utc(2026, 12, 10).add(async.elapsed),
      );
      Object? result;
      f
          .fetch(DataKind.spanshRoute, {'route': 'neutron', 'form': {}})
          .then((r) => result = r);
      // 30 s asked for, but never less than the first pause of a minute.
      async.elapse(const Duration(minutes: 2));
      expect(result, {'ok': 1});
      expect(
        polled[1] - polled[0],
        greaterThanOrEqualTo(const Duration(seconds: 30)),
      );
      // Meanwhile nothing else is sent to Spansh.
      expect(polled, hasLength(2));
    });
  });

  test('a client instance may not talk to Spansh', () async {
    ExternalAccess.allowed = false;
    for (final kind in [
      DataKind.spanshStations,
      DataKind.spanshSystems,
      DataKind.spanshRoute,
    ]) {
      await expectLater(
        fetchers((_) async => http.Response('{}', 200), []).fetch(kind, {}),
        throwsA(isA<ExternalAccessDenied>()),
      );
    }
  });

  test('protocol and cache lifetimes know the new kinds', () {
    for (final kind in [
      DataKind.spanshStations,
      DataKind.spanshSystems,
      DataKind.spanshRoute,
    ]) {
      final message = DataRequestMessage('1', kind, {'a': 1});
      final decoded = DataRequestMessage.tryDecode(message.encode())!;
      expect(decoded.kind, kind);
      expect(dataTtl(kind), greaterThan(Duration.zero));
    }
  });
}
