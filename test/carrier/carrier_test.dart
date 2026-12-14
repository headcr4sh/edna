import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/status/carrier_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  final String name, [
  final Map<String, dynamic>? more,
]) => {'timestamp': '2026-12-08T10:00:00Z', 'event': name, ...?more};

void main() {
  test('stats, finance, fuel and docking are folded', () {
    final t = CarrierTracker();
    expect(t.state.isKnown, isFalse);
    expect(
      t.apply(
        ev('CarrierStats', {
          'CarrierID': 1,
          'Callsign': 'X7Z-99Q',
          'Name': 'Nostromo',
          'FuelLevel': 250,
          'JumpRangeCurr': 400.0,
          'DockingAccess': 'all',
          'AllowNotorious': false,
          'Finance': {
            'CarrierBalance': 5000,
            'ReserveBalance': 1000,
            'AvailableBalance': 4000,
            'TaxRate': 5,
          },
          'SpaceUsage': {'TotalCapacity': 25000, 'FreeSpace': 20000},
          'Crew': [
            {'CrewRole': 'Refuel', 'Activated': true, 'Enabled': true},
            {'CrewRole': 'Repair', 'Activated': false},
          ],
        }),
      ),
      isTrue,
    );
    final s = t.state;
    expect(s.isKnown, isTrue);
    expect(s.name, 'Nostromo');
    expect(s.tritium, 250);
    expect(s.available, 4000);
    expect(s.services.length, 2);
    t.apply(ev('CarrierDepositFuel', {'Total': 300}));
    expect(t.state.tritium, 300);
    t.apply(
      ev('CarrierDockingPermission', {
        'DockingAccess': 'friends',
        'AllowNotorious': true,
      }),
    );
    expect(t.state.dockingAccess, 'friends');
    t.apply(
      ev('CarrierCrewServices', {
        'CrewRole': 'Repair',
        'Operation': 'Activate',
      }),
    );
    expect(t.state.services.last.activated, isTrue);
    t.apply(
      ev('CarrierCrewServices', {'CrewRole': 'Repair', 'Operation': 'Pause'}),
    );
    expect(t.state.services.last.enabled, isFalse);
  });

  test('jump request, countdown, cancel and jump', () {
    final t = CarrierTracker();
    t.apply(
      ev('CarrierStats', {'CarrierID': 34, 'Name': 'A', 'Callsign': 'C'}),
    );
    t.apply(
      ev('CarrierJumpRequest', {
        'SystemName': 'Sol',
        'SystemAddress': 9007199254740993,
        'DepartureTime': '2026-12-08T10:10:00Z',
      }),
    );
    final now = DateTime.utc(2026, 12, 8, 10, 5);
    expect(t.state.pendingJump(now)?.system, 'Sol');
    expect(
      CarrierState.tryFromJson(t.state.toJson())?.pendingJump(now)?.address,
      '9007199254740993',
    );
    expect(t.state.countdown(now), const Duration(minutes: 5));
    t.apply(ev('CarrierJumpCancelled', {'CarrierID': 55}));
    t.apply(ev('CarrierJumpCancelled', {'CarrierType': 'SquadronCarrier'}));
    t.apply(ev('CarrierJump', {'MarketID': 55, 'StarSystem': 'Other'}));
    expect(t.state.pendingJump(now)?.system, 'Sol');
    t.apply(ev('CarrierJumpCancelled'));
    expect(t.state.pendingJump(now), isNull);
    t.apply(
      ev('CarrierJumpRequest', {
        'SystemName': 'Sol',
        'DepartureTime': '2026-12-08T10:10:00Z',
      }),
    );
    t.apply(ev('CarrierJump', {'StarSystem': 'Sol'}));
    expect(t.state.system, 'Sol');
    expect(t.state.pendingJump(now), isNull);
  });

  test('decommission and JSON round trip', () {
    final t = CarrierTracker();
    t.apply(ev('CarrierStats', {'Name': 'A', 'Callsign': 'C'}));
    t.apply(ev('CarrierDecommission', {'ScrapTime': 1800000000}));
    expect(t.state.pendingDecommission, isTrue);
    final back = CarrierState.tryFromJson(t.state.toJson());
    expect(back?.toJson(), t.state.toJson());
    t.apply(ev('CarrierCancelDecommission'));
    expect(t.state.pendingDecommission, isFalse);
  });

  testWidgets('view shows the countdown and services', (tester) async {
    final t = CarrierTracker();
    t.apply(
      ev('CarrierStats', {
        'Name': 'Nostromo',
        'Callsign': 'X7Z-99Q',
        'FuelLevel': 100,
        'Crew': [
          {'CrewRole': 'Refuel', 'Activated': true, 'Enabled': true},
        ],
      }),
    );
    t.apply(
      ev('CarrierJumpRequest', {
        'SystemName': 'Sol',
        'DepartureTime': '2026-12-08T10:10:00Z',
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CarrierView(
            carrier: t.state,
            now: DateTime.utc(2026, 12, 8, 10, 5),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('carrier-jump')), findsOneWidget);
    expect(find.textContaining('05:00'), findsOneWidget);
    expect(find.byKey(const ValueKey('service-Refuel')), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CarrierView(carrier: CarrierState())),
      ),
    );
    expect(find.textContaining('No fleet carrier'), findsOneWidget);
  });

  test('cargo moves at a carrier count on top of what CAPI told', () {
    final t = CarrierTracker();
    Map<String, dynamic> at(
      final String time,
      final String name, [
      final Map<String, dynamic>? more,
    ]) => {...ev(name, more), 'timestamp': '2026-12-08T$time:00Z'};
    // Before what CAPI told: already counted there.
    t.apply(
      at('09:00', 'Docked', {'StationType': 'FleetCarrier', 'MarketID': 42}),
    );
    t.apply(
      at('09:01', 'CargoTransfer', {
        'Transfers': [
          {'Type': 'steel', 'Count': 999, 'Direction': 'tocarrier'},
        ],
      }),
    );
    t.apply(
      at('10:01', 'CargoTransfer', {
        'Transfers': [
          {'Type': 'steel', 'Count': 200, 'Direction': 'tocarrier'},
          {'Type': 'water', 'Count': 50, 'Direction': 'toship'},
          {'Type': 'steel', 'Count': 7, 'Direction': 'tosrv'},
        ],
      }),
    );
    t.apply(
      at('10:02', 'MarketSell', {
        'MarketID': 42,
        'Type': 'aluminium',
        'Count': 30,
      }),
    );
    t.apply(
      at('10:03', 'MarketBuy', {
        'MarketID': 42,
        'Type': 'titanium',
        'Count': 10,
      }),
    );
    t.apply(at('10:04', 'Undocked'));
    // Elsewhere than at a carrier: not counted.
    t.apply(at('10:05', 'Docked', {'StationType': 'Coriolis', 'MarketID': 7}));
    t.apply(
      at('10:06', 'MarketSell', {'MarketID': 7, 'Type': 'steel', 'Count': 5}),
    );
    t.apply(
      at('10:07', 'CargoTransfer', {
        'Transfers': [
          {'Type': 'steel', 'Count': 5, 'Direction': 'tocarrier'},
        ],
      }),
    );
    final hold = t.state.cargoOf(42, const {
      'steel': 1000,
      'water': 60,
      'titanium': 10,
    }, DateTime.utc(2026, 12, 8, 10));
    expect(hold, {'steel': 1200, 'water': 10, 'aluminium': 30});
    // Another carrier: only what CAPI told.
    expect(
      t.state.cargoOf(43, const {'steel': 1}, DateTime.utc(2026, 12, 8, 10)),
      {'steel': 1},
    );
    final back = CarrierState.tryFromJson(t.state.toJson())!;
    expect(back.toJson(), t.state.toJson());
  });
}
