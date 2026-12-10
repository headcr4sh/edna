import 'dart:convert' show jsonEncode;

import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Shaped like Raven Colonial's `ProjectView`, see its `/openapi/v1.json`.
final _project = {
  'buildId': 'b-42',
  'buildName': 'Founders Rest',
  'buildType': 'coriolis',
  'architectName': 'Raven',
  'timeDue': '2026-12-24T12:00:00Z',
  'complete': false,
  'commodities': {'steel': 4000, 'water': '100', 'polymers': 0},
  'sumNeed': 4100,
  'commanders': {
    'raven': ['steel'],
    'jameson': ['water', 'polymers', 'Steel'],
  },
  'linkedFC': [
    {'marketId': 9, 'name': 'XNZ-12A', 'displayName': 'Shady Rest'},
    {'marketId': 10, 'name': 'K2B-3QF'},
  ],
  'notes': 'Bring snacks',
  'discordLink': 'https://discord.example/x',
};

ConstructionDepot _depot({final int? systemAddress = 6680922572810}) =>
    ConstructionDepot(
      marketId: 3950995714,
      updated: DateTime.utc(2026, 12, 1),
      systemAddress: systemAddress,
    );

void main() {
  tearDown(() => ExternalAccess.allowed = true);

  test('a project is read as Raven Colonial gives it', () {
    final p = RavenProject.tryFromJson(_project)!;
    expect(p.name, 'Founders Rest');
    expect(p.architect, 'Raven');
    expect(p.due, DateTime.utc(2026, 12, 24, 12));
    expect(p.need, {'steel': 4000, 'water': 100, 'polymers': 0});
    expect(p.remaining, 4100);
    expect(p.carriers, ['Shady Rest', 'K2B-3QF']);
    expect(p.url.toString(), 'https://ravencolonial.com/#build=b-42');
    // Names in any case; what is delivered in full is left out.
    expect(p.assignedTo('JAMESON').map((e) => '${e.key} ${e.value}'), [
      'steel 4000',
      'water 100',
    ]);
    expect(p.assignedTo('Nobody'), isEmpty);
    expect(RavenProject.tryFromJson('No active project found'), isNull);
    expect(RavenProject.tryFromJson({'buildName': 'x'}), isNull);
  });

  group('the fetcher', () {
    late List<http.Request> seen;
    DirectFetchers fetchers(final http.Response Function() answer) =>
        DirectFetchers(
          client: MockClient((request) async {
            seen.add(request);
            return answer();
          }),
          minGap: Duration.zero,
        );
    setUp(() => seen = []);

    test('asks for the site, and keeps only what is shown', () async {
      final f = fetchers(() => http.Response(jsonEncode(_project), 200));
      final answer = await f.fetch(DataKind.ravenProject, {
        'systemAddress': 6680922572810,
        'marketId': 3950995714,
      });
      expect(
        seen.single.url.toString(),
        'https://ravencolonial.net/api/System/6680922572810/3950995714',
      );
      expect(seen.single.headers['User-Agent'], ednaUserAgent);
      // No commander, no key: the lookup is anonymous.
      expect(
        seen.single.headers.keys.where((k) => k.startsWith('rcc-')),
        isEmpty,
      );
      expect((answer! as Map).keys, isNot(contains('notes')));
      expect((answer as Map).keys, isNot(contains('discordLink')));
      expect(answer['linkedFC'], [
        {'displayName': 'Shady Rest', 'name': 'XNZ-12A'},
        {'name': 'K2B-3QF'},
      ]);
      expect(RavenProject.tryFromJson(answer)!.remaining, 4100);
    });

    test('no project there is no error', () async {
      final f = fetchers(
        () => http.Response('No active project found by systemAddress', 404),
      );
      expect(
        await f.fetch(DataKind.ravenProject, {
          'systemAddress': 1,
          'marketId': 2,
        }),
        isNull,
      );
    });

    test('other answers are errors', () async {
      final f = fetchers(() => http.Response('oops', 500));
      await expectLater(
        f.fetch(DataKind.ravenProject, {'systemAddress': 1, 'marketId': 2}),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('only servers ask', () async {
      ExternalAccess.allowed = false;
      final f = fetchers(() => http.Response('{}', 200));
      await expectLater(
        f.fetch(DataKind.ravenProject, {'systemAddress': 1, 'marketId': 2}),
        throwsA(isA<ExternalAccessDenied>()),
      );
      expect(seen, isEmpty);
    });
  });

  test('a site is looked up through RemoteData, and kept', () async {
    final asked = <Map<String, Object?>>[];
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async {
        expect(kind, DataKind.ravenProject);
        asked.add(params);
        return _project;
      },
    );
    expect((await fetchRavenProject(_depot(), data: data))!.buildId, 'b-42');
    await fetchRavenProject(_depot(), data: data);
    expect(asked, [
      {'systemAddress': 6680922572810, 'marketId': 3950995714},
    ]);
    // Without its system the site cannot be named.
    expect(
      await fetchRavenProject(_depot(systemAddress: null), data: data),
      isNull,
    );
    expect(asked, hasLength(1));
  });

  test('protocol and cache lifetime know the kind', () {
    final message = DataRequestMessage('1', DataKind.ravenProject, {'a': 1});
    expect(
      DataRequestMessage.tryDecode(message.encode())!.kind,
      DataKind.ravenProject,
    );
    expect(dataTtl(DataKind.ravenProject), const Duration(minutes: 5));
  });
}
