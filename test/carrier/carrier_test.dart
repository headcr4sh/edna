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
    t.apply(ev('CarrierStats', {'Name': 'A', 'Callsign': 'C'}));
    t.apply(
      ev('CarrierJumpRequest', {
        'SystemName': 'Sol',
        'DepartureTime': '2026-12-08T10:10:00Z',
      }),
    );
    final now = DateTime.utc(2026, 12, 8, 10, 5);
    expect(t.state.pendingJump(now)?.system, 'Sol');
    expect(t.state.countdown(now), const Duration(minutes: 5));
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
}
