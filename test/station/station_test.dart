import 'package:edna/station/station_services.dart';
import 'package:edna/status/station_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(final String n, [final Map<String, dynamic>? m]) => {
  'timestamp': '2026-12-08T10:00:00Z',
  'event': n,
  ...?m,
};

void main() {
  final outfitting = {
    'StationName': 'Jameson',
    'StarSystem': 'Shinrarta Dezhra',
    'Items': [
      {'id': 1, 'Name': 'int_hyperdrive_size5_class5', 'BuyPrice': 1000},
      {'id': 2, 'Name': 'hpt_pulselaser_fixed_medium', 'BuyPrice': 500},
    ],
  };
  final shipyard = {
    'PriceList': [
      {'id': 1, 'ShipType': 'anaconda', 'ShipPrice': 9000},
    ],
  };

  test('companion files fill, leaving the station clears', () {
    final t = StationServicesTracker();
    expect(t.apply(ev('Outfitting'), companion: outfitting), isTrue);
    expect(t.state.modules.length, 2);
    expect(t.state.station, 'Jameson');
    expect(t.apply(ev('Shipyard'), companion: shipyard), isTrue);
    expect(t.state.ships.single.price, 9000);
    final back = StationServices.tryFromJson(t.state.toJson());
    expect(back!.toJson(), t.state.toJson());
    expect(t.apply(ev('Undocked')), isTrue);
    expect(t.state.isEmpty, isTrue);
    expect(t.apply(ev('Undocked')), isFalse);
  });

  testWidgets('page lists and searches', (tester) async {
    final t = StationServicesTracker()
      ..apply(ev('Outfitting'), companion: outfitting)
      ..apply(ev('Shipyard'), companion: shipyard);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StationView(services: t.state)),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (w) => w.key.toString().contains('station-module-'),
      ),
      findsNWidgets(2),
    );
    expect(
      find.byWidgetPredicate((w) => w.key.toString().contains('station-ship-')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('station-search')),
      'frame',
    );
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w.key.toString().contains('station-module-'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) => w.key.toString().contains('station-ship-')),
      findsNothing,
    );
  });

  test('Frontier\'s lists fill what the game did not show', () {
    final t = StationServicesTracker();
    t.apply(ev('Outfitting'), companion: outfitting);
    expect(
      t.useFrontierShipyard(
        station: 'Jameson',
        modules: const [OutfittingItem(item: 'int_x', price: 1)],
        ships: const [
          ShipyardItem(
            ship: 'cutter',
            price: 2,
            unavailable: 'Insufficient Rank',
          ),
        ],
      ),
      isTrue,
    );
    // The game's outfitting stays, the shipyard is Frontier's.
    expect(t.state.modules, hasLength(2));
    expect(t.state.modulesFromFrontier, isFalse);
    expect(t.state.ships.single.unavailable, 'Insufficient Rank');
    expect(t.state.shipsFromFrontier, isTrue);
    expect(
      StationServices.tryFromJson(t.state.toJson())!.toJson(),
      t.state.toJson(),
    );
    // Then the game's shipyard: its own list, its own prices.
    t.apply(ev('Shipyard'), companion: shipyard);
    expect(t.state.shipsFromFrontier, isFalse);
    expect(t.state.ships.single.ship, 'anaconda');
  });

  testWidgets('Frontier\'s lists say so; what the player may not buy, why', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StationView(
            services: StationServices(
              station: 'Haack Legacy',
              ships: [
                ShipyardItem(ship: 'sidewinder', price: 31200),
                ShipyardItem(
                  ship: 'cutter',
                  price: 208969451,
                  unavailable: 'Insufficient Rank',
                ),
              ],
              shipsFromFrontier: true,
            ),
          ),
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('station-ships-frontier')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('station-modules-frontier')),
      findsNothing,
    );
    expect(
      find.textContaining('Your navy rank is too low', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('empty state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: StationView(services: StationServices())),
      ),
    );
    expect(find.byKey(const ValueKey('station-empty')), findsOneWidget);
  });
}
