import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/app_settings.dart';
import 'package:edna/data/direct_fetchers.dart';
import 'package:edna/edastro/edastro.dart';
import 'package:edna/edastro/edastro_upload.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/rate_limiter.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../mock_preferences.dart';

const _system = 1234567890;

/// Parts of `/api/starsystem?q=…` as EDAstro answered on 2026-12-15, with
/// fields E.D.N.A. does not keep.
final _details = [
  {
    'name': 'Synuefe EN-H d11-106',
    'id64': _system,
    'stations': [
      {'name': 'not kept'},
    ],
    'codex': [
      {
        'codexname': 'codex_ent_guardian_sentinel',
        'codexname_local': 'Guardian Sentinel',
        'reportedOn': '2018-12-18T20:29:29',
        'subcategory': 'not kept',
      },
    ],
    'planets': [
      {'name': 'Synuefe EN-H d11-106 1', 'organic': null, 'radius': 1},
      {
        'name': 'Synuefe EN-H d11-106 9 d',
        'organic': [
          {
            'species': r'$Codex_Ent_Bacterial_06_Name;',
            'species_local': 'Bacterium Alcyoneum',
            'lastSeen': '2023-03-17T04:29:21',
            'ID': 212883,
          },
        ],
      },
    ],
  },
];

final _nearest = {
  'id': 254,
  'name': 'The Solar System',
  'type': 'Historical',
  'summary': 'The birthplace of Humanity.',
  'poiUrl': 'https://edastro.com/gec/view/254',
  'galMapSearch': 'Sol',
  'coordinates': [0, 0, 0],
  'rating': 7.68,
  'descriptionHtml': '<p>not kept</p>',
};

void main() {
  tearDown(() => ExternalAccess.allowed = true);

  test(
    'EDAstro is asked and sent nothing until the player turns it on',
    () async {
      mockPreferences();
      final settings = await EdnaAppSettings().initialize();

      expect(settings.edastroFetchData, isFalse);
      expect(settings.edastroSendData, isFalse);
    },
  );

  group('the fetcher', () {
    late List<http.Request> seen;
    var allowed = true;
    DirectFetchers fetchers(final http.Response Function(Uri) answer) =>
        DirectFetchers(
          client: MockClient((request) async {
            seen.add(request);
            return answer(request.url);
          }),
          minGap: Duration.zero,
          edastroAllowed: () => allowed,
          edastroLimiter: RateLimiter('EDAstro'),
        );
    setUp(() {
      seen = [];
      allowed = true;
    });

    http.Response edastro(final Uri url) => switch (url.path) {
      '/api/starsystem' => http.Response(jsonEncode(_details), 200),
      '/gec/json/id64/$_system' => http.Response('[]', 200),
      _ => http.Response(jsonEncode(_nearest), 200),
    };

    test('asks for the system and the nearest destination, keeps what is '
        'shown', () async {
      final f = fetchers(edastro);
      final answer = await f.fetch(DataKind.edastroSystem, {
        'systemAddress': _system,
        'x': 10.5,
        'y': -2.0,
        'z': 3.0,
      });
      expect(seen.map((r) => r.url.toString()), [
        'https://edastro.com/api/starsystem?q=$_system',
        'https://edastro.com/gec/json/id64/$_system',
        'https://edastro.com/gec/json/nearest/10.5/-2.0/3.0',
      ]);
      final json = jsonEncode(answer);
      expect(json, isNot(contains('not kept')));
      final s = EdastroSystem.fromJson(jsonDecode(json));
      expect(s.poi, isNull);
      expect(s.nearest!.name, 'The Solar System');
      expect(s.nearest!.distanceFrom(3, 4, 0), 5);
      expect(s.codex.single.name, 'Guardian Sentinel');
      expect(s.organics.keys.single, 'Synuefe EN-H d11-106 9 d');
      expect(s.organics.values.single.single.species, 'Bacterium Alcyoneum');
    });

    test('a catalogued system needs no nearest destination', () async {
      final f = fetchers(
        (url) => url.path.startsWith('/gec/json/id64/')
            ? http.Response(jsonEncode(_nearest), 200)
            : http.Response('{}', 200),
      );
      final answer = await f.fetch(DataKind.edastroSystem, {
        'systemAddress': '$_system',
        'x': 0,
        'y': 0,
        'z': 0,
      });
      expect(seen, hasLength(2));
      final s = EdastroSystem.fromJson(answer);
      expect(s.poi!.url.toString(), 'https://edastro.com/gec/view/254');
      expect(s.codex, isEmpty);
    });

    test('nothing is sent while the player switched it off', () async {
      allowed = false;
      final f = fetchers(edastro);
      await expectLater(
        f.fetch(DataKind.edastroSystem, {'systemAddress': _system}),
        throwsA(isA<StateError>()),
      );
      expect(seen, isEmpty);
    });

    test('only servers ask', () async {
      ExternalAccess.allowed = false;
      final f = fetchers(edastro);
      await expectLater(
        f.fetch(DataKind.edastroSystem, {'systemAddress': _system}),
        throwsA(isA<ExternalAccessDenied>()),
      );
      expect(seen, isEmpty);
    });
  });

  test('EDAstro\'s RateLimit headers spread the requests', () {
    final now = DateTime.utc(2026, 12, 15);
    final limiter = RateLimiter(
      'EDAstro',
      clock: () => now,
      maxWait: const Duration(seconds: 5),
    );
    limiter.observe(200, {'ratelimit-remaining': '5', 'ratelimit-reset': '50'});
    // Five requests left for 50 s: the next in ten seconds.
    expect(limiter.acquire(), throwsA(isA<RateLimited>()));
  });

  group('EdastroUpload', () {
    late EdnaAppSettings settings;
    late List<http.Request> posted;
    var accepting = ['ScanOrganic', 'Docked', 'Unknown'];
    var status = 200;
    var httpStatus = 200;
    late RateLimiter limiter;

    setUp(() async {
      posted = [];
      httpStatus = 200;
      accepting = ['ScanOrganic', 'Docked', 'Unknown'];
      status = 200;
      mockPreferences(<String, Object>{});
      settings = await EdnaAppSettings().initialize();
    });

    EdastroUpload upload() => EdastroUpload(
      client: () => MockClient((request) async {
        if (request.url.path == '/api/accepting') {
          return http.Response(jsonEncode(accepting), 200);
        }
        posted.add(request);
        return http.Response(
          jsonEncode({'status': status, 'message': 'ok'}),
          httpStatus,
        );
      }),
      settings: settings,
      limiter: limiter = RateLimiter('EDAstro'),
      test: true,
    );

    final later = DateTime.now().toUtc().add(const Duration(hours: 1));
    PlayerJournalEventRecord ev(
      final String name,
      final Map<String, Object?> fields, {
      final DateTime? at,
    }) => PlayerJournalEventRecord.fromJson({
      'timestamp': (at ?? later).toIso8601String(),
      'event': name,
      ...fields,
    });

    Future<void> enable() async {
      settings.edastroSendData = true;
      for (var i = 0; i < 100 && !settings.edastroSendData; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('nothing without the opt-in', () {
      final u = upload();
      u.onEvent(ev('ScanOrganic', {'Species': 'x', 'SystemAddress': 1}));
      expect(u.queue, isEmpty);
    });

    test('what waited over a restart is dropped without the opt-in', () async {
      await enable();
      final before = upload()
        ..onEvent(ev('LoadGame', {'gameversion': '4.2.0', 'Odyssey': true}))
        ..onEvent(ev('ScanOrganic', {'Species': 'x', 'SystemAddress': 1}));
      final saved = jsonEncode(before.toCheckpoint());
      before.stop();
      final on = upload()..resume(jsonDecode(saved));
      expect(on.queue, hasLength(1));
      on.stop();
      settings.edastroSendData = false;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect((upload()..resume(jsonDecode(saved))).queue, isEmpty);
    });

    test('sends only the events and fields EDAstro may have', () async {
      await enable();
      final u = upload();
      u.onEvent(ev('LoadGame', {'gameversion': '4.2.0', 'Odyssey': true}));
      u.onEvent(
        ev('Docked', {
          'StationName': 'Abraham Lincoln',
          'MarketID': 128016640,
          'Wanted': true,
          'ActiveFine': true,
        }),
      );
      u.onEvent(ev('ScanOrganic', {'Species': 'x', 'Body': 3}));
      u.onEvent(ev('CarrierStats', {'Callsign': 'ABC-123'}));
      u.onEvent(ev('FSDJump', {'StarSystem': 'Sol'}));
      expect(u.queue, hasLength(3));
      await u.flush();
      final request = posted.single;
      expect(request.url.path, '/api/journal.test');
      final body = jsonDecode(request.body) as List;
      expect(body.first, {
        'appName': 'E.D.N.A.',
        'appVersion': isA<String>(),
        'odyssey': true,
      });
      expect(body.skip(1).map((e) => (e as Map)['event']), [
        'Docked',
        'ScanOrganic',
      ]);
      expect(request.body, isNot(contains('Wanted')));
      expect(request.body, isNot(contains('ActiveFine')));
      expect(u.sent, 2);
      expect(u.queue, isEmpty);
      expect(settings.edastroSentUntil, later);
      u.stop();
    });

    test('nothing twice, of the past, or of a beta', () async {
      await enable();
      final u = upload();
      u.onEvent(
        ev('ScanOrganic', {
          'Species': 'x',
        }, at: DateTime.now().subtract(const Duration(days: 1))),
      );
      expect(u.queue, isEmpty);
      u.onEvent(ev('Fileheader', {'gameversion': '4.2.0.0 Beta'}));
      u.onEvent(ev('ScanOrganic', {'Species': 'x'}));
      expect(u.queue, isEmpty);
      u.stop();
    });

    test('nothing of an Operation or of CQC', () async {
      await enable();
      final u = upload();
      for (final mode in ['Operation', 'ProvingGrounds']) {
        u
          ..onEvent(ev('GameModeChange', {'GameMode': mode}))
          ..onEvent(ev('ScanOrganic', {'Species': 'x'}));
      }
      expect(u.queue, isEmpty);
      u
        ..onEvent(ev('GameModeChange', {'GameMode': 'MainGame'}))
        ..onEvent(ev('ScanOrganic', {'Species': 'x'}));
      expect(u.queue, hasLength(1));
      u.stop();
    });

    test('closed to E.D.N.A.: kept, and EDAstro left alone', () async {
      await enable();
      final u = upload();
      u.onEvent(ev('ScanOrganic', {'Species': 'x'}));
      httpStatus = 403;
      await u.flush();
      expect(u.queue, hasLength(1));
      expect(
        limiter.blockedUntil?.isAfter(
          DateTime.now().add(const Duration(minutes: 59)),
        ),
        isTrue,
      );
      // Not asked again before the hour is over.
      await u.flush();
      expect(posted, hasLength(1));
      u.stop();
    });

    test('what EDAstro refuses is dropped', () async {
      await enable();
      final u = upload();
      u.onEvent(ev('ScanOrganic', {'Species': 'x'}));
      status = 400;
      await u.flush();
      expect(u.queue, isEmpty);
      expect(u.error, contains('refused'));
      u.stop();
    });
  });
}
