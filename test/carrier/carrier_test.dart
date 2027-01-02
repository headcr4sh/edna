import 'dart:convert';

import 'package:edna/carrier/carrier_orders.dart';
import 'package:edna/carrier/carrier_history.dart';
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/navigation.dart' show appBarText;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/carrier_page.dart';
import 'package:edna/status/carrier_history_page.dart';
import 'package:edna/status/carrier_refresh.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/widgets/stacked_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  final String name, [
  final Map<String, dynamic>? more,
]) => {'timestamp': '2026-12-08T10:00:00Z', 'event': name, ...?more};

void main() {
  testWidgets(
    'carrier cargo can be corrected, cleared and added by commodity name',
    (tester) async {
      final remote = RemoteData.instance;
      final previous = remote.remote;
      addTearDown(() => remote.remote = previous);
      final requests = <Map<String, Object?>>[];
      remote.remote = (kind, params) async {
        expect(kind, DataKind.editCarrierCargo);
        requests.add(params);
        return true;
      };
      const carrier = CarrierState(id: 42);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CarrierView(
              carrier: carrier,
              tab: CarrierTab.cargo,
              snapshot: FleetCarrierSnapshot(
                carrier: carrier,
                cargo: {'steel': 3},
                cargoTotal: 3,
              ),
            ),
          ),
        ),
      );
      final pencil = find.byTooltip('Edit quantity');
      final add = find.byTooltip('Add commodity');
      expect(tester.getCenter(pencil).dx, tester.getCenter(add).dx);
      await tester.tap(pencil);
      await tester.pumpAndSettle();
      expect(find.text('3'), findsWidgets);
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();
      expect(find.text('Advanced Medicines'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'miniu');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aluminium'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '55');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(requests, [
        {'market': 42, 'symbol': 'steel', 'expected': 3, 'quantity': 0},
        {'market': 42, 'symbol': 'aluminium', 'expected': 0, 'quantity': 55},
      ]);
    },
  );

  testWidgets(
    'Carrier history keeps filters and page jumps outside the scroll area',
    (tester) async {
      final remote = RemoteData.instance;
      final previous = remote.remote;
      addTearDown(() => remote.remote = previous);
      final date = DateTime.utc(2026, 12, 19, 20);
      final requests = <Map<String, Object?>>[];
      remote.remote = (kind, params) async {
        expect(kind, DataKind.carrierHistory);
        requests.add(params);
        final page = params['page'] as int;
        return {
          'events': [
            for (var index = 0; index < (page == 1 ? 50 : 1); index++)
              CarrierHistoryEvent(
                date,
                CarrierHistoryKind.jump,
                subject: page == 1 ? 'System $index' : 'System on page $page',
              ).toJson(),
          ],
          'page': page,
          'pages': 100,
          'through': 321,
        };
      };
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CarrierHistoryPage(market: 42, revision: 1)),
        ),
      );
      await tester.pumpAndSettle();
      final filter = find.text('Start date');
      final position = tester.getCenter(filter);
      final lastPage = find.byKey(const ValueKey('carrier-history-page-100'));
      final footerPosition = tester.getCenter(lastPage);
      expect(find.byType(TextButton), findsNWidgets(10));
      expect(find.text('…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('carrier-history-page-5')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('carrier-history-page-96')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('carrier-history-page-6')),
        findsNothing,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(tester.getCenter(filter), position);
      expect(tester.getCenter(lastPage), footerPosition);
      await tester.tap(lastPage);
      await tester.pumpAndSettle();
      expect(find.text('System on page 100'), findsOneWidget);
      expect(requests.last, {'market': 42, 'page': 100, 'through': 321});
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Next page',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Previous page'));
      await tester.pumpAndSettle();
      expect(find.text('System on page 99'), findsOneWidget);
    },
  );

  testWidgets(
    'Carrier refresh shows the host cooldown without requesting Frontier',
    (tester) async {
      final remote = RemoteData.instance;
      final previous = remote.remote;
      addTearDown(() => remote.remote = previous);
      var refreshes = 0;
      remote.remote = (kind, _) async {
        if (kind == DataKind.carrierRefresh) refreshes++;
        return {'available': true, 'remainingMs': 12000};
      };
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CarrierRefresh())),
      );
      await tester.pump();
      final button = find.byKey(const ValueKey('carrier-refresh'));
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      expect(find.text('12s remaining'), findsOneWidget);
      expect(refreshes, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('wrapped carrier capacity and reserved purchases use signed space', () {
    final tracker = CarrierTracker()
      ..apply(
        ev('CarrierStats', {
          'CarrierID': 1,
          'SpaceUsage': {
            'Cargo': 16926,
            'CargoSpaceReserved': 3006,
            'FreeSpace': 4294965994,
          },
        }),
      );
    expect(tracker.state.spaceFree, -1302);
    tracker.apply(
      ev('MarketSell', {'MarketID': 1, 'Type': 'Steel', 'Count': 500}),
    );
    expect(tracker.cargoTons, 17426);
    expect(tracker.state.spaceReserved, 2506);
    expect(tracker.state.spaceFree, -1302);
    tracker.apply(
      ev('MarketBuy', {'MarketID': 1, 'Type': 'Steel', 'Count': 1390}),
    );
    expect(tracker.cargoTons, 16036);
    expect(tracker.state.spaceReserved, 2506);
    expect(tracker.state.spaceFree, 88);
  });

  test('carrier order edits use the previous outstanding quantity', () {
    final tracker = CarrierTracker()
      ..apply(
        ev('CarrierStats', {
          'CarrierID': 1,
          'SpaceUsage': {
            'Cargo': 0,
            'CargoSpaceReserved': 20,
            'FreeSpace': 2000,
          },
        }),
      );
    tracker.observeMarket(
      CarrierOrderChange.fromCompanion(CarrierMarket.commodity, [
        {'Name': r'$steel_name;', 'Demand': 20},
      ])!,
    );
    void setOrder(CarrierTracker owner, Map<String, Object?> change) {
      owner.apply(
        ev('CarrierTradeOrder', {
          'CarrierID': 1,
          'Commodity': 'steel',
          ...change,
        }),
      );
    }

    setOrder(tracker, {'PurchaseOrder': 50});
    expect(tracker.state.spaceReserved, 50);
    expect(tracker.state.spaceFree, 1970);
    tracker.apply(
      ev('MarketSell', {'MarketID': 1, 'Type': 'Steel', 'Count': 40}),
    );
    final restored = CarrierTracker.fromJournalState(tracker.toJournalState());
    expect(restored.state.spaceReserved, 10);
    expect(restored.state.spaceFree, 1970);
    setOrder(restored, {'CancelTrade': true});
    expect(restored.state.spaceReserved, 0);
    expect(restored.state.spaceFree, 1980);
    setOrder(restored, {'PurchaseOrder': 9});
    expect(restored.state.spaceReserved, 9);
    expect(restored.state.spaceFree, 1971);
    setOrder(restored, {'SaleOrder': 40});
    expect(restored.state.spaceReserved, 0);
    expect(restored.state.spaceFree, 1980);
  });

  test('missing order quantities wait for an absolute capacity reading', () {
    final tracker = CarrierTracker()
      ..apply(
        ev('CarrierStats', {
          'CarrierID': 1,
          'SpaceUsage': {'CargoSpaceReserved': 20, 'FreeSpace': 2000},
        }),
      );
    tracker.apply(
      ev('CarrierTradeOrder', {
        'CarrierID': 1,
        'Commodity': 'steel',
        'PurchaseOrder': 50,
      }),
    );
    expect(tracker.state.spaceReserved, 20);
    expect(tracker.state.spaceFree, 2000);
    tracker.apply(
      ev('CarrierStats', {
        'CarrierID': 1,
        'SpaceUsage': {'CargoSpaceReserved': 50, 'FreeSpace': 1970},
      }),
    );
    tracker.apply(
      ev('CarrierTradeOrder', {
        'CarrierID': 1,
        'Commodity': 'steel',
        'CancelTrade': true,
      }),
    );
    expect(tracker.state.spaceReserved, 0);
    expect(tracker.state.spaceFree, 2020);
  });

  test(
    'services and the last installed stock pack release their occupied space',
    () {
      const first = {'PackTheme': 'Faulcon DeLacy - Basic', 'PackTier': 1};
      const second = {'PackTheme': 'Lakon Spaceways - Explorer', 'PackTier': 1};
      final tracker = CarrierTracker()
        ..apply(
          ev('CarrierStats', {
            'CarrierID': 1,
            'SpaceUsage': {
              'Crew': 150,
              'FreeSpace': 2000,
              'ShipPacks': 300,
              'ModulePacks': 100,
            },
            'Crew': [
              {'CrewRole': 'Bartender', 'Activated': true},
            ],
            'ShipPacks': [first],
          }),
        );
      void service(String op) => tracker.apply(
        ev('CarrierCrewServices', {
          'CarrierID': 1,
          'CrewRole': 'Bartender',
          'Operation': op,
        }),
      );
      service('Pause');
      expect(tracker.state.spaceFree, 2000);
      service('Deactivate');
      service('Deactivate');
      expect(tracker.state.spaceServices, 0);
      expect(tracker.state.spaceFree, 2150);
      service('Activate');
      expect(tracker.state.spaceServices, 150);
      expect(tracker.state.spaceFree, 2000);
      tracker.apply(
        ev('CarrierShipPack', {
          'CarrierID': 1,
          'Operation': 'BuyPack',
          ...second,
        }),
      );
      final restored = CarrierTracker.fromJournalState(
        tracker.toJournalState(),
      );
      restored.apply(
        ev('CarrierShipPack', {
          'CarrierID': 1,
          'Operation': 'SellPack',
          ...first,
        }),
      );
      expect(restored.state.spacePacks, 400);
      restored.apply(
        ev('CarrierShipPack', {
          'CarrierID': 1,
          'Operation': 'SellPack',
          ...second,
        }),
      );
      expect(restored.state.spacePacks, 100);
      expect(restored.state.spaceFree, 2300);
    },
  );

  testWidgets('Carrier pages react to committed space and inventory changes', (
    tester,
  ) async {
    final session = SessionStorage();
    addTearDown(() => session.carrierPart.set(null));
    const carrier = CarrierState(
      id: 1,
      name: 'Nostromo',
      spaceTotal: 25000,
      spacePacks: 300,
      spaceReserved: 1,
      spaceServices: 6370,
      spaceFree: 697,
    );
    void publish(int space, int stock) => session.carrierPart.set(
      FleetCarrierSnapshot(
        carrier: carrier.copyWith(spaceFree: space),
        cargo: {'steel': stock},
        cargoTotal: stock,
        modulePackSpace: 100,
        shipPackSpace: 200,
        cargoHasBaseline: true,
      ),
    );

    publish(697, 3);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CarrierPage())),
    );
    expect(find.text('Free space'), findsNothing);
    expect(find.text('Cargo capacity'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CarrierPage(tab: CarrierTab.cargo)),
      ),
    );
    final capacity = find.byKey(const ValueKey('carrier-capacity'));
    final cargo = find.byKey(const ValueKey('carrier-cargo'));
    expect(
      tester.getTopLeft(capacity).dy,
      lessThan(tester.getTopLeft(cargo).dy),
    );
    Finder inCapacity(String text) =>
        find.descendant(of: capacity, matching: find.text(text));
    expect(inCapacity('Units'), findsNothing);
    final columnRight = tester.getTopRight(inCapacity('25,000')).dx;
    for (final amount in ['25,000', '6,370', '100', '200', '1', '3', '697']) {
      final value = inCapacity(amount);
      expect(tester.widget<Text>(value).textAlign, TextAlign.end);
      expect(tester.getTopRight(value).dx, columnRight);
    }
    var previousY = tester.getTopLeft(inCapacity('CAPACITY')).dy;
    for (final label in [
      'Installed Services',
      'Modules',
      'Ships',
      'Buy orders',
      'Cargo',
      'Free space',
    ]) {
      final y = tester.getTopLeft(inCapacity(label)).dy;
      expect(y, greaterThan(previousY));
      previousY = y;
    }
    final bar = tester.widget<StackedBar>(
      find.byKey(const ValueKey('carrier-capacity-bar')),
    );
    expect(bar.parts.map((part) => (part.$1 * 25000).round()), [
      6370,
      100,
      200,
      1,
      3,
      697,
    ]);
    expect(
      find.descendant(of: cargo, matching: find.text('CARGO')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cargo, matching: find.text('Total')),
      findsNothing,
    );
    expect(
      find.descendant(of: cargo, matching: find.text('Free space')),
      findsNothing,
    );

    final stockRow = find.byKey(const ValueKey('carrier-stock-steel'));
    expect(
      find.descendant(of: stockRow, matching: find.text('3')),
      findsOneWidget,
    );
    publish(691, 9);
    await tester.pump();
    expect(
      find.descendant(of: stockRow, matching: find.text('9')),
      findsOneWidget,
    );
    expect(inCapacity('691'), findsOneWidget);
    expect(inCapacity('9'), findsOneWidget);
    final warning = find.byKey(const ValueKey('carrier-cargo-mismatch'));
    expect(warning, findsNothing);

    void publishMismatch(int stock, int reported) => session.carrierPart.set(
      FleetCarrierSnapshot(
        carrier: carrier,
        cargo: {'steel': stock},
        cargoTotal: reported,
      ),
    );
    publishMismatch(9, 12);
    await tester.pump();
    expect(inCapacity('Modules/Ships'), findsOneWidget);
    expect(inCapacity('Modules'), findsNothing);
    expect(inCapacity('Ships'), findsNothing);
    expect(
      find.text('Recorded stock adds up to 9. The journal reports 12.'),
      findsOneWidget,
    );
    expect(
      find.descendant(of: warning, matching: find.text('Reload')),
      findsOneWidget,
    );

    publishMismatch(-1, -1);
    await tester.pump();
    expect(
      find.text('Some commodities have negative quantities.'),
      findsOneWidget,
    );
    expect(find.textContaining('The journal reports'), findsNothing);
    expect(
      find.descendant(of: warning, matching: find.text('Reload')),
      findsOneWidget,
    );
    session.carrierPart.set(
      FleetCarrierSnapshot(
        carrier: carrier.copyWith(spacePacks: 0, spaceFree: 18629),
        cargoTotal: 0,
      ),
    );
    await tester.pump();
    expect(inCapacity('25%'), findsOneWidget);
    expect(inCapacity('75%'), findsOneWidget);
    expect(
      find.descendant(of: cargo, matching: find.text('None')),
      findsOneWidget,
    );
  });

  testWidgets('Empty capacity rows depend on installed carrier services', (
    tester,
  ) async {
    const empty = CarrierState(
      id: 1,
      spaceTotal: 25000,
      spacePacks: 0,
      spaceReserved: 0,
    );

    for (final (role, expected) in const [
      ('', ''),
      ('Outfitting', 'Modules'),
      ('Shipyard', 'Ships'),
      ('Commodities', 'Buy orders'),
      ('BlackMarket', 'Buy orders'),
    ]) {
      final carrier = empty.copyWith(
        services: [
          if (role.isNotEmpty)
            CarrierService(role: role, activated: true, enabled: false),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CarrierView(
              carrier: carrier,
              tab: CarrierTab.cargo,
              snapshot: FleetCarrierSnapshot(carrier: carrier, cargoTotal: 0),
            ),
          ),
        ),
      );
      for (final label in ['Modules', 'Ships', 'Buy orders']) {
        expect(
          find.text(label),
          label == expected ? findsOneWidget : findsNothing,
        );
      }
      expect(find.text('Modules/Ships'), findsNothing);
      expect(find.text('Cargo'), findsOneWidget);
    }
  });

  test('Carrier page titles include the active section', () {
    final session = SessionStorage();
    addTearDown(() => session.carrierPart.set(null));
    session.carrierPart.set(
      const FleetCarrierSnapshot(
        carrier: CarrierState(id: 1, name: 'Nostromo', callsign: 'XZJ-4XZ'),
      ),
    );
    for (final (page, section) in [
      ('carrier', 'Overview'),
      ('carrier_cargo', 'Cargo'),
      ('carrier_market', 'Market'),
      ('carrier_bartender', 'Bartender'),
      ('carrier_finance', 'Finance'),
      ('carrier_history', 'History'),
    ]) {
      expect(appBarText(page), 'Nostromo  ·  XZJ-4XZ  ·  $section');
    }
  });

  test('Journal service tariffs survive partial updates and serialization', () {
    final tracker = CarrierTracker()
      ..apply(
        ev('CarrierStats', {
          'CarrierID': 1,
          'Finance': {'TaxRate': 25},
        }),
      );
    expect(tracker.state.serviceTariffs, {
      'pioneersupplies': 25,
      'shipyard': 25,
      'rearm': 25,
      'outfitting': 25,
      'refuel': 25,
      'repair': 25,
    });
    tracker.apply(
      ev('CarrierFinance', {
        'CarrierID': 1,
        'TaxRate_refuel': 0,
        'TaxRate_repair': 15,
      }),
    );
    final stored = tracker.state.toJson();
    expect(stored.containsKey('tax'), isFalse);
    final carrier = CarrierState.tryFromJson(stored);
    expect(carrier?.serviceTariffs, {
      'pioneersupplies': 25,
      'shipyard': 25,
      'rearm': 25,
      'outfitting': 25,
      'refuel': 0,
      'repair': 15,
    });
    tracker.apply(ev('CarrierFinance', {'CarrierID': 1, 'TaxRate': 10}));
    expect(tracker.state.serviceTariffs.values, everyElement(10));
  });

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

  test('only confirmed personal carrier moves change its saved orbit', () {
    final t = CarrierTracker()
      ..apply(
        ev('CarrierLocation', {
          'CarrierID': 34,
          'StarSystem': 'Test',
          'SystemAddress': 123,
          'BodyID': 0,
        }),
      )
      ..apply(
        ev('CarrierJumpRequest', {
          'CarrierID': 34,
          'SystemName': 'Test',
          'SystemAddress': 123,
          'BodyID': 14,
          'DepartureTime': '2026-12-08T10:16:00Z',
        }),
      );
    expect(t.state.orbit, (address: '123', body: 0));
    t.apply(
      ev('CarrierLocation', {
        'CarrierID': 34,
        'StarSystem': 'Test',
        'SystemAddress': 123,
        'BodyID': 14,
      }),
    );
    final restored = CarrierTracker.fromJournalState(t.toJournalState())
      ..apply(
        ev('CarrierLocation', {
          'CarrierID': 99,
          'StarSystem': 'Other',
          'SystemAddress': 456,
          'BodyID': 0,
        }),
      )
      ..apply(
        ev('CarrierLocation', {
          'CarrierType': 'SquadronCarrier',
          'CarrierID': 34,
          'StarSystem': 'Other',
          'SystemAddress': 456,
          'BodyID': 0,
        }),
      );
    expect(restored.state.orbit, (address: '123', body: 14));
    restored.apply(
      ev('CarrierJump', {
        'MarketID': 34,
        'StarSystem': 'Other',
        'SystemAddress': 456,
        'BodyID': 2,
      }),
    );
    expect(restored.state.orbit, (address: '456', body: 2));
    restored.apply(
      ev('CarrierLocation', {
        'CarrierID': 34,
        'StarSystem': 'Sol',
        'SystemAddress': 789,
      }),
    );
    expect(restored.state.orbit, isNull);
  });

  group('carrier rides', () {
    final request = ev('CarrierJumpRequest', {
      'CarrierID': 34,
      'SystemName': 'Sol',
      'SystemAddress': 42,
      'DepartureTime': '2026-12-08T10:16:00Z',
    });
    final departure = ev('CarrierLocation', {
      'timestamp': request['DepartureTime'],
      'CarrierID': 34,
      'CarrierType': 'FleetCarrier',
      'StarSystem': 'Sol',
      'SystemAddress': 42,
    });
    final dock = ev('Docked', {'StationType': 'FleetCarrier', 'MarketID': 34});
    final stats = ev('CarrierStats', {
      'CarrierID': 34,
      'FuelLevel': 831,
      'SpaceUsage': {'TotalCapacity': 25000, 'FreeSpace': 17124, 'Cargo': 1505},
    });

    test('a boarding after the request counts, including on foot', () {
      final t = CarrierTracker()
        ..apply(stats)
        ..apply(request)
        ..apply(dock)
        ..apply(ev('Disembark', {'OnStation': false, 'OnPlanet': false}));
      expect(t.rideStarted, isNull);
      t.apply(departure);
      expect(t.rideStarted?.address, '42');
      expect(t.departureFuel, 831);
      expect(t.state.system, 'Sol');
      expect(t.state.jump, isNull);
      t.apply(departure);
      expect(t.rideStarted, isNull);
      expect(t.departureFuel, isNull);
      t.apply(
        ev('CarrierJump', {
          'timestamp': '2026-12-08T10:16:51Z',
          'StarSystem': 'Sol',
          'Docked': false,
          'OnFoot': true,
        }),
      );
      expect(t.state.jumpedAt, DateTime.utc(2026, 12, 8, 10, 16, 51));
      t.apply(ev('Embark', {'OnStation': false, 'OnPlanet': false}));
      t.apply({...request, 'DepartureTime': '2026-12-08T10:36:00Z'});
      t.apply({...departure, 'timestamp': '2026-12-08T10:35:57Z'});
      expect(t.rideStarted, isNotNull);
      expect(t.departureFuel, isNull);
    });

    test('on-foot login at the carrier star requires the exact orbit', () {
      for (final (change, aboard) in [
        (<String, Object>{}, true),
        ({'SystemAddress': 95}, false),
        ({'BodyID': 3}, false),
        ({'BodyType': 'Planet'}, false),
        ({'MarketID': 99}, false),
        ({'OnFoot': false}, false),
      ]) {
        final t = CarrierTracker()
          ..apply(
            ev('CarrierLocation', {
              'CarrierID': 34,
              'SystemAddress': 94,
              'BodyID': 2,
            }),
          )
          ..apply(ev('LoadGame'))
          ..apply(
            ev('Location', {
              'SystemAddress': 94,
              'BodyID': 2,
              'BodyType': 'Star',
              'OnFoot': true,
              'Docked': false,
              ...change,
            }),
          )
          ..apply(request)
          ..apply(departure);
        expect(t.rideStarted != null, aboard, reason: change.toString());
      }
    });

    test('startup, cancellations and jumps without the player are ignored', () {
      for (final event in [
        ev('LoadGame'),
        ev('CarrierJumpCancelled', {'CarrierID': 34}),
        ev('Undocked'),
        ev('FSDJump'),
        {...dock, 'MarketID': 88},
        {...dock, 'StationType': 'Coriolis'},
        ev('Location', {'Docked': false}),
      ]) {
        final t = CarrierTracker()
          ..apply(dock)
          ..apply(request)
          ..apply(event)
          ..apply(departure);
        expect(t.rideStarted, isNull, reason: event.toString());
      }
      final t = CarrierTracker()
        ..apply(stats)
        ..apply(dock)
        ..apply(departure);
      expect(t.rideStarted, isNull);
    });

    test('requires matching carrier, address and departure time', () {
      final t = CarrierTracker()
        ..apply({...dock, 'event': 'Location', 'Docked': true})
        ..apply(request);
      for (final change in [
        {'CarrierID': 88},
        {'CarrierType': 'SquadronCarrier'},
        {'SystemAddress': 99},
        {'timestamp': '2026-12-08T10:01:00Z'},
        {'timestamp': '2026-12-08T11:16:00Z'},
      ]) {
        t.apply({...departure, ...change});
        expect(t.rideStarted, isNull, reason: change.toString());
      }
      t.apply({...departure, 'StarSystem': 'Renamed'});
      expect(t.rideStarted?.address, '42');
    });

    test('cargo transfers and refuelling count once on each replay', () {
      final t = CarrierTracker();
      for (var i = 0; i < 2; i++) {
        t.clear();
        t.apply(stats);
        t.apply(dock);
        t.apply(ev('ShipyardSwap', {'MarketID': 34}));
        t.apply(
          ev('CargoTransfer', {
            'timestamp': '2026-12-08T10:02:00Z',
            'Transfers': [
              {'Type': 'tritium', 'Count': 1302, 'Direction': 'toship'},
            ],
          }),
        );
        t.apply(ev('CarrierDepositFuel', {'CarrierID': 34, 'Total': 1000}));
        t.apply(ev('CarrierDepositFuel', {'CarrierID': 88, 'Total': 1}));
        t.apply(request);
        t.apply(departure);
        expect(t.departureFuel, 1000);
        expect(t.cargoTons, 203);
        expect(t.state.spaceFree, 18426);
        expect(t.state.cargoOf(34, {'tritium': 1457}, DateTime.utc(2026)), {
          'tritium': 155,
        });
      }
    });
  });

  testWidgets('overview shows the countdown', (tester) async {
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
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CarrierView(carrier: CarrierState())),
      ),
    );
    expect(find.textContaining('No fleet carrier'), findsOneWidget);
  });

  testWidgets(
    'Carrier market and bartender show their own buy and sell orders',
    (tester) async {
      const carrier = CarrierState(id: 1, name: 'Nostromo');
      const snapshot = FleetCarrierSnapshot(
        carrier: carrier,
        cargoHasBaseline: true,
        orders: {
          CarrierMarket.commodity: [
            CarrierOrder(symbol: 'steel', buy: true, quantity: 7),
            CarrierOrder(symbol: 'tritium', buy: false, quantity: 8),
          ],
        },
        details: {
          'carrierLocker': {
            'assets': [
              {'locName': 'Microelectrode', 'quantity': 2},
            ],
          },
        },
      );
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> show(CarrierTab tab) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CarrierView(carrier: carrier, snapshot: snapshot, tab: tab),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await show(CarrierTab.market);
      expect(find.text('BUY ORDERS'), findsOneWidget);
      expect(find.text('SELL ORDERS'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('Microelectrode'), findsNothing);
      await show(CarrierTab.bartender);
      expect(find.text('None'), findsNWidgets(2));
      expect(find.text('7'), findsNothing);
      await tester.tap(find.text('Assets'));
      await tester.pumpAndSettle();
      expect(find.text('Microelectrode'), findsOneWidget);
    },
  );

  testWidgets('Black market buy orders stay visible with the service closed', (
    tester,
  ) async {
    final tracker = CarrierTracker()
      ..apply(ev('CarrierStats', {'CarrierID': 1, 'Name': 'Nostromo'}));
    const orders = {
      CarrierMarket.blackMarket: [
        CarrierOrder(symbol: 'medbstarlube', buy: true, quantity: 1),
        CarrierOrder(symbol: 'steel', buy: false, quantity: 2),
      ],
    };
    void setService(String operation) => tracker.apply(
      ev('CarrierCrewServices', {
        'CarrierID': 1,
        'CrewRole': 'BlackMarket',
        'Operation': operation,
      }),
    );
    Future<void> check(bool sellsShown) async {
      final carrier = tracker.state;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CarrierView(
              carrier: carrier,
              tab: CarrierTab.market,
              snapshot: FleetCarrierSnapshot(carrier: carrier, orders: orders),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), sellsShown ? findsOneWidget : findsNothing);
      expect(
        find.textContaining('· Black market'),
        findsNWidgets(sellsShown ? 2 : 1),
      );
    }

    await check(false);
    setService('Activate');
    tracker.apply(ev('CarrierStats', {'CarrierID': 1, 'FuelLevel': 500}));
    await check(true);
    setService('Pause');
    await check(false);
    setService('Resume');
    await check(true);
    setService('Deactivate');
    await check(false);
    setService('Activate');
    await check(true);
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

    // After a restart they are still there, and go on.
    final next = CarrierTracker.fromCheckpoint(
      jsonDecode(jsonEncode(t.toCheckpoint())),
    );
    for (final tracker in [t, next]) {
      tracker
        ..apply(
          at('10:08', 'Docked', {
            'StationType': 'FleetCarrier',
            'MarketID': 42,
          }),
        )
        ..apply(
          at('10:09', 'CargoTransfer', {
            'Transfers': [
              {'Type': 'steel', 'Count': 1, 'Direction': 'tocarrier'},
            ],
          }),
        );
    }
    expect(next.state.toJson(), t.state.toJson());
    expect(
      next.state.cargoOf(42, const {
        'steel': 1000,
      }, DateTime.utc(2026, 12, 8, 10))['steel'],
      1201,
    );
  });
}
