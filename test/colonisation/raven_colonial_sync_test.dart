import 'dart:async' show StreamController;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot, ConstructionResource;
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/colonisation/raven_colonial_sync.dart';
import 'package:edna/commander_match.dart';
import 'package:edna/network/external_access.dart';
import 'package:edna/network/rate_limiter.dart';
import 'package:edna/player_journal/event_record/player_journal_event_record.dart';
import 'package:edna/player_journal/player_journal_event_record_source.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Journal extends PlayerJournalEventRecordSource {
  final records = StreamController<PlayerJournalEventRecord>.broadcast(
    sync: true,
  );

  @override
  Stream<PlayerJournalEventRecord> stream() => records.stream;

  void event(
    final String name,
    final Map<String, Object?> fields, {
    bool replayed = false,
    int second = 0,
  }) {
    records.add(
      PlayerJournalEventRecord.fromJson({
        'event': name,
        'timestamp': DateTime.utc(
          2026,
          12,
          20,
          12,
          0,
          second,
        ).toIso8601String(),
        ...fields,
      })..replayed = replayed,
    );
  }

  void dock({String version = '4.3.0.0', String commander = 'Jameson'}) {
    event('Fileheader', {'part': 1, 'gameversion': version}, replayed: true);
    event('LoadGame', {'Commander': commander, 'FID': 'F1'}, replayed: true);
    event('Location', {
      'Docked': true,
      'MarketID': 42,
      'StarSystem': 'Sol',
      'SystemAddress': 10477373803,
    }, replayed: true);
  }

  void depot({int provided = 8, bool replayed = false}) {
    event('ColonisationConstructionDepot', {
      'MarketID': 42,
      'ConstructionProgress': 0.4,
      'ConstructionComplete': false,
      'ConstructionFailed': false,
      'ResourcesRequired': [
        {
          'Name': r'$Steel_name;',
          'RequiredAmount': 20,
          'ProvidedAmount': provided,
        },
      ],
      'AFieldRavenDoesNotNeed': 'extra',
    }, replayed: replayed);
  }

  void delivery({int second = 1, bool replayed = false}) {
    event(
      'ColonisationContribution',
      {
        'MarketID': 42,
        'Contributions': [
          {'Name': 'Steel', 'Amount': 2},
        ],
      },
      second: second,
      replayed: replayed,
    );
  }
}

Future<void> _until(final bool Function() condition) async {
  for (var i = 0; i < 100; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Raven Colonial requests did not settle');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Journal journal;
  late RavenColonialSync sync;
  late List<http.Request> requests;
  late EdnaAppSettings settings;
  late ExternalAccessState external;
  String account = '';
  var contributionStatus = 200;
  var projectStatus = 200;
  var rejectOnce = false;
  var architect = '';
  var plans = <Map<String, Object?>>[];
  final depot = ConstructionDepot(
    marketId: 42,
    systemAddress: 10477373803,
    system: 'Sol',
    updated: DateTime.utc(2026, 12, 20),
    resources: const [
      ConstructionResource(
        symbol: 'steel',
        name: 'Steel',
        required: 20,
        provided: 8,
      ),
    ],
  );
  Future<RavenBuildTypes> types() async => {
    'no_truss': (
      name: 'Coriolis Starport',
      orbital: true,
      layouts: {'dual truss'},
    ),
    'zeus': (name: 'Surface Port', orbital: false, layouts: {}),
  };

  setUp(() async {
    external = (
      allowed: ExternalAccess.allowed,
      disabled: ExternalAccess.disabled,
    );
    ExternalAccess.disabled = false;
    ExternalAccess.allowed = true;
    settings = await EdnaAppSettings().initialize();
    settings.ravenApiKey = 'raven-private';
    settings.ravenSync = true;
    account = 'Jameson';
    contributionStatus = 200;
    projectStatus = 200;
    rejectOnce = false;
    architect = 'Jameson';
    plans = [];
    requests = [];
    journal = _Journal();
    sync = RavenColonialSync(
      limiter: RateLimiter(
        'Raven Colonial',
        firstPause: const Duration(milliseconds: 15),
      ),
      client: MockClient((req) async {
        requests.add(req);
        final path = req.url.path;
        if (path == '/api/cmdr/') {
          expect(req.headers['rcc-key'], 'raven-private');
          return http.Response(jsonEncode({'displayName': account}), 200);
        }
        if (path == '/api/System/10477373803/42') {
          expect(req.headers['rcc-key'], isNull);
          return http.Response(
            projectStatus == 404
                ? '{"detail":"No active project"}'
                : '{"buildId":"build-42","eTag":"version-a"}',
            projectStatus,
          );
        }
        if (path == '/api/v2/system/10477373803/architect') {
          expect(req.headers['rcc-key'], isNull);
          return http.Response(
            architect,
            200,
            headers: {'content-type': 'text/plain'},
          );
        }
        if (path == '/api/v2/system/10477373803/sites') {
          expect(req.headers['rcc-key'], isNull);
          return http.Response(jsonEncode(plans), 200);
        }
        if (req.method == 'PUT' && path == '/api/project') {
          expect(req.headers['rcc-key'], 'raven-private');
          return http.Response(jsonEncode({'buildId': 'created-42'}), 200);
        }
        if (req.method == 'PATCH' && path == '/api/project/build-42') {
          return http.Response('{}', 200);
        }
        if (req.method == 'POST' &&
            path == '/api/project/build-42/contribute/jameson') {
          if (rejectOnce) {
            rejectOnce = false;
            return http.Response('', 429, headers: {'retry-after': '0'});
          }
          return http.Response('', contributionStatus);
        }
        fail('Unexpected Raven Colonial request: ${req.method} $path');
      }),
    )..listenTo(journal);
    journal.dock();
  });

  tearDown(() async {
    sync.stop();
    sync.dispose();
    await journal.records.close();
    ExternalAccess.allowed = external.allowed;
    ExternalAccess.disabled = external.disabled;
  });

  test('registers a depot once with the current remaining amounts', () async {
    projectStatus = 404;
    settings.ravenSync = false;
    await Future<void>.delayed(Duration.zero);
    final options = await sync.registrationOptions(depot, types);
    expect(options.canCreate, isTrue);
    expect(options.project, isNull);
    expect(options.types, containsPair('no_truss', 'Coriolis Starport'));
    Future<RavenProject> register() => sync.register(
      () => depot,
      types,
      buildName: 'Founders Rest',
      buildType: 'no_truss',
    );
    final pending = register();
    await expectLater(
      register(),
      throwsA(
        isA<RavenRegistrationException>().having(
          (e) => e.reason,
          'reason',
          'busy',
        ),
      ),
    );
    expect((await pending).buildId, 'created-42');
    final request = requests.singleWhere((r) => r.method == 'PUT');
    expect(jsonDecode(request.body), {
      'marketId': 42,
      'systemAddress': 10477373803,
      'systemName': 'Sol',
      'buildName': 'Founders Rest',
      'buildType': 'no_truss',
      'architectName': 'Jameson',
      'commodities': {'steel': 12},
      'maxNeed': 20,
    });
    expect(
      requests[requests.indexOf(request) - 1].url.path,
      '/api/System/10477373803/42',
    );
  });

  test(
    'links an eligible orbital plan with its canonical type and body',
    () async {
      projectStatus = 404;
      architect = 'Another Commander';
      plans = [
        {
          'id': 'planned',
          'name': 'Orbital port',
          'status': 'plan',
          'bodyNum': '3',
          'buildType': 'dual_truss',
        },
        {
          'id': 'surface',
          'name': 'Surface port',
          'status': 'plan',
          'buildType': 'zeus',
        },
      ];
      final options = await sync.registrationOptions(depot, types);
      expect(options.canCreate, isFalse);
      expect(options.plans.keys, ['planned']);
      expect(
        (await sync.register(
          () => depot,
          types,
          buildName: 'Founders Rest',
          buildType: 'zeus',
          planId: 'planned',
        )).buildId,
        'created-42',
      );
      final body = jsonDecode(
        requests.singleWhere((r) => r.method == 'PUT').body,
      );
      expect(body['systemSiteId'], 'planned');
      expect(body['architectName'], 'Jameson');
      expect(body['buildType'], 'dual_truss');
      expect(body['bodyNum'], 3);
    },
  );

  test('uses the project that appeared after opening the dialog', () async {
    projectStatus = 404;
    expect((await sync.registrationOptions(depot, types)).project, isNull);
    projectStatus = 200;
    final existing = await sync.register(
      () => depot,
      types,
      buildName: 'Founders Rest',
      buildType: 'no_truss',
    );
    expect(existing.buildId, 'build-42');
    expect(requests.where((r) => r.method != 'GET'), isEmpty);
  });

  test('a different account cannot register the depot', () async {
    account = 'Another Commander';
    await expectLater(
      sync.register(
        () => depot,
        types,
        buildName: 'Founders Rest',
        buildType: 'no_truss',
      ),
      throwsA(
        isA<RavenRegistrationException>().having(
          (e) => e.reason,
          'reason',
          'commanderMismatch',
        ),
      ),
    );
    expect(requests.map((r) => r.url.path), ['/api/cmdr/']);
  });

  test(
    'sends absolute depot counts and a separate, deduplicated receipt',
    () async {
      journal.depot();
      journal.delivery();
      journal.delivery();
      await _until(() => requests.any((req) => req.method == 'POST'));
      await _until(() => sync.result == RavenSyncResult.sent);
      final writes = requests.where((req) => req.method != 'GET').toList();
      expect(writes.map((req) => req.method), ['PATCH', 'POST']);
      expect(
        writes.map((req) => req.headers['rcc-key']),
        everyElement('raven-private'),
      );
      expect(
        writes.map((req) => req.headers['User-Agent']),
        everyElement(ednaUserAgent),
      );
      final patch = jsonDecode(writes.first.body) as Map;
      expect(patch['eTag'], 'version-a');
      expect(patch['commodities'], {'steel': 12});
      expect(patch['maxNeed'], 20);
      expect(patch['colonisationConstructionDepot']['MarketID'], 42);
      expect(
        patch['colonisationConstructionDepot']['AFieldRavenDoesNotNeed'],
        isNull,
      );
      expect(jsonDecode(writes.last.body), {'steel': 2});
      journal.depot();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(requests.where((req) => req.method == 'PATCH'), hasLength(1));
    },
  );

  test('never sends replayed, legacy, telepresence or client events', () async {
    journal.depot(replayed: true);
    journal.delivery(replayed: true);
    journal.dock(version: '3.8.0.0');
    journal.depot(provided: 5);
    journal.dock(version: '4.3.0.0 Beta');
    journal.delivery(second: 2);
    journal.dock();
    journal.event('JoinACrew', {'Telepresence': true, 'Captain': 'Other'});
    journal.depot(provided: 7);
    journal.dock();
    ExternalAccess.allowed = false;
    journal.delivery(second: 3);
    ExternalAccess.allowed = true;
    settings.ravenSync = false;
    journal.depot(provided: 9);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(requests, isEmpty);
  });

  test('nothing of an Operation or of CQC', () async {
    for (final mode in ['Operation', 'ProvingGrounds']) {
      journal.event('GameModeChange', {'GameMode': mode});
      journal.event('Docked', {
        'MarketID': 42,
        'StarSystem': 'Sol',
        'SystemAddress': 10477373803,
      });
      journal.depot(provided: 6);
      journal.delivery(second: 4);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(requests, isEmpty, reason: mode);
    }
    // Back in the galaxy: the station has to be told again.
    journal.event('GameModeChange', {'GameMode': 'MainGame'});
    journal.depot(provided: 7);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(requests, isEmpty);
    journal.event('Docked', {
      'MarketID': 42,
      'StarSystem': 'Sol',
      'SystemAddress': 10477373803,
    });
    journal.depot(provided: 7);
    await _until(() => requests.any((req) => req.method == 'PATCH'));
  });

  test(
    'a different account cannot see the site or receive deliveries',
    () async {
      account = 'Someone else';
      journal.depot();
      journal.delivery();
      await _until(() => sync.match == CommanderMatch.mismatch);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(requests.single.url.path, '/api/cmdr/');
    },
  );

  test('skips and caches a site without a linked project', () async {
    projectStatus = 404;
    journal.depot();
    journal.delivery();
    await _until(() => requests.length == 2);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(requests.map((req) => req.method), ['GET', 'GET']);
  });

  test(
    'waits after explicit throttling and never retries an uncertain receipt',
    () async {
      rejectOnce = true;
      journal.delivery();
      await _until(() => sync.result == RavenSyncResult.sent);
      expect(requests.where((req) => req.method == 'POST'), hasLength(2));
      contributionStatus = 503;
      journal.delivery(second: 3);
      await _until(() => sync.result == RavenSyncResult.failed);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(requests.where((req) => req.method == 'POST'), hasLength(3));
    },
  );
}

typedef ExternalAccessState = ({bool allowed, bool disabled});
