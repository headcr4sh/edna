import 'package:edna/colonisation/market_search_button.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/carrier/carrier_tracker.dart' show CarrierState;
import 'package:edna/carrier/fleet_carrier_snapshot.dart'
    show FleetCarrierSnapshot;
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/colonisation/system_shopping_panel.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/site_details.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/station/station_services.dart'
    show StationServices, StationServicesTracker;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/widgets/detail_facts.dart';
import 'package:edna/widgets/stacked_bar.dart' show StackedBar;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ConstructionDepot _site({
  final int marketId = 7,
  final String system = 'Col 285 Sector PT-Q c5-24',
  final bool complete = false,
  final int? systemAddress,
  final int? parentId,
}) => ConstructionDepot(
  plan: FacilityData(parentId: parentId),
  marketId: marketId,
  systemAddress: systemAddress,
  updated: DateTime.utc(2025, 4, 11, 8),
  station: 'Orbital Construction Site: Founders Rest',
  system: system,
  progress: complete ? 1 : 0.25,
  complete: complete,
  resources: const [
    ConstructionResource(
      symbol: 'steel',
      name: 'Steel',
      required: 6000,
      provided: 2000,
      payment: 5057,
    ),
    ConstructionResource(
      symbol: 'water',
      name: 'Water',
      required: 700,
      provided: 600,
    ),
    ConstructionResource(
      symbol: 'polymers',
      name: 'Polymers',
      required: 500,
      provided: 500,
    ),
  ],
  contributed: const {'steel': 300},
);

Widget _host(final Widget view) => MaterialApp(
  theme: EdnaTheme.darkTheme,
  home: Scaffold(body: view),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ConstructionMaterials.load);
  setUp(() => EdnaAppSettings().initialize());

  testWidgets('shopping and search follow pause changes without a live depot', (
    tester,
  ) async {
    Future<void> show(bool paused) async {
      await tester.pumpWidget(
        _host(
          SystemShoppingPanel(
            system: 'Sol',
            address: '42',
            colonies: ColonisationState(
              plans: {
                '42': [
                  PlannedFacility(
                    id: 1,
                    parentId: 2,
                    name: 'Relay',
                    type: 'Installation',
                    subtype: 'Relay',
                    paused: paused,
                  ),
                ],
              },
            ),
            supplies: const ConstructionSupplies(
              hold: {'steel': 40},
              carrier: {'steel': 500},
              market: [],
            ),
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    int? steel() => tester
        .widget<MarketSearchButton>(find.byType(MarketSearchButton))
        .needs['steel']
        ?.quantity;
    await show(false);
    expect(steel(), 1897);
    expect(find.text('2,437'), findsOneWidget);
    await show(true);
    expect(steel(), isNull);
    expect(find.text('None'), findsOneWidget);
    await show(false);
    expect(steel(), 1897);
  });

  testWidgets('shopping scope follows the map or persists a fixed selection', (
    tester,
  ) async {
    addTearDown(() => EdnaAppSettings().shoppingSystem = 'current');
    const destination = 'Col 359 Sector CH-K c9-15';
    Widget panel(String system) => _host(
      Center(
        child: SystemShoppingPanel(
          system: system,
          colonies: ColonisationState(
            depots: [
              _site(system: 'Sol'),
              _site(system: destination),
              _site(system: destination).copyWith(enabled: false),
            ],
          ),
          supplies: const ConstructionSupplies(
            hold: {'water': 10},
            carrier: {'water': 20},
            market: [],
          ),
          onClose: () {},
        ),
      ),
    );
    Future<void> select(String option) async {
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(panel('Sol'));
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('70'), findsOneWidget);
    await select('All');
    expect(find.text('170'), findsOneWidget);
    expect(
      tester
          .widget<MarketSearchButton>(find.byType(MarketSearchButton))
          .needs['water']
          ?.quantity,
      170,
    );
    await select(destination);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(panel('Vega'));
    expect(find.text(destination), findsOneWidget);
    final panelRect = tester.getRect(find.byType(SystemShoppingPanel));
    expect(tester.getRect(find.text('Commodity')).left, panelRect.left + 14);
    expect(tester.getRect(find.text('To buy')).right, panelRect.right - 14);
    expect(
      tester.getRect(find.byType(StackedBar).first).width,
      panelRect.width - 28,
    );
    expect(find.text('70'), findsOneWidget);
    await select('Current');
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets(
    'demolition excludes demand from shopping and market search across systems',
    (tester) async {
      final session = SessionStorage();
      final original = session.colonisation;
      addTearDown(() {
        session.colonisationPart.state = original;
        EdnaAppSettings().shoppingSystem = 'current';
      });
      final sites = [_site(system: 'Sol'), _site(system: 'Vega', marketId: 8)];
      Future<void> show(Set<int> demolitions) async {
        session.colonisationPart.state = ColonisationState(
          depots: sites,
          demolitions: demolitions,
        );
        await tester.pumpWidget(
          _host(
            SystemShoppingPanel(
              system: 'Sol',
              colonies: session.colonisation,
              supplies: session.constructionSupplies,
              onClose: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      int? need() => tester
          .widget<MarketSearchButton>(find.byType(MarketSearchButton))
          .needs['water']
          ?.quantity;
      await show({});
      expect(need(), 100);
      await show({7});
      expect(find.text('None'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All').last);
      await tester.pumpAndSettle();
      expect(need(), 100);
      await show({});
      expect(need(), 200);
    },
  );

  testWidgets('empty shopping panel fits both short and long system choices', (
    tester,
  ) async {
    const name = 'Lyncis Sector KM-W c1-10';
    addTearDown(() => EdnaAppSettings().shoppingSystem = 'current');
    await tester.pumpWidget(
      _host(
        Center(
          child: SystemShoppingPanel(
            system: name,
            colonies: ColonisationState(
              depots: [_site(system: name).copyWith(enabled: false)],
            ),
            supplies: const ConstructionSupplies(
              hold: {},
              carrier: null,
              market: [],
            ),
            onClose: () {},
          ),
        ),
      ),
    );
    void checkSpacing(String choice) {
      expect(find.text('None'), findsOneWidget);
      final title = tester.getRect(find.text('Shopping list'));
      final selected = tester.getRect(find.text(choice));
      expect(selected.left - title.right, closeTo(20, 0.1));
      expect(
        tester.getRect(find.byType(MarketSearchButton)).left -
            tester.getRect(find.byIcon(Icons.arrow_drop_down)).right,
        closeTo(0, 0.1),
      );
    }

    checkSpacing('Current');
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    checkSpacing(name);
  });

  testWidgets('long shopping lists scroll in a narrow map', (tester) async {
    await tester.pumpWidget(
      _host(
        Center(
          child: SizedBox(
            width: 330,
            height: 240,
            child: SystemShoppingPanel(
              system: 'Col 285 Sector PT-Q c5-24',
              colonies: ColonisationState(
                depots: [
                  _site().copyWith(
                    resources: [
                      for (var i = 0; i < 32; i++)
                        ConstructionResource(
                          symbol: 'item$i',
                          name: 'Atmospheric Processors $i',
                          required: 132 - i,
                          provided: 1,
                        ),
                    ],
                  ),
                ],
              ),
              supplies: const ConstructionSupplies(
                hold: {},
                carrier: null,
                market: [],
              ),
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.text('Atmospheric Processors 0'),
      const Offset(0, -1100),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Atmospheric Processors 31').hitTestable(),
      findsOneWidget,
    );
    expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'system shopping list counts inventory once across active sites',
    (tester) async {
      await tester.pumpWidget(
        _host(
          SystemShoppingPanel(
            system: 'Col 285 Sector PT-Q c5-24',
            colonies: ColonisationState(
              depots: [
                _site(),
                _site(),
                _site(complete: true),
                _site().copyWith(enabled: false),
              ],
            ),
            supplies: const ConstructionSupplies(
              hold: {'water': 30, 'steel': 9000},
              carrier: {'water': 45},
              market: [],
            ),
            onClose: () {},
          ),
        ),
      );
      expect(find.text('Steel'), findsOneWidget);
      expect(find.text('Polymers'), findsNothing);
      expect(find.text('200'), findsOneWidget);
      expect(find.text('125'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Water')).dy,
        greaterThan(tester.getTopLeft(find.text('Steel')).dy),
      );
      final water = tester.widgetList<StackedBar>(find.byType(StackedBar)).last;
      expect(water.parts.skip(1), [
        (45 / 1400, EdnaTheme.info),
        (30 / 1400, EdnaTheme.ok),
      ]);
      final ship = tester.getRect(find.text('Ship'));
      final buy = tester.getRect(find.text('To buy'));
      expect(buy.left - ship.right, closeTo(16, 0.01));
      expect(tester.getRect(find.text('125')).right, buy.right);
      expect(ship.width, lessThan(tester.getRect(find.text('Missing')).width));
      expect(find.text('0'), findsNWidgets(2));
      expect(
        tester
            .widgetList<StackedBar>(find.byType(StackedBar))
            .map((bar) => bar.height),
        [2, 2],
      );
    },
  );

  testWidgets(
    'ship cargo takes priority even when the carrier covers the entire shortfall',
    (tester) async {
      await tester.pumpWidget(
        _host(
          SystemShoppingPanel(
            system: 'Col 285 Sector PT-Q c5-24',
            colonies: ColonisationState(depots: [_site()]),
            supplies: const ConstructionSupplies(
              hold: {'water': 50, 'steel': 5000},
              carrier: {'water': 1000, 'steel': 5000},
              market: [],
            ),
            onClose: () {},
          ),
        ),
      );
      final bars = tester.widgetList<StackedBar>(find.byType(StackedBar));
      expect(bars.last.parts.skip(1), [
        (50 / 700, EdnaTheme.info),
        (50 / 700, EdnaTheme.ok),
      ]);
      expect(bars.first.parts.skip(1), [
        (0.0, EdnaTheme.info),
        (4000 / 6000, EdnaTheme.ok),
      ]);
    },
  );

  testWidgets('site details keep only the parent body designation', (
    tester,
  ) async {
    const system = 'Col 359 Sector CH-K c9-15';
    await tester.pumpWidget(
      _host(
        SiteDetails(
          _site(system: system, parentId: 6).copyWith(
            position: (body: 6, latitude: 42.712471, longitude: 162.028671),
            dockDetails: const {'DistFromStarLS': 1143.134256},
          ),
          bodies: const [
            SystemBody(name: '$system 5 a', id: 6, kind: BodyKind.planet),
          ],
          manageColony: false,
        ),
      ),
    );
    expect(find.text('5 a'), findsOneWidget);
    expect(find.text('42.712471°'), findsOneWidget);
    expect(find.text('162.028671°'), findsOneWidget);
    expect(find.text('1,143 ls'), findsOneWidget);
    expect(find.textContaining(system), findsNothing);
  });

  testWidgets('site details show only outstanding deliveries', (tester) async {
    await tester.pumpWidget(
      _host(SiteDetails(_site(), bodies: const [], manageColony: false)),
    );
    expect(find.text('Polymers'), findsNothing);
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    final rows = tester.widgetList<DetailRow>(find.byType(DetailRow));
    expect(rows.map((row) => row.label), ['Type', 'Status', 'Steel', 'Water']);
    expect(rows.last.value, '100');
  });

  testWidgets('Buy here skips the commander’s carrier market', (tester) async {
    final session = SessionStorage();
    final previousCarrier = session.carrier;
    final previousInventory = session.fleetCarrier;
    final previousStation = session.station;
    final previousColonisation = session.colonisation;
    addTearDown(() {
      session.carrierPart.carrier = previousCarrier;
      session.carrierPart.snapshot = previousInventory;
      session.stationPart.services = previousStation;
      session.colonisationPart.state = previousColonisation;
    });
    const ownCarrier = CarrierState(id: 42, callsign: 'ABC-123');
    session.carrierPart.carrier = ownCarrier;
    session.carrierPart.snapshot = const FleetCarrierSnapshot(
      carrier: ownCarrier,
      cargo: {'steel': 400},
    );
    session.colonisationPart.state = ColonisationState(depots: [_site()]);

    void showMarket(final int id, final String name) {
      final tracker = StationServicesTracker()
        ..apply(
          {'event': 'Market', 'MarketID': id, 'StationName': name},
          companion: {
            'StationName': name,
            'Items': [
              {'Name': 'steel', 'Stock': 10000, 'BuyPrice': 4900},
            ],
          },
        )
        ..apply({'event': 'Shipyard', 'StationName': name});
      session.stationPart.services = StationServices.tryFromJson(
        tracker.state.toJson(),
      )!;
    }

    showMarket(42, 'Own carrier');
    expect(session.constructionShoppingList(), isEmpty);
    showMarket(43, 'DEF-456');
    expect(session.constructionShoppingList().single.need, 3600);
    session.colonisationPart.state = ColonisationState(
      depots: [_site(), _site(marketId: 8)],
      demolitions: const {7},
    );
    expect(session.constructionShoppingList().single.need, 3600);
    expect(
      session.constructionSupplies
          .systemDemand(session.colonisation)
          .singleWhere((r) => r.symbol == 'steel')
          .remaining,
      4000,
    );
    session.colonisationPart.state = ColonisationState(
      depots: [_site()],
      demolitions: const {7},
    );
    expect(session.constructionShoppingList(), isEmpty);
  });
}
