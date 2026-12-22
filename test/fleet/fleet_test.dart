import 'package:edna/fleet/fleet_tracker.dart';
import 'package:edna/status/fleet_page.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(final String n, [final Map<String, dynamic>? m]) => {
  'timestamp': '2026-12-08T10:00:00Z',
  'event': n,
  ...?m,
};

void main() {
  FleetTracker loaded() {
    final t = FleetTracker();
    t.apply(
      ev('StoredShips', {
        'StationName': 'Jameson Memorial',
        'StarSystem': 'Shinrarta Dezhra',
        'ShipsHere': [
          {'ShipID': 3, 'ShipType': 'anaconda', 'Name': 'Big', 'Value': 100},
        ],
        'ShipsRemote': [
          {
            'ShipID': 5,
            'ShipType': 'python',
            'StarSystem': 'Sol',
            'TransferPrice': 10,
            'TransferTime': 600,
            'Value': 50,
            'Hot': true,
          },
        ],
      }),
    );
    return t;
  }

  test('stored ships, sell and transfer', () {
    final t = loaded();
    expect(t.state.ships.length, 2);
    expect(t.state.ships.first.station, 'Jameson Memorial');
    expect(t.state.ships.last.system, 'Sol');
    expect(t.apply(ev('ShipyardTransfer', {'ShipID': 5})), isTrue);
    expect(t.state.ships.last.inTransit, isTrue);
    expect(t.apply(ev('ShipyardSell', {'SellShipID': 3})), isTrue);
    expect(t.state.ships.length, 1);
    expect(t.apply(ev('Music')), isFalse);
  });

  test('stored modules and JSON round trip', () {
    final t = loaded();
    t.apply(
      ev('StoredModules', {
        'StationName': 'X',
        'StarSystem': 'Sol',
        'Items': [
          {
            'Name': '\$int_engine_size5_class5_name;',
            'Name_Localised': 'Drive',
            'BuyPrice': 7,
            'EngineerModifications': 'x',
          },
          {'Name': 'y', 'InTransit': true},
        ],
      }),
    );
    expect(t.state.modules.length, 2);
    expect(t.state.modules.first.engineered, isTrue);
    expect(t.state.modules.last.inTransit, isTrue);
    expect(
      FleetState.tryFromJson(t.state.toJson())!.toJson(),
      t.state.toJson(),
    );
  });

  testWidgets('without Frontier the stored ships of the journal are listed', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FleetView(state: const CapiState(), fleet: loaded().state),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('stored-ship-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('fleet-ships')), findsNothing);
    expect(find.textContaining('Sol'), findsWidgets);
  });

  testWidgets('with Frontier every ship is listed once', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FleetView(
            state: CapiState(
              status: CapiStatus.ok,
              ships: [
                CapiShip(id: 1, type: 'cobramkiii', current: true),
                CapiShip(id: 5, type: 'asp', system: 'Sol'),
              ],
            ),
            fleet: FleetState(
              ships: [
                StoredShip(
                  id: 5,
                  type: 'asp',
                  system: 'Sol',
                  hot: true,
                  transferSeconds: 600,
                ),
              ],
              modules: [StoredModule(name: 'Drive', system: 'Sol')],
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('ship-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('stored-ships')), findsNothing);
    // What only the journal knows of it is told there, too.
    expect(find.textContaining('(hot)'), findsOneWidget);
    expect(find.text('Sol · transfer 10 min'), findsOneWidget);
    // The ships come first.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('fleet-ships'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('stored-modules'))).dy,
      ),
    );
  });
}
