import 'dart:async' show Completer;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/galaxy_map/service_search.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalCommanderEventRecord, PlayerJournalEventRecord;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/network/response_cache.dart'
    show Refused, ResponseCache, isRefusal;
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// How E.D.N.A. asks services for data, whichever they are; their limits
/// are tested in `test/network/rate_limiter_test.dart`.
void main() {
  test(
    'selected systems share the EDSM body cache and keep exact addresses',
    () async {
      const address = '9007199254740993';
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.url.path, '/api-system-v1/bodies');
        return http.Response(
          jsonEncode({
            'name': 'Twin',
            'id64': address,
            'bodyCount': 1,
            'bodies': [
              {'name': 'Twin', 'bodyId': 0, 'type': 'Star'},
            ],
          }),
          200,
        );
      });
      final api = EdsmApi(client: client);
      addTearDown(api.close);
      await api.bodies('Twin');
      final server = RemoteData(
        persist: false,
        direct: DirectFetchers(client: client).fetch,
      );
      final data = RemoteData(persist: false)..remote = server.get;
      Future<SystemMap> select(String key) async {
        final result = await data.get(DataKind.edsmBodies, {
          'name': 'Twin',
          'address': key,
        });
        return SystemMap.tryFromJson(jsonDecode(jsonEncode(result)))!;
      }

      final selected = await select(address);
      expect(selected.addressKey, address);
      expect(selected.toJson()['address'], address);
      expect(selected.edsm, EdsmStatus.ok);
      expect(selected.bodyCount, 1);
      expect(selected.bodies.single.knownToEdsm, isTrue);
      expect(selected.bodies.single.scannedByPlayer, isFalse);
      final other = await select('9007199254740992');
      expect(other.edsm, EdsmStatus.unavailable);
      expect(other.bodies, isEmpty);
      expect(other.bodyCount, isNull);
      expect(requests, 1);
      // A second, long-lived RemoteData cache would hide refreshed scans.
      await EdsmCache().write('bodies:twin', const {});
      expect((await select(address)).edsm, EdsmStatus.notKnown);
    },
  );

  test('colonies are kept for a week, and older ones serve when Spansh '
      'cannot be reached', () async {
    final colonies = const ServiceQuery.around(ServiceKind.colony, (
      x: 0,
      y: 0,
      z: 0,
    )).toRequest();
    final scoopable = const ServiceQuery(
      ServiceKind.scoopable,
      'Sol',
    ).toRequest();
    expect(dataTtl(DataKind.spanshSystems, colonies), const Duration(days: 7));
    expect(dataTtl(DataKind.spanshSystems, scoopable), const Duration(days: 1));

    final directory = Directory.systemTemp.createTempSync('edna_remote_data');
    addTearDown(() => directory.deleteSync(recursive: true));
    var now = DateTime(2026, 12, 18);
    final cache = ResponseCache(
      file: () => File('${directory.path}/remote_data.db'),
      table: 'remote_data',
      maxAge: const Duration(days: 30),
      keepFor: const Duration(days: 30),
      clock: () => now,
    );
    addTearDown(cache.close);
    var asked = 0;
    var online = true;
    final data = RemoteData(
      cache: cache,
      direct: (kind, params) async {
        asked++;
        if (!online) throw Exception('spansh.co.uk answered 503');
        return {
          'results': [
            {'name': 'Colony', 'distance': 1},
          ],
        };
      },
    );
    final answer = await data.get(DataKind.spanshSystems, colonies);
    now = now.add(const Duration(days: 6));
    expect(await data.get(DataKind.spanshSystems, colonies), answer);
    expect(asked, 1, reason: 'a week old is still believed');
    now = now.add(const Duration(days: 2));
    online = false;
    expect(await data.get(DataKind.spanshSystems, colonies), answer);
    expect(asked, 2, reason: 'asked, then the outdated answer was taken');
  });

  test('an outdated profile picture is known at once, also while Inara '
      'does not answer', () async {
    final directory = Directory.systemTemp.createTempSync('edna_remote_data');
    addTearDown(() => directory.deleteSync(recursive: true));
    var now = DateTime(2026, 12, 18);
    final cache = ResponseCache(
      file: () => File('${directory.path}/remote_data.db'),
      table: 'remote_data',
      maxAge: const Duration(days: 30),
      keepFor: const Duration(days: 30),
      clock: () => now,
    );
    addTearDown(cache.close);
    var asked = 0;
    var inara = Completer<Object?>()
      ..complete({'name': 'Jameson', 'avatar': 'https://inara.cz/a.jpg'});
    final data = RemoteData(
      cache: cache,
      direct: (kind, params) {
        asked++;
        return inara.future;
      },
    );
    // As the pilot page does, each time it is opened.
    Future<String?> avatar() async =>
        (await CommanderDirectory(data: data).inara('Jameson'))?.avatar?.path;

    expect(await avatar(), '/a.jpg');
    now = now.add(const Duration(hours: 7));
    expect(await avatar(), '/a.jpg');
    expect(asked, 1, reason: 'still fresh');

    now = now.add(const Duration(hours: 2));
    inara = Completer();
    expect(await avatar(), '/a.jpg');
    expect(await avatar(), '/a.jpg');
    final renewed = data.get(DataKind.inaraCommander, {'name': 'Jameson'});
    inara.complete({'name': 'Jameson', 'avatar': 'https://inara.cz/b.jpg'});
    await renewed;
    expect(await avatar(), '/b.jpg');
    expect(asked, 2, reason: 'renewed once');
  });

  test('a failed body lookup differs from an unlisted system', () async {
    final fetch = DirectFetchers(
      client: MockClient((_) async => http.Response('', 500)),
    );
    final result = await fetch.fetch(DataKind.edsmBodies, {'name': 'Offline'});
    final map = SystemMap.tryFromJson(result)!;
    expect(map.name, 'Offline');
    expect(map.edsm, EdsmStatus.unavailable);
    expect(map.bodies, isEmpty);
  });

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

  test('without SQLite, an answer is believed only for its time', () async {
    var asked = 0;
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async => {'n': ++asked},
    );
    // The log is never kept: asked anew each time.
    await data.get(DataKind.logs, {});
    await data.get(DataKind.logs, {});
    expect(asked, 2);
    // Systems are, for a day.
    await data.get(DataKind.spanshSystems, {});
    await data.get(DataKind.spanshSystems, {});
    expect(asked, 3);
  });

  test('EDSM is not asked about the player\'s own commander', () async {
    final asked = <Uri>[];
    final fetchers = DirectFetchers(
      client: MockClient((request) async {
        asked.add(request.url);
        return http.Response('{}', 200);
      }),
      minGap: Duration.zero,
    );
    SessionStorage().commander =
        PlayerJournalEventRecord.fromJson({
              'timestamp': '2026-12-21T10:00:00Z',
              'event': 'Commander',
              'FID': 'F1',
              'Name': 'Jameson',
            })
            as PlayerJournalCommanderEventRecord;
    addTearDown(() => SessionStorage().commander = null);
    for (final kind in [
      DataKind.edsmCommander,
      DataKind.edsmCommanderPosition,
    ]) {
      expect(await fetchers.fetch(kind, {'name': 'jameson'}), isNull);
      await fetchers.fetch(kind, {'name': 'Kayahr'});
    }
    expect(asked.map((u) => u.queryParameters['commanderName']), [
      'kayahr',
      'kayahr',
    ]);
    // No key of the player goes along about others.
    expect(asked.any((u) => u.queryParameters.containsKey('apiKey')), isFalse);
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
