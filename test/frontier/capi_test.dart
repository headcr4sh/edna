import 'dart:convert';
import 'dart:io';

import 'package:edna/fleet/fleet.dart';
import 'package:edna/frontier/capi.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:edna/frontier/capi_service.dart';
import 'package:edna/network/response_cache.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/version.dart' show ednaUserAgent;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:edna/status/fleet_page.dart';

/// A cache in memory.
class MemoryCache extends ResponseCache {
  MemoryCache()
    : super(file: () => File('/nonexistent'), maxAge: Duration.zero);

  final Map<String, Map<String, Object?>> kept = {};

  @override
  Future<({Map<String, Object?> body, DateTime at})?> readEntry(
    final String key, {
    final Duration? maxAge,
  }) async => maxAge == Duration.zero || kept[key] == null
      ? null
      : (body: kept[key]!, at: DateTime.now());

  @override
  Future<void> write(final String key, final Map<String, Object?> body) async =>
      kept[key] = body;
}

Future<void> until(final bool Function() done) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

PlayerJournalEventRecord ev(
  final String event, [
  final Map<String, Object?> f = const {},
]) => PlayerJournalEventRecord.fromJson({
  'timestamp': DateTime.now().toUtc().toIso8601String(),
  'event': event,
  ...f,
});

const profile = {
  'commander': {'name': 'Jameson', 'credits': 1000, 'currentShipId': 2},
  'ships': {
    '1': {
      'id': 1,
      'name': 'Anaconda',
      'shipName': 'Big One',
      'shipID': 'BIG-1',
      'starsystem': {'name': 'Shinrarta Dezhra'},
      'station': {'name': 'Jameson Memorial'},
      'value': {'total': 150000000},
    },
    '2': {
      'id': 2,
      'name': 'CobraMkIII',
      'starsystem': {'name': 'Sol'},
      'value': {'total': 1000000},
    },
  },
};

const carrier = {
  'name': {'callsign': 'K7Q-1HT', 'vanityName': '4544204E41'},
  'currentStarSystem': 'Sol',
  'fuel': 800,
  'balance': 5000000000,
  'finance': {'bankReservedBalance': 1000},
  'capacity': {'freeSpace': 20000},
  'dockingAccess': 'all',
  'state': 'normalOperation',
  'market': {'id': 3700000001},
  'cargo': [
    {'commodity': 'Steel', 'qty': 500, 'mission': false},
    {'commodity': 'Steel', 'qty': 250, 'mission': false},
    {'commodity': 'CMMComposite', 'qty': 100, 'mission': false},
    {'commodity': 'Gold', 'qty': 20, 'mission': true},
  ],
};

/// Shaped like a real answer of `/shipyard` (2026-12-21), cut down.
const shipyard = {
  'id': '4331673347',
  'name': 'Haack Legacy',
  'outpostType': 'starport',
  'services': {'outfitting': 'ok', 'shipyard': 'ok'},
  'ships': {
    'shipyard_list': {
      'SideWinder': {
        'id': '128049249',
        'name': 'SideWinder',
        'basevalue': '31200',
        'sku': '',
      },
    },
    'unavailable_list': [
      {
        'id': 128049375,
        'name': 'Cutter',
        'basevalue': 208969451,
        'sku': '',
        'unavailableReason': 'Insufficient Rank',
        'factionId': '2',
        'requiredRank': 12,
      },
    ],
    'discount_list': {'elite': '0.975'},
  },
  'modules': {
    '128049444': {
      'id': '128049444',
      'category': 'weapon',
      'name': 'Hpt_Cannon_Gimbal_Huge',
      'cost': '5266560',
      'sku': 'None',
      'stock': '-1',
    },
    '1': {
      'id': '1',
      'category': 'mercgear',
      'name': 'Hpt_Railgun_Fixed_Medium',
      'cost': '1',
      'sku': '',
      'stock': '-1',
    },
  },
};

void main() {
  group('CompanionApi', () {
    test('renews a refused token once and asks again', () async {
      final tokens = <String>[];
      final api = CompanionApi(
        client: () => MockClient((request) async {
          tokens.add(request.headers['Authorization']!);
          return request.headers['Authorization'] == 'Bearer new'
              ? http.Response(jsonEncode(profile), 200)
              : http.Response('', 401);
        }),
        token: () async => 'old',
        renewToken: () async => 'new',
        cache: MemoryCache(),
      );
      final answer = await api.get(CapiEndpoint.profile);
      expect(answer.outcome, CapiOutcome.ok);
      expect(tokens, ['Bearer old', 'Bearer new']);
    });

    test('nobody logged in, refused twice, no carrier, down', () async {
      Future<CapiOutcome> outcome(
        final int status, {
        final String? token = 't',
      }) async => (await CompanionApi(
        client: () => MockClient((_) async => http.Response('', status)),
        token: () async => token,
        renewToken: () async => null,
        cache: MemoryCache(),
      ).get(CapiEndpoint.fleetCarrier)).outcome;
      expect(await outcome(200, token: null), CapiOutcome.notLoggedIn);
      expect(await outcome(401), CapiOutcome.notLoggedIn);
      expect(await outcome(204), CapiOutcome.none);
      expect(await outcome(418), CapiOutcome.unavailable);
      expect(await outcome(503), CapiOutcome.unavailable);
    });

    test('names itself and backs off when Frontier asks for a pause', () async {
      final asked = <http.Request>[];
      final api = CompanionApi(
        client: () => MockClient((request) async {
          asked.add(request);
          return http.Response('', 429, headers: {'retry-after': '300'});
        }),
        token: () async => 't',
        cache: MemoryCache(),
      );
      final before = DateTime.now();
      expect(
        (await api.get(CapiEndpoint.profile)).outcome,
        CapiOutcome.unavailable,
      );
      expect(asked.single.headers['user-agent'], ednaUserAgent);
      expect(
        api.backoff.blockedUntil!.difference(before),
        greaterThanOrEqualTo(const Duration(seconds: 300)),
      );
      // Within the pause nothing is asked, whatever the endpoint.
      await api.get(CapiEndpoint.fleetCarrier, maxAge: Duration.zero);
      expect(asked, hasLength(1));
    });

    test('an endpoint is asked at Frontier once a minute at most', () async {
      var asked = 0;
      final api = CompanionApi(
        client: () => MockClient((request) async {
          asked++;
          return http.Response(jsonEncode(profile), 200);
        }),
        token: () async => 't',
        cache: MemoryCache(),
      );
      // Asked twice at once: one request, one answer for both.
      final both = await Future.wait([
        api.get(CapiEndpoint.profile, maxAge: Duration.zero),
        api.get(CapiEndpoint.profile, maxAge: Duration.zero),
      ]);
      expect(both.map((a) => a.outcome), everyElement(CapiOutcome.ok));
      expect(asked, 1);
      // Asked anew a moment later: the cache answers.
      final again = await api.get(CapiEndpoint.profile, maxAge: Duration.zero);
      expect(again.outcome, CapiOutcome.ok);
      expect(asked, 1);
    });

    test('tells an account without a game account apart', () async {
      final answer = await CompanionApi(
        client: () => MockClient((_) async => http.Response('', 422)),
        token: () async => 't',
        cache: MemoryCache(),
      ).get(CapiEndpoint.profile);
      expect(answer.outcome, CapiOutcome.noGameAccount);
    });

    test('no carrier and no game account are kept like answers', () async {
      for (final (status, outcome) in [
        (204, CapiOutcome.none),
        (404, CapiOutcome.none),
        (422, CapiOutcome.noGameAccount),
      ]) {
        var asked = 0;
        final api = CompanionApi(
          client: () => MockClient((_) async {
            asked++;
            return http.Response('', status);
          }),
          token: () async => 't',
          cache: MemoryCache(),
          // Asked anew at once: the gap between requests is another test.
          minGap: Duration.zero,
        );
        expect((await api.get(CapiEndpoint.fleetCarrier)).outcome, outcome);
        expect((await api.get(CapiEndpoint.fleetCarrier)).outcome, outcome);
        expect(asked, 1, reason: '$status is believed like an answer');
        await api.get(CapiEndpoint.fleetCarrier, maxAge: Duration.zero);
        expect(asked, 2, reason: 'and for as long as one');
      }
    });

    test('picks the host of the game the journal reports', () {
      expect(capiHostFor(null), 'companion.orerve.net');
      expect(capiHostFor('4.0.0.1904'), 'companion.orerve.net');
      expect(capiHostFor('3.8.0.407'), 'legacy-companion.orerve.net');
      expect(capiHostFor('4.1.0.100 beta'), 'pts-companion.orerve.net');
      expect(capiHostFor('4.1.0.100 Beta'), 'pts-companion.orerve.net');
    });

    test('answers from the cache within the age of the endpoint', () async {
      var asked = 0;
      final api = CompanionApi(
        client: () => MockClient((_) async {
          asked++;
          return http.Response(jsonEncode(carrier), 200);
        }),
        token: () async => 't',
        cache: MemoryCache(),
        // Asked anew at once: the gap between requests is another test.
        minGap: Duration.zero,
      );
      await api.get(CapiEndpoint.fleetCarrier);
      await api.get(CapiEndpoint.fleetCarrier);
      expect(asked, 1);
      await api.get(CapiEndpoint.fleetCarrier, maxAge: Duration.zero);
      expect(asked, 2);
    });
  });

  group('model', () {
    test('reads the fleet, the current ship first', () {
      final ships = fleetFromProfile(profile);
      expect(ships.map((s) => s.id), [2, 1]);
      expect(ships.first.current, isTrue);
      final anaconda = ships.last;
      expect(anaconda.name, 'Big One');
      expect(anaconda.ident, 'BIG-1');
      expect(anaconda.system, 'Shinrarta Dezhra');
      expect(anaconda.station, 'Jameson Memorial');
      expect(anaconda.value, 150000000);
    });

    test('reads Frontier carrier inventory and skips owner settings', () {
      final c = CapiCarrier.fromCapi(carrier)!;
      expect(
        c.toJson().keys,
        isNot(contains(anyOf('callsign', 'name', 'reserved', 'dockingAccess'))),
      );
      expect(c.system, 'Sol');
      expect(c.fuel, 800);
      expect(c.balance, 5000000000);
      expect(c.freeSpace, 20000);
      expect(c.marketId, 3700000001);
      // Summed by symbol, mission cargo left out.
      expect(c.cargo, {'steel': 750, 'cmmcomposite': 100});
    });

    test('state survives the trip to clients', () {
      final state = CapiState(
        status: CapiStatus.ok,
        commander: 'Jameson',
        ships: fleetFromProfile(profile),
        carrier: CapiCarrier.fromCapi(carrier, at: DateTime.utc(2026, 12, 8)),
      );
      final back = CapiState.tryFromJson(
        jsonDecode(jsonEncode(state.toJson())),
      )!;
      expect(jsonEncode(back.toJson()), jsonEncode(state.toJson()));
    });
  });

  group('CapiService', () {
    late SessionStorage session;
    setUp(() {
      session = SessionStorage()..clear();
      session.setCapi(null);
      CapiService.dockDelay = const Duration(milliseconds: 10);
    });

    test('the tokens go to no host but those of Frontier', () {
      final api = CompanionApi(token: () async => 't', cache: MemoryCache());
      final s = CapiService(session: session, api: api);
      for (final host in ['example.com', '', null]) {
        expect(() => s.resume({'host': host}), throwsFormatException);
        expect(api.host, capiLiveHost);
      }
      for (final version in [null, '3.8', '4.1', '4.2 beta']) {
        s.resume({'host': capiHostFor(version)});
        expect(api.host, capiHostFor(version));
      }
    });

    CapiService service(final Map<String, Object?> answers) => CapiService(
      session: session,
      api: CompanionApi(
        client: () => MockClient((request) async {
          final body = answers[request.url.path];
          return body == null
              ? http.Response('', 204)
              : http.Response(jsonEncode(body), 200);
        }),
        token: () async => 't',
        cache: MemoryCache(),
      ),
    );

    test('fills the session without a background carrier request', () async {
      await service({'/profile': profile}).refreshAll();
      final state = session.capi!;
      expect(state.status, CapiStatus.ok);
      expect(state.commander, 'Jameson');
      expect(state.ships, hasLength(2));
      expect(state.carrier, isNull);
      expect(state.noCarrier, isFalse);
    });

    test(
      'a carrier is not called missing while CAPI does not answer',
      () async {
        await CapiService(
          session: session,
          api: CompanionApi(
            client: () => MockClient((_) async => http.Response('', 503)),
            token: () async => 't',
            cache: MemoryCache(),
          ),
        ).refreshAll();
        final state = session.capi!;
        expect(state.status, CapiStatus.unavailable);
        expect(state.carrier, isNull);
        expect(state.noCarrier, isFalse);
      },
    );

    test(
      'a docking brings the market of that station to the cargo page',
      () async {
        final s = service({
          '/profile': profile,
          '/market': {
            'id': 42,
            'name': 'Jameson Memorial',
            'commodities': [
              {
                'name': 'Gold',
                'locName': 'Gold',
                'buyPrice': 9000,
                'sellPrice': 8800,
                'stock': 10,
                'demand': 0,
              },
            ],
          },
        });
        s.onEvent(
          ev('Docked', {'MarketID': 42, 'StationName': 'Jameson Memorial'}),
        );
        await until(() => session.player.cargo.market != null);
        final market = session.player.cargo.market!;
        expect(market.marketId, 42);
        expect(market.items, isNotEmpty);
      },
    );

    test('the market of another station is not taken', () async {
      final s = service({
        '/market': {'id': 7, 'name': 'Elsewhere', 'commodities': <Object>[]},
      });
      s.onEvent(ev('Docked', {'MarketID': 42}));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(session.player.cargo.market, isNull);
    });

    test(
      'a docking at a shipyard brings Frontier\'s lists to the station page',
      () async {
        final asked = <String>[];
        final s = CapiService(
          session: session,
          api: CompanionApi(
            client: () => MockClient((request) async {
              asked.add(request.url.path);
              return request.url.path == '/shipyard'
                  ? http.Response(jsonEncode(shipyard), 200)
                  : http.Response('', 204);
            }),
            token: () async => 't',
            cache: MemoryCache(),
          ),
        );
        // No outfitting, no shipyard: not asked.
        s.onEvent(
          ev('Docked', {
            'MarketID': 1,
            'StationServices': ['dock', 'commodities'],
          }),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(asked, isNot(contains('/shipyard')));

        s.onEvent(ev('Undocked'));
        s.onEvent(
          ev('Docked', {
            'MarketID': 4331673347,
            'StationName': 'Haack Legacy',
            'StationServices': ['dock', 'outfitting', 'shipyard'],
          }),
        );
        await until(() => session.station.ships.isNotEmpty);
        final station = session.station;
        expect(station.station, 'Haack Legacy');
        expect(station.shipsFromFrontier, isTrue);
        expect(station.modulesFromFrontier, isTrue);
        expect(
          [for (final x in station.ships) x.toJson()],
          [
            {'ship': 'sidewinder', 'price': 31200},
            {
              'ship': 'cutter',
              'price': 208969451,
              'unavailable': 'Insufficient Rank',
            },
          ],
        );
        expect(
          [for (final m in station.modules) m.toJson()],
          [
            {'item': 'hpt_cannon_gimbal_huge', 'price': 5266560},
          ],
        );
      },
    );

    test('the shipyard of another station is not taken', () async {
      final s = service({'/shipyard': shipyard});
      s.onEvent(
        ev('Docked', {
          'MarketID': 42,
          'StationServices': ['shipyard'],
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(session.station.isEmpty, isTrue);
    });

    test('the squadron, or none', () async {
      await service({
        '/squadron': <String, Object?>{},
      }).refresh(CapiEndpoint.squadron);
      expect(session.capi!.noSquadron, isTrue);
      expect(session.capi!.squadron, isNull);
      session.setCapi(null);
      await service({
        '/squadron': {'name': 'Fuel Rats'},
      }).refresh(CapiEndpoint.squadron);
      expect(session.capi!.squadron, 'Fuel Rats');
      expect(session.capi!.noSquadron, isFalse);
      final back = CapiState.tryFromJson(
        jsonDecode(jsonEncode(session.capi!.toJson())),
      )!;
      expect(back.squadron, 'Fuel Rats');
    });

    test('asks the host of the game the journal reports', () async {
      final hosts = <String>[];
      final s = CapiService(
        session: session,
        api: CompanionApi(
          client: () => MockClient((request) async {
            hosts.add(request.url.host);
            return http.Response(jsonEncode(profile), 200);
          }),
          token: () async => 't',
          cache: MemoryCache(),
        ),
      );
      s.onEvent(ev('Fileheader', {'gameversion': '3.8.0.407'}));
      await s.refresh(CapiEndpoint.profile, fresh: true);
      s.onEvent(ev('Fileheader', {'gameversion': '4.0.0.1904'}));
      await s.refresh(CapiEndpoint.fleetCarrier, fresh: true);
      expect(hosts, ['legacy-companion.orerve.net', 'companion.orerve.net']);
    });

    test('an account without a game account shows nothing', () async {
      await CapiService(
        session: session,
        api: CompanionApi(
          client: () => MockClient((_) async => http.Response('', 422)),
          token: () async => 't',
          cache: MemoryCache(),
        ),
      ).refresh(CapiEndpoint.profile);
      expect(session.capi!.status, CapiStatus.notLoggedIn);
    });

    test('old events of the replay ask nothing', () async {
      var asked = 0;
      final s = CapiService(
        session: session,
        api: CompanionApi(
          client: () => MockClient((_) async {
            asked++;
            return http.Response('{}', 200);
          }),
          token: () async => 't',
          cache: MemoryCache(),
        ),
      );
      s.onEvent(
        PlayerJournalEventRecord.fromJson({
          'timestamp': '2020-01-01T00:00:00Z',
          'event': 'Docked',
          'MarketID': 1,
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(asked, 0);
    });

    // A restart within a minute of docking: E.D.N.A. asked when it docked.
    test('recent events of the replay ask nothing either', () async {
      var asked = 0;
      final s = CapiService(
        session: session,
        api: CompanionApi(
          client: () => MockClient((_) async {
            asked++;
            return http.Response('{}', 200);
          }),
          token: () async => 't',
          cache: MemoryCache(),
        ),
      );
      s.onEvent(ev('Docked', {'MarketID': 1})..replayed = true);
      s.onEvent(ev('LoadGame')..replayed = true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(asked, 0);
    });
  });

  group('FleetView', () {
    testWidgets('asks to log in when nobody is', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FleetView(state: CapiState())),
        ),
      );
      expect(find.byKey(const ValueKey('capi-login')), findsOneWidget);
      expect(find.byKey(const ValueKey('fleet-ships')), findsNothing);
    });

    testWidgets('shows ships', (tester) async {
      String? shown;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FleetView(
              state: const CapiState(status: CapiStatus.ok),
              fleet: Fleet.combine(frontier: fleetFromProfile(profile)),
              onShowSystem: (s) => shown = s,
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('ship-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ship-1')));
      expect(shown, 'Shinrarta Dezhra');
    });
  });
}
