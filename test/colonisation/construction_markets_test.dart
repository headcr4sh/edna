import 'dart:io';
import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/network/response_cache.dart';
import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/colonisation/market_cache.dart';
import 'dart:async';
import 'dart:convert';
import 'package:edna/colonisation/market_search_button.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edna/colonisation/construction_markets.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object> port(
  String name,
  int ly,
  int ls,
  String items, {
  int price = 10,
  int stock = 10,
}) => {
  'name': name,
  'distance': ly,
  'distance_to_arrival': ls,
  'system_name': 'Sol',
  'offers': {
    for (final item in items.split(' '))
      (commodityNameOf(item) ?? item).toLowerCase(): [price, stock],
  },
};

Future<MarketSearchResult> plan(String items, List<Object> ports) =>
    findConstructionMarkets(
      system: 'Sol',
      pad: null,
      needs: {
        for (final item in items.split(' ')) item: (name: item, quantity: 10),
      },
      cancelled: () => false,
      data: RemoteData(persist: false)..remote = (_, _) async => ports,
    );

void main() {
  test(
    'higher than MeanPrice is excluded, exact MeanPrice is allowed',
    () async {
      final result = await plan('steel', [
        port('Too high', 0, 1, 'steel', price: 4180),
        port('OK', 1, 1, 'steel', price: 4179),
      ]);
      expect(result.stations.single.station, 'OK');
    },
  );
  test('food and alcohol offers use the Frontier mean price ceiling', () async {
    for (final entry in const {
      'animalmeat': 1462,
      'beer': 350,
      'coffee': 1425,
      'fish': 613,
      'liquor': 774,
      'tea': 1603,
      'wine': 417,
    }.entries) {
      final result = await plan(entry.key, [
        port('Above', 0, 1, entry.key, price: entry.value + 1),
        port('At mean', 1, 1, entry.key, price: entry.value),
      ]);
      expect(result.stations.single.station, 'At mean', reason: entry.key);
    }
  });

  test(
    'newer visited empty inventory survives late replies and restart',
    () async {
      final dir = await Directory.systemTemp.createTemp('market');
      final cache = ResponseCache(
        file: () => File('${dir.path}/cache.db'),
        maxAge: const Duration(days: 30),
      );
      addTearDown(() async {
        await cache.close();
        await dir.delete(recursive: true);
      });
      final now = DateTime.now().toUtc();
      final old = {
        ...port('Old', 0, 1, 'steel'),
        'market_id': 1,
        'is_planetary': false,
        'large_pads': 1,
        'market_updated_at': now
            .subtract(const Duration(minutes: 10))
            .toIso8601String(),
      };
      final event = {
        'MarketID': 1,
        'StationName': 'Old',
        'StarSystem': 'Sol',
        'StationType': 'Orbis',
      };
      final file = {
        'timestamp': now.toIso8601String(),
        'MarketID': 1,
        'Items': [],
      };
      await rememberMarkets(cache, [old]);
      await rememberMarkets(cache, [visitedMarket(event, file, null, null)!]);
      await rememberMarkets(cache, [old]);
      final other = visitedMarket(
        {...event, 'MarketID': 2, 'StationName': 'New'},
        {
          ...file,
          'MarketID': 2,
          'Items': [
            {'Name': r'$steel_name;', 'Stock': 77, 'BuyPrice': 1777},
          ],
        },
        {
          'MarketID': 2,
          'LandingPads': {'Large': 1},
        },
        null,
      );
      await rememberMarkets(cache, [other!]);
      await cache.close();
      final data = RemoteData(cache: cache)
        ..direct = (kind, params) async =>
            kind == DataKind.spanshMarkets ? [old] : [];
      final result = await findConstructionMarkets(
        system: 'Sol',
        pad: 3,
        needs: const {'steel': (name: 'Steel', quantity: 1)},
        cancelled: () => false,
        data: data,
      );
      expect(result.stations.single.station, 'New');
      expect(result.stations.single.offers.single.stock, 77);
      expect((await cache.snapshots(marketPrefix)).length, 2);
    },
  );

  test(
    'a repeated first supplier page does not hide further orbital stock',
    () async {
      final pages = <int>[];
      final data = RemoteData(persist: false)
        ..remote = (_, params) async {
          final page = params['page'] as int;
          pages.add(page);
          if (page == 1) return [port('Bulk', 3, 2, 'water', stock: 101)];
          return [
            for (var i = 0; i < 100; i++) port('P$i', 1, 1, 'water', stock: 1),
          ];
        };
      final result = await findConstructionMarkets(
        system: 'Sol',
        pad: null,
        needs: const {'water': (name: 'Water', quantity: 101)},
        cancelled: () => false,
        data: data,
      );
      expect(pages, [0, 0, 1]);
      expect(result.stops, 1);
      expect(result.stations.first.station, 'Bulk');
    },
  );

  test('two complementary markets beat the greedy three-stop plan', () async {
    final result = await plan('water steel gold silver copper aluminium', [
      port('Tempting', 1, 1, 'water steel gold silver'),
      port('A', 20, 100, 'water steel copper'),
      port('B', 25, 150, 'gold silver aluminium'),
      for (var i = 1; i <= 12; i++) port('Extra $i', i, 1, 'water'),
    ]);
    expect(result.stops, 2);
    expect(result.stations.take(2).map((s) => s.station), ['A', 'B']);
  });
  test(
    'LY, arrival distance and total purchase cost break ties in order',
    () async {
      final result = await plan('water steel', [
        port('Far', 2, 1, 'water steel', price: 1),
        port('Cruise', 1, 200, 'water steel', price: 2),
        port('Expensive', 1, 100, 'water steel', price: 10),
        port('Winner', 1, 100, 'water steel', price: 5),
      ]);
      expect(result.stops, 1);
      expect(result.stations.first.station, 'Winner');
    },
  );
  test('two stops within carrier range beat one farther away', () async {
    final result = await plan('water steel', [
      port('Far', 501, 1, 'water steel'),
      port('Near', 450, 1, 'water'),
      port('Limit', 500, 1, 'steel'),
    ]);
    expect(result.stops, 2);
    expect(result.stations.map((s) => s.station), ['Near', 'Limit', 'Far']);
    expect(result.stations.last.buy, isEmpty);
  });

  test(
    'use nearby ground stock before distant orbit and only buy the deficit',
    () async {
      final data = RemoteData(persist: false)
        ..remote = (_, params) async {
          final types =
              ((params['filters'] as Map)['type'] as Map)['value'] as List;
          return types.contains('Settlement')
              ? [port('Ground', 300, 1, 'water', stock: 4)]
              : [
                  port('Orbit', 500, 1, 'steel'),
                  port('Far', 501, 1, 'water steel'),
                ];
        };
      final result = await findConstructionMarkets(
        system: 'Sol',
        pad: null,
        needs: const {
          'water': (name: 'Water', quantity: 10),
          'steel': (name: 'Steel', quantity: 10),
        },
        cancelled: () => false,
        data: data,
      );
      expect(result.shortfall, isEmpty);
      expect(
        {for (final s in result.stations) s.station: s.buy},
        {
          'Ground': {'water': 4},
          'Orbit': {'steel': 10},
          'Far': {'water': 6},
        },
      );
    },
  );

  test(
    'distant suppliers remain available when there are no nearer offers',
    () async {
      final result = await plan('water', [
        port('Far', 600, 1, 'water', stock: 7),
      ]);
      expect(result.stations.single.buy, {'water': 7});
      expect(result.shortfall.values.single, 3);
    },
  );

  test('surface suppliers only cover quantities missing in orbit', () async {
    final data = RemoteData(persist: false)
      ..remote = (_, params) async {
        final types =
            ((params['filters'] as Map)['type'] as Map)['value'] as List;
        return types.contains('Settlement')
            ? [port('Ground', 0, 1, 'water steel', price: 1)]
            : [
                port('Orbit', 20, 50, 'steel'),
                port('Partial', 10, 20, 'water', stock: 4),
              ];
      };
    final result = await findConstructionMarkets(
      system: 'Sol',
      pad: null,
      needs: const {
        'water': (name: 'Water', quantity: 10),
        'steel': (name: 'Steel', quantity: 10),
      },
      cancelled: () => false,
      data: data,
    );
    expect(result.shortfall, isEmpty);
    expect(result.stations.firstWhere((s) => s.station == 'Ground').buy, {
      'water': 6,
    });
  });

  test(
    'drops a stop if later suppliers cover all its partial stocks',
    () async {
      final data = RemoteData(persist: false)
        ..remote = (_, _) async => [
          for (final n in [1, 2, 3])
            {
              'market_id': n,
              'name': 'Port $n',
              'system_name': 'Sol',
              'distance': n,
              'offers': {
                if (n != 3) 'steel': [10, n == 1 ? 1 : 10],
                if (n != 2) 'water': [20, n == 1 ? 1 : 10],
              },
            },
        ];
      final result = await findConstructionMarkets(
        system: 'Sol',
        pad: null,
        needs: const {
          'steel': (name: 'Steel', quantity: 10),
          'water': (name: 'Water', quantity: 10),
        },
        data: data,
        cancelled: () => false,
      );
      expect(result.stops, 2);
      expect(result.stations.last.station, 'Port 1');
    },
  );

  testWidgets('open search tracks trades by ID without replacing rows', (
    tester,
  ) async {
    final session = SessionStorage();
    final previous = (session.colonisation, session.cargo, session.station);
    addTearDown(() {
      session.colonisationPart.state = previous.$1;
      session.stationPart.services = previous.$3;
      session.setCargo(previous.$2);
    });
    session.colonisationPart.state = ColonisationState(
      depots: [
        ConstructionDepot(
          marketId: 99,
          updated: DateTime.utc(2026),
          system: 'Sol',
          resources: const [
            ConstructionResource(
              symbol: 'steel',
              name: 'Steel',
              required: 8,
              provided: 0,
            ),
          ],
        ),
      ],
    );
    var requests = 0;
    final data = RemoteData(persist: false)
      ..remote = (_, _) async {
        requests++;
        return [
          {
            'name': 'Old Port',
            'market_id': 5,
            'distance': 1,
            'system_name': 'Lave',
            'offers': {
              'steel': [900, 20],
            },
          },
        ];
      };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarketSearchButton(
            data: data,
            system: 'Sol',
            needs: const {'steel': (name: 'Steel', quantity: 8)},
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    expect(find.text('Old Port'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    final tracker = StationServicesTracker();
    final now = DateTime.now().toUtc().toIso8601String();
    Future<void> update(Map<String, dynamic> event, int count) async {
      tracker.apply({'timestamp': now, 'MarketID': 5, ...event});
      session.stationPart.services = StationServices.tryFromJson(
        tracker.state.toJson(),
      )!;
      session.setCargo(
        CargoHold(
          items: [CargoItem(symbol: 'steel', name: 'Steel', count: count)],
        ),
      );
      await tester.pumpAndSettle();
    }

    await update({
      'event': 'Market',
      'StationName': 'New Port',
      'Items': [
        {'Name': 'steel', 'Stock': 8, 'BuyPrice': 850},
      ],
    }, 0);
    expect(find.text('New Port'), findsOneWidget);
    expect(find.textContaining('Just now'), findsOneWidget);
    expect(find.text('850 CR'), findsOneWidget);
    await update({
      'event': 'MarketBuy',
      'Type': 'steel',
      'Count': 8,
      'BuyPrice': 855,
    }, 8);
    expect(find.text('0'), findsNWidgets(2));
    expect(find.text('855 CR'), findsOneWidget);
    await tester.tap(find.text('All results'));
    await tester.pumpAndSettle();
    expect(find.text('New Port'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    await update({
      'event': 'MarketSell',
      'Type': 'steel',
      'Count': 3,
      'SellPrice': 700,
    }, 5);
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.text('Suggested stops'));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsNWidgets(2));
    expect(find.text('855 CR'), findsOneWidget);
    expect(requests, 1);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
  });

  testWidgets('search loads once and displays fixed prices and alternatives', (
    tester,
  ) async {
    final answer = Completer<Object?>();
    final data = RemoteData(persist: false)..remote = (_, _) => answer.future;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarketSearchButton(
            data: data,
            system: 'Sol',
            needs: const {'steel': (name: 'Steel', quantity: 1)},
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.complete([
      for (final name in ['Galileo', 'Daedalus'])
        {
          'name': name,
          'body_name': 'Sol 7 a',
          'is_planetary': name == 'Galileo',
          'distance': 0,
          'system_name': 'Sol',
          'offers': {
            'steel': [900, 400],
          },
        },
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Galileo (on 7a)'), findsOneWidget);
    expect(find.byIcon(Icons.copy), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Sol')).dx,
      lessThan(tester.getTopLeft(find.text('Galileo (on 7a)')).dx),
    );
    expect(find.text('Daedalus'), findsNothing);
    expect(find.text('4,179 CR'), findsOneWidget);
    await tester.tap(find.text('All results'));
    await tester.pumpAndSettle();
    expect(find.text('Daedalus'), findsOneWidget);
    expect(find.text('Galileo (on 7a)'), findsOneWidget);
    expect(find.text('Average'), findsNWidgets(2));
    expect(find.text('4,179 CR'), findsNWidgets(2));
    expect(find.text('Min / Avg / Max'), findsNothing);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsOneWidget);
  });

  test('a complementary station comes before a nearer duplicate', () async {
    final data = RemoteData(persist: false)
      ..remote = (_, _) async => [
        for (final distance in [1, 2, 3])
          {
            'market_id': distance,
            'name': 'Port $distance',
            'system_name': 'Sol',
            'distance': distance,
            'offers': {
              if (distance < 3) 'steel': [10, 5],
              if (distance == 2) 'water': [20, 4],
              if (distance == 3) 'gold': [30, 1],
            },
          },
      ];
    final result = await findConstructionMarkets(
      system: 'Sol',
      pad: null,
      needs: const {
        'steel': (name: 'Steel', quantity: 5),
        'water': (name: 'Water', quantity: 4),
        'gold': (name: 'Gold', quantity: 1),
      },
      data: data,
      cancelled: () => false,
    );
    expect(result.stops, 2);
    expect(result.stations.map((s) => s.station), [
      'Port 2',
      'Port 3',
      'Port 1',
    ]);
  });
  test(
    'each Spansh reply covers all items, without counting a market twice',
    () async {
      final queries = <String?>[];
      final data = RemoteData(persist: false)
        ..remote = (kind, params) async {
          expect(kind, DataKind.spanshMarkets);
          expect(params['reference_system'], 'Sol');
          final filters = params['filters'] as Map;
          expect(filters['has_large_pad'], {'value': true});
          final market = filters['market'] as List?;
          queries.add(market?.first['name'] as String?);
          return [
            {
              'name': 'A',
              'system_name': 'Sol',
              'market_id': 1,
              'distance': 0,
              'offers': {
                'steel': [100, 3],
              },
            },
            if (queries.length == 2)
              {
                'name': 'B',
                'system_name': 'Test',
                'market_id': 2,
                'distance': 2,
                'offers': {
                  'steel': [200, 7],
                  'water': [5, 10],
                },
              },
          ];
        };
      final result = await findConstructionMarkets(
        system: 'Sol',
        pad: 3,
        needs: const {
          'steel': (name: 'Stahl', quantity: 10),
          'water': (name: 'Wasser', quantity: 5),
          'gold': (name: 'Gold', quantity: 1),
        },
        cancelled: () => false,
        data: data,
      );
      expect(queries, [null, 'Steel', 'Gold', 'Gold']);
      expect(result.stations.length, 2);
      expect(result.shortfall, {'Gold': 1});
      expect(result.stations.first.station, 'B');
      expect(result.stations.first.offers.first.name, 'Stahl');
      expect(result.stops, 2);
    },
  );

  test(
    'compact station data keeps stocked sales only and excludes carriers',
    () {
      final answer = decodeConstructionMarkets(
        jsonEncode({
          'results': [
            for (final type in ['Fleet Carrier', 'Orbis Starport'])
              {
                'name': 'A',
                'type': type,
                'body_name': 'Mercury',
                'market': [
                  {'commodity': 'Steel', 'supply': 5, 'buy_price': 7},
                  {'commodity': 'Water', 'supply': 0, 'buy_price': 10},
                  {'commodity': 'Gold', 'supply': 5, 'buy_price': 0},
                ],
              },
          ],
        }),
      );
      expect((answer.single as Map)['body_name'], 'Mercury');
      expect((answer.single as Map)['offers'], {
        'steel': [7, 5],
      });
    },
  );
}
