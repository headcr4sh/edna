import 'dart:convert';
import 'dart:io';

import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/station/station_services.dart';
import 'package:edna/status/cargo_page.dart';
import 'package:edna/status/station_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final market = {
  'StationName': 'Jameson',
  'StarSystem': 'Sol',
  'Items': [
    {
      'Name': '\$gold_name;',
      'Name_Localised': 'Gold',
      'Category_Localised': 'Metals',
      'BuyPrice': 0,
      'SellPrice': 12000,
      'MeanPrice': 10000,
      'Stock': 0,
      'Demand': 500,
    },
    {
      'Name': '\$grain_name;',
      'Name_Localised': 'Grain',
      'Category_Localised': 'Foods',
      'BuyPrice': 100,
      'SellPrice': 0,
      'MeanPrice': 200,
      'Stock': 900,
      'Demand': 0,
    },
  ],
};

void main() {
  test('market companion is parsed and survives a round trip', () {
    final t = StationServicesTracker();
    expect(t.apply({'event': 'Market'}, companion: market), isTrue);
    final gold = t.state.market.first;
    expect(gold.symbol, 'gold');
    expect(gold.wanted, isTrue);
    expect(gold.sellVsMean, 20);
    expect(t.state.market.last.forSale, isTrue);
    final back = StationServices.tryFromJson(t.state.toJson());
    expect(back!.toJson(), t.state.toJson());
    t.apply({'event': 'Outfitting'}, companion: {'Items': []});
    expect(t.state.market.length, 2);
  });

  test('sorting', () {
    final items = StationServicesTracker()
      ..apply({'event': 'Market'}, companion: market);
    final m = [...items.state.market];
    m.sort(sortMarket(MarketSort.name));
    expect(m.first.name, 'Gold');
    m.sort(sortMarket(MarketSort.buy));
    expect(m.first.name, 'Grain');
    m.sort(sortMarket(MarketSort.sell));
    expect(m.first.name, 'Gold');
    m.sort(sortMarket(MarketSort.mean));
    expect(m.first.name, 'Gold');
  });

  testWidgets('market panel filters and sorts', (tester) async {
    final t = StationServicesTracker()
      ..apply({'event': 'Market'}, companion: market);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StationView(services: t.state)),
      ),
    );
    expect(find.byKey(const ValueKey('market-gold')), findsOneWidget);
    expect(find.byKey(const ValueKey('market-grain')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('station-search')),
      'food',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('market-gold')), findsNothing);
    expect(find.byKey(const ValueKey('market-grain')), findsOneWidget);
  });

  testWidgets('market panel fits a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final t = StationServicesTracker()
      ..apply(
        {'event': 'Market'},
        companion: {
          ...market,
          'Items': [
            ...market['Items']! as List,
            // Bought and sold: two lines of prices next to it.
            {
              'Name': '\$painite_name;',
              'Name_Localised': 'Low Temperature Diamonds',
              'Category_Localised': 'Minerals',
              'BuyPrice': 1234567,
              'SellPrice': 1234567,
              'MeanPrice': 1000000,
              'Stock': 123456,
              'Demand': 123456,
            },
          ],
        },
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StationView(services: t.state)),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  test('nearby prices of a recorded Spansh answer', () {
    final data = jsonDecode(
      File('test/spansh/testdata/commodity_sell.json').readAsStringSync(),
    );
    final q = const NearbyQuery('Gold', 'Sol');
    final req = q.toRequest();
    expect((req['filters'] as Map)['market'], isNotEmpty);
    final best = q.parse(data);
    // The first recorded answer is a fleet carrier and is left out.
    expect(best.every((b) => b.station != 'X0H-3VV'), isTrue);
    for (var i = 1; i < best.length; i++) {
      expect(best[i - 1].price >= best[i].price, isTrue);
    }
    expect(q.parse('nonsense'), isEmpty);
  });

  test('where to buy: enough in stock, the nearest first, the pad', () {
    Map<String, Object?> station(String name, double ly, int supply) => {
      'name': name,
      'system_name': 'S$name',
      'type': name == 'FC' ? 'Drake-Class Carrier' : 'Coriolis Starport',
      'distance': ly,
      'has_large_pad': true,
      'market': [
        {
          'commodity': 'Steel',
          'buy_price': 3767,
          'sell_price': 3639,
          'supply': supply,
        },
      ],
    };
    const q = NearbyQuery('Steel', 'Sol', buying: true, minSupply: 700, pad: 2);
    final filters = q.toRequest()['filters']! as Map;
    expect(((filters['market'] as List).single as Map)['supply'], {
      'value': [700, 999999999],
      'comparison': '<=>',
    });
    expect(filters['medium_pads'], isNotNull);
    expect(filters['has_large_pad'], isNull);
    final found = q.parse({
      'results': [
        station('Far', 30, 900),
        station('FC', 1, 900),
        station('Near', 2, 800),
      ],
    });
    expect(found.map((m) => m.station), ['Near', 'Far']);
    expect(found.first.price, 3767);
    expect(found.first.supply, 800);
    expect(
      const NearbyQuery('Steel', 'Sol', buying: true).toRequest()['filters'],
      isNot(contains('medium_pads')),
    );
  });

  testWidgets('cargo asks for the best price nearby', (tester) async {
    final asked = <String>[];
    final hold = CargoHold(
      items: [CargoItem(symbol: 'gold', name: 'Gold', count: 5)],
      system: 'Sol',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CargoView(
            hold: hold,
            nearby: (c, s) async {
              asked.add('$c@$s');
              return [
                const NearbyMarket(
                  station: 'Hub',
                  system: 'Alpha',
                  price: 9000,
                  distanceLy: 12,
                ),
              ];
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('nearby-ask')));
    await tester.pumpAndSettle();
    expect(asked, ['Gold@Sol']);
    expect(find.byKey(const ValueKey('nearby-Hub')), findsOneWidget);
  });
}
