import 'dart:convert';

import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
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
);

void main() {
  tearDown(() => ExternalAccess.allowed = true);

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
            {'name': 'Interstellar Factors Contact'},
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
