import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/cargo/cargo_service.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/network/response_cache.dart' show ResponseCache;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/cargo_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../mock_preferences.dart';

PlayerJournalEventRecord ev(final Map<String, dynamic> json) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-07T10:00:00Z',
      ...json,
    });

const inventory = [
  {'Name': 'gold', 'Name_Localised': 'Gold', 'Count': 4, 'Stolen': 0},
  {'Name': 'drones', 'Name_Localised': 'Limpet', 'Count': 10, 'Stolen': 0},
  {'Name': 'tea', 'Count': 2, 'Stolen': 0, 'MissionID': 77},
];

/// Waits until [done], for at most five seconds of real time: the cache of
/// EDSM's answers is SQLite, which does real I/O.
Future<void> until(final bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('CargoTracker', () {
    test('takes the hold from Cargo events of the ship', () {
      final tracker = CargoTracker();
      expect(
        tracker.apply({
          'event': 'Cargo',
          'Vessel': 'Ship',
          'Inventory': inventory,
        }),
        isTrue,
      );
      expect(tracker.items.map((i) => (i.symbol, i.count)), [
        ('drones', 10),
        ('gold', 4),
        ('tea', 2),
      ]);
      expect(tracker.items.last.name, 'Tea');
      expect(tracker.items.last.forSale, isFalse);
      // An SRV has a hold of its own.
      expect(
        tracker.apply({'event': 'Cargo', 'Vessel': 'SRV', 'Inventory': []}),
        isFalse,
      );
      expect(tracker.items, hasLength(3));
      // Without inventory, Cargo.json tells - attached to the event by the
      // source of the journal, unless the event is older than the file.
      expect(tracker.apply({'event': 'Cargo', 'Vessel': 'Ship'}), isFalse);
      expect(tracker.items, hasLength(3));
      expect(
        tracker.apply(
          {'event': 'Cargo', 'Vessel': 'Ship'},
          companion: {
            'Inventory': [inventory.first],
          },
        ),
        isTrue,
      );
      expect(tracker.items.single.symbol, 'gold');
      expect(tracker.apply({'event': 'Loadout', 'CargoCapacity': 64}), isTrue);
      expect(tracker.capacity, 64);
    });

    test('market names are cargo symbols', () {
      expect(commoditySymbol(r'$gold_name;'), 'gold');
      expect(commoditySymbol('Drones'), 'drones');
    });
  });

  test('the hold survives JSON, and is part of the game state', () {
    const hold = CargoHold(
      items: [
        CargoItem(symbol: 'gold', name: 'Gold', count: 4, stolen: 1),
        CargoItem(symbol: 'tea', name: 'Tea', count: 2, missionId: 7),
      ],
      capacity: 16,
      system: 'Lave',
      offers: {
        'gold': [
          CargoOffer(station: 'Lave Station', sellPrice: 9000, live: true),
        ],
      },
      prices: CargoPrices.known,
    );
    final back = CargoHold.tryFromJson(hold.toJson())!;
    expect(jsonEncode(back.toJson()), jsonEncode(hold.toJson()));
    expect(back.used, 6);
    expect(back.value, 36000, reason: 'mission cargo is not the player’s');

    final state = GameStateMessage.tryDecode(
      GameStateMessage(
        loading: false,
        running: true,
        status: PlayerJournal().status,
        journal: const {},
        cargo: hold.toJson(),
      ).encode(),
    )!;
    expect(CargoHold.tryFromJson(state.cargo)!.items, hasLength(2));
  });

  group('CargoService', () {
    late Directory dir;
    late ResponseCache cache;
    late SessionStorage session;
    var edsmRequests = <String>[];

    final settings = EdnaAppSettings();
    setUp(() async {
      mockPreferences();
      await settings.initialize();
      settings.pilotActivity = PilotActivity.trading;
      dir = Directory.systemTemp.createTempSync('edna_cargo');
      cache = ResponseCache(
        file: () => File('${dir.path}/edsm.db'),
        maxAge: const Duration(days: 1),
      );
      session = SessionStorage()..clear();
      edsmRequests = [];
    });

    tearDown(() async {
      await cache.close();
      dir.deleteSync(recursive: true);
    });

    CargoService service(final http.Client client) => CargoService(
      api: EdsmApi(client: client, cache: cache),
    );

    http.Client edsm() => MockClient((request) async {
      edsmRequests.add(
        '${request.url.path} ${request.url.queryParameters['stationName'] ?? ''}'
            .trim(),
      );
      if (request.url.path == '/api-system-v1/stations') {
        return http.Response(
          jsonEncode({
            'stations': [
              {
                'name': 'Far Settlement',
                'type': 'Odyssey Settlement',
                'haveMarket': true,
                'distanceToArrival': 10,
              },
              {
                'name': 'Lave Station',
                'type': 'Orbis Starport',
                'haveMarket': true,
                'distanceToArrival': 300,
              },
              {'name': 'X1Y-2ZZ', 'type': 'Fleet Carrier', 'haveMarket': true},
              {'name': 'No Market', 'type': 'Outpost', 'haveMarket': false},
            ],
          }),
          200,
        );
      }
      final station = request.url.queryParameters['stationName'];
      return http.Response(
        jsonEncode({
          'commodities': [
            {
              'id': 'gold',
              'name': 'Gold',
              'sellPrice': station == 'Lave Station' ? 9500 : 9100,
              'demand': 100,
            },
            {'id': 'drones', 'name': 'Limpet', 'sellPrice': 0, 'demand': 0},
          ],
        }),
        200,
      );
    });

    void jumpTo(
      final String system, {
      final int? population,
      final String event = 'FSDJump',
    }) {
      final changed = session.jumpLog.apply(
        ev({
          'event': event,
          'StarSystem': system,
          'StarPos': [0.0, 0.0, 0.0],
          'Population': ?population,
        }),
      );
      if (changed) session.jumpLogChanges.value++;
    }

    void cargoEvent(
      final Map<String, dynamic> json, {
      final Map<String, dynamic>? companion,
    }) {
      session.cargoTracker.apply(json, companion: companion);
      session.cargoChanges.value++;
    }

    void setInventory(final List<Map<String, Object>> items) {
      cargoEvent({'event': 'Cargo', 'Vessel': 'Ship', 'Inventory': items});
    }

    test(
      'asks once per visit, including when Trading is selected late',
      () async {
        settings.pilotActivity = PilotActivity.exploration;
        final s = service(edsm())..start(session);
        addTearDown(s.stop);
        setInventory(inventory);
        jumpTo('Lave');
        await pumpEventQueue();
        expect(session.cargo!.prices, CargoPrices.none);
        expect(edsmRequests, isEmpty);

        settings.pilotActivity = PilotActivity.trading;
        await until(() => session.cargo!.prices == CargoPrices.known);
        expect(edsmRequests, hasLength(3));
        settings.pilotActivity = PilotActivity.cruising;
        await pumpEventQueue();
        settings.pilotActivity = PilotActivity.trading;
        await pumpEventQueue();
        expect(session.cargo!.prices, CargoPrices.known);
        expect(edsmRequests, hasLength(3));

        jumpTo('Diso');
        await until(() => session.cargo!.prices == CargoPrices.known);
        expect(edsmRequests, hasLength(6));
      },
    );

    test('pauses between requests and does not retry failed markets', () async {
      final requests = <String>[];
      final s = service(
        MockClient((request) async {
          final station = request.url.queryParameters['stationName'];
          requests.add(station ?? 'list');
          if (station == null) {
            return http.Response(
              '{"stations":[{"name":"Port","haveMarket":true}]}',
              200,
            );
          }
          return http.Response('', 502);
        }),
      )..start(session);
      addTearDown(s.stop);
      jumpTo('Lave');
      setInventory(inventory);
      expect(session.cargo!.prices, CargoPrices.loading);
      settings.pilotActivity = PilotActivity.cruising;
      await until(() => session.cargo!.prices == CargoPrices.none);
      expect(requests, ['list']);
      settings.pilotActivity = PilotActivity.trading;
      await until(() => session.cargo!.prices == CargoPrices.unavailable);
      settings.pilotActivity = PilotActivity.cruising;
      await pumpEventQueue();
      settings.pilotActivity = PilotActivity.trading;
      await pumpEventQueue();
      expect(session.cargo!.prices, CargoPrices.unavailable);
      expect(requests, ['list', 'Port']);
    });

    test('prices the hold at the markets of the system', () async {
      final s = service(edsm())..start(session);
      addTearDown(s.stop);
      jumpTo('Lave');
      // Cargo.json holds the inventory the event leaves out.
      cargoEvent(
        {'event': 'Cargo', 'Vessel': 'Ship', 'Count': 16},
        companion: {'event': 'Cargo', 'Vessel': 'Ship', 'Inventory': inventory},
      );
      expect(session.cargo!.items, hasLength(3));
      expect(session.cargo!.prices, CargoPrices.loading);

      await until(() => session.cargo!.prices != CargoPrices.loading);
      final hold = session.cargo!;
      expect(hold.prices, CargoPrices.known);
      expect(edsmRequests, [
        '/api-system-v1/stations',
        // Large stations first, no fleet carriers, only markets.
        '/api-system-v1/stations/market Lave Station',
        '/api-system-v1/stations/market Far Settlement',
      ]);
      expect(hold.offers['gold']!.map((o) => (o.station, o.sellPrice)), [
        ('Lave Station', 9500),
        ('Far Settlement', 9100),
      ]);
      expect(hold.offers['drones'], isNull, reason: 'nobody buys limpets');
      expect(hold.offers['tea'], isNull, reason: 'mission cargo');
      expect(hold.value, 4 * 9500);

      // The market the player opens beats what EDSM heard.
      cargoEvent(
        {
          'event': 'Market',
          'MarketID': 5,
          'StationName': 'Far Settlement',
          'StarSystem': 'Lave',
        },
        companion: {
          'MarketID': 5,
          'StationName': 'Far Settlement',
          'StarSystem': 'Lave',
          'Items': [
            {'Name': r'$gold_name;', 'SellPrice': 9900, 'Demand': 3},
          ],
        },
      );
      final best = session.cargo!.offers['gold']!.first;
      expect(
        (best.station, best.sellPrice, best.live),
        ('Far Settlement', 9900, true),
      );
      expect(session.cargo!.offers['gold'], hasLength(2));
    });

    test('EDSM is not asked while there is nothing to sell', () async {
      final s = service(edsm())..start(session);
      addTearDown(s.stop);
      jumpTo('Lave');
      setInventory([inventory.last]);
      await pumpEventQueue();
      expect(edsmRequests, isEmpty);
      expect(session.cargo!.prices, CargoPrices.none);
    });

    test(
      'limpets and mission cargo alone do not trigger price lookups',
      () async {
        final s = service(edsm())..start(session);
        addTearDown(s.stop);
        setInventory([inventory[1]]);
        jumpTo('Lave', population: 1000);
        expect(session.cargo!.items.single.symbol, 'drones');
        expect(session.cargo!.prices, CargoPrices.none);
        setInventory([inventory[1], inventory.last]);
        expect(session.cargo!.prices, CargoPrices.none);
        expect(edsmRequests, isEmpty);

        setInventory(inventory);
        await until(() => session.cargo!.prices != CargoPrices.loading);
        expect(session.cargo!.offers['gold']!.first.sellPrice, 9500);
      },
    );

    test(
      'skips markets only when the system is known to be unpopulated',
      () async {
        final s = service(edsm())..start(session);
        addTearDown(s.stop);
        setInventory(inventory);
        jumpTo('Qiefua NZ-M d8-35', population: 0);
        expect(session.cargo!.prices, CargoPrices.none);
        setInventory([inventory.first]);
        expect(session.cargo!.items.single.symbol, 'gold');
        expect(session.cargo!.prices, CargoPrices.none);
        expect(edsmRequests, isEmpty);

        jumpTo('Lave');
        await until(() => session.cargo!.prices != CargoPrices.loading);
        expect(session.cargo!.prices, CargoPrices.known);
        expect(edsmRequests, hasLength(3));
      },
    );

    test(
      'a population update can enable markets without another jump',
      () async {
        final s = service(edsm())..start(session);
        addTearDown(s.stop);
        jumpTo('Lave', event: 'CarrierJump', population: 0);
        jumpTo('Lave', event: 'Location');
        setInventory(inventory);
        expect(session.cargo!.prices, CargoPrices.none);
        jumpTo('Lave', event: 'Location', population: 1000);
        expect(session.jumpLog.jumps, hasLength(1));
        await until(() => session.cargo!.prices != CargoPrices.loading);
        expect(session.cargo!.prices, CargoPrices.known);
      },
    );

    test('says so when EDSM cannot be reached', () async {
      final s = service(MockClient((_) async => http.Response('', 503)))
        ..start(session);
      addTearDown(s.stop);
      jumpTo('Lave');
      setInventory(inventory);
      await until(() => session.cargo!.prices != CargoPrices.loading);
      expect(session.cargo!.prices, CargoPrices.unavailable);
    });
  });

  testWidgets('the cargo page shows the hold and the best prices', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CargoView(
            hold: CargoHold(
              items: [
                CargoItem(symbol: 'gold', name: 'Gold', count: 4),
                CargoItem(symbol: 'tea', name: 'Tea', count: 2, missionId: 7),
              ],
              capacity: 16,
              system: 'Lave',
              offers: {
                'gold': [
                  CargoOffer(station: 'Lave Station', sellPrice: 9500),
                  CargoOffer(station: 'Far Settlement', sellPrice: 9100),
                ],
              },
              prices: CargoPrices.known,
            ),
          ),
        ),
      ),
    );
    expect(find.text('6 of 16'), findsOneWidget);
    expect(find.text('Worth 38,000 CR in Lave'), findsOneWidget);
    expect(find.text('9,500 CR each at Lave Station'), findsOneWidget);
    expect(find.text('2  Tea  (mission)'), findsOneWidget);
    // The other offers show when the commodity is opened.
    await tester.tap(find.byKey(const PageStorageKey('cargo-gold')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Far Settlement'), findsOneWidget);
  });
}
