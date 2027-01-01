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
    const frontier = StationServices(
      station: 'Jameson',
      modules: [OutfittingItem(item: 'int_x', price: 1)],
      ships: [
        ShipyardItem(
          ship: 'cutter',
          price: 2,
          unavailable: 'Insufficient Rank',
        ),
      ],
    );
    var shown = t.state.withFrontier(frontier);
    // The game's outfitting stays, the shipyard is Frontier's.
    expect(shown.modules, hasLength(2));
    expect(shown.modulesFromFrontier, isFalse);
    expect(shown.ships.single.unavailable, 'Insufficient Rank');
    expect(shown.shipsFromFrontier, isTrue);
    expect(
      StationServices.tryFromJson(shown.toJson())!.toJson(),
      shown.toJson(),
    );
    // Then the game's shipyard: its own list, its own prices.
    t.apply(ev('Shipyard'), companion: shipyard);
    shown = t.state.withFrontier(frontier);
    expect(shown.shipsFromFrontier, isFalse);
    expect(shown.ships.single.ship, 'anaconda');
  });

  test('leaving the game keeps the station, being elsewhere does not', () {
    final t = StationServicesTracker()
      ..apply(ev('Outfitting'), companion: outfitting);
    expect(t.apply(ev('Shutdown')), isFalse);
    final here = {'Docked': true, 'StationName': 'Jameson'};
    expect(t.apply(ev('Location', here)), isFalse);
    expect(t.state.modules, hasLength(2));
    expect(
      t.apply(ev('Location', {...here, 'StationName': 'Galileo'})),
      isTrue,
    );
    expect(t.state.isEmpty, isTrue);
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
