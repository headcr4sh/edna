import 'dart:async' show Completer;
import 'dart:ui' show PointerDeviceKind;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/carrier/carrier_tracker.dart' show CarrierState;
import 'package:edna/carrier/fleet_carrier_snapshot.dart'
    show FleetCarrierSnapshot;
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/navigation.dart' show appBarText;
import 'package:edna/preferences.dart' show preferences;
import 'package:edna/station/station_services.dart'
    show MarketItem, StationServices, StationServicesTracker;
import 'package:edna/status/colonisation_page.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/widgets/stacked_bar.dart' show StackedBar;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart' show mockPreferences;

ConstructionDepot _site({
  final bool complete = false,
  final int? systemAddress,
}) => ConstructionDepot(
  marketId: 7,
  systemAddress: systemAddress,
  updated: DateTime.utc(2025, 4, 11, 8),
  station: 'Orbital Construction Site: Founders Rest',
  system: 'Col 285 Sector PT-Q c5-24',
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
  setUp(() => EdnaAppSettings().initialize());

  testWidgets('site panels restore their own state after restart', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final first = _site();
    final other = ConstructionDepot(
      marketId: 8,
      updated: first.updated,
      station: 'Second Site',
      resources: first.resources,
    );
    final firstSummary = find.byKey(const ValueKey('colonisation-summary-7'));
    final otherSummary = find.byKey(const ValueKey('colonisation-summary-8'));
    final firstToggle = find.byKey(const ValueKey('colonisation-toggle-7'));
    Future<void> showSites(final List<ConstructionDepot> depots) =>
        tester.pumpWidget(
          _host(ColonisationView(state: ColonisationState(depots: depots))),
        );

    await showSites([first, other]);
    expect(firstSummary, findsOneWidget);
    expect(otherSummary, findsOneWidget);
    await tester.tap(firstToggle);
    await tester.pumpAndSettle();
    expect(firstSummary, findsNothing);
    expect(otherSummary, findsOneWidget);

    const key = 'colonisation.collapsedSites';
    final saved = await tester.runAsync(
      () async => (await preferences()).getStringList(key),
    );
    expect(saved, ['7']);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      mockPreferences({key: saved!});
      await EdnaAppSettings().initialize();
    });
    await showSites([other, first]);
    expect(firstSummary, findsNothing);
    expect(otherSummary, findsOneWidget);

    await tester.tap(firstToggle);
    await tester.pumpAndSettle();
    expect(firstSummary, findsOneWidget);
    expect(EdnaAppSettings().collapsedConstructionSites, isEmpty);
  });

  testWidgets('a site shows what is missing, the hold and the trips', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final depot = _site();
    Future<void> showDepot(
      final ConstructionDepot site, {
      final Map<String, int> hold = const {},
    }) => tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [site]),
          hold: hold,
          capacity: 800,
        ),
      ),
    );

    await showDepot(depot);
    expect(find.textContaining('6 more trips'), findsOneWidget);

    await showDepot(depot, hold: const {'steel': 400});
    expect(tester.takeException(), isNull);
    expect(find.text('FOUNDERS REST'), findsOneWidget);
    expect(find.text('25.0 %'), findsOneWidget);
    // Buying 400 t of steel leaves the depot's 4,100 t of demand intact.
    final summary = tester.widget<Text>(
      find.byKey(const ValueKey('colonisation-summary-7')),
    );
    expect(summary.data, contains('4,100 t still needed'));
    expect(summary.data, contains('400 of it in the hold'));
    expect(summary.data, contains('6 more trips'));
    expect(summary.style?.color, EdnaTheme.textHighEmphasis);
    expect(summary.style?.fontWeight, FontWeight.bold);
    final steel = tester.widget<Text>(_needOf('steel'));
    expect(steel.style?.color, EdnaTheme.textHighEmphasis);
    expect(steel.style?.fontWeight, FontWeight.bold);
    final tonnage = tester.widget<RichText>(
      find.textContaining('4,000 t missing of 6,000 t', findRichText: true),
    );
    expect(tonnage.text.style?.color, EdnaTheme.textHighEmphasis);
    expect(tonnage.text.style?.fontWeight, FontWeight.normal);
    expect(
      find.byKey(const ValueKey('colonisation-need-steel')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('colonisation-need-water')),
      findsOneWidget,
    );
    // Delivered in full: not listed, counted.
    expect(
      find.byKey(const ValueKey('colonisation-need-polymers')),
      findsNothing,
    );
    expect(find.textContaining('1 of 3 commodities'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('colonisation-aboard-steel')),
      findsOneWidget,
    );
    expect(find.textContaining('You delivered'), findsNothing);
    expect(find.textContaining('As of '), findsNothing);
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('colonisation-summary-7')))
          .dx,
      greaterThan(tester.getTopLeft(find.text('FOUNDERS REST')).dx),
    );

    await showDepot(
      depot.copyWith(
        resources: [
          depot.resources.first.withProvided(2400),
          ...depot.resources.skip(1),
        ],
      ),
    );
    expect(find.textContaining('3,700 t still needed'), findsOneWidget);
    expect(find.textContaining('5 more trips'), findsOneWidget);
  });

  testWidgets('what is on the carrier counts, and what is left to buy', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          hold: const {'steel': 400},
          // More water than the site needs: counts as much as it needs.
          carrier: const {'steel': 1600, 'water': 500},
          capacity: 720,
        ),
      ),
    );
    final summary = tester.widget<Text>(
      find.byKey(const ValueKey('colonisation-summary-7')),
    );
    expect(summary.data, contains('400 of it in the hold'));
    // 1,600 t steel + 100 t water.
    expect(summary.data, contains('1,700 on the carrier'));
    // 4,100 - 400 - 1,700.
    expect(summary.data, contains('2,000 t to buy'));
    expect(
      find.byKey(const ValueKey('colonisation-carrier-steel')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('colonisation-tobuy-steel')))
          .data,
      '2,000 t to buy',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('colonisation-tobuy-water')))
          .data,
      'nothing to buy',
    );
    expect(
      find.byKey(const ValueKey('colonisation-carrier-uncounted')),
      findsNothing,
    );
  });

  testWidgets('a carrier whose hold is not known says how to count it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          carrierUncounted: true,
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('colonisation-carrier-uncounted')),
      findsOneWidget,
    );
    expect(find.textContaining('Carrier › Cargo'), findsOneWidget);
  });

  testWidgets('the cargo follows the site order and skips disabled sites', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const symbol = 'powergenerators';
    final tracker = ColonisationTracker();
    for (final id in [1, 2, 3, 4]) {
      tracker.apply({
        'timestamp': '2025-04-11T08:00:00Z',
        'event': 'Docked',
        'MarketID': id,
        'StarSystem': 'Sol',
        'StationName': 'Site $id',
      });
      tracker.apply({
        'timestamp': '2025-04-11T08:01:0${id}Z',
        'event': 'ColonisationConstructionDepot',
        'MarketID': id,
        'ResourcesRequired': [
          {
            'Name': symbol,
            'Name_Localised': 'Power Generators',
            'RequiredAmount': 10,
            'ProvidedAmount': 0,
          },
        ],
      });
    }
    var ship = 10;
    late StateSetter update;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return ColonisationView(
              state: tracker.state,
              hold: {symbol: ship},
              carrier: const {symbol: 14},
              market: const [
                MarketItem(
                  symbol: symbol,
                  name: 'Power Generators',
                  buyPrice: 250,
                  stock: 100,
                ),
              ],
              onMove: (id, before) async =>
                  setState(() => tracker.move(id, before)),
              onEnabled: (id, enabled) async =>
                  setState(() => tracker.setEnabled(id, enabled)),
              nearby: (_) async => const [
                NearbyMarket(
                  station: 'Galileo',
                  system: 'Sol',
                  price: 250,
                  distanceLy: 0,
                ),
              ],
            );
          },
        ),
      ),
    );
    Finder inSite(final int id, final Finder child) => find.descendant(
      of: find.byKey(ValueKey('colonisation-depot-$id')),
      matching: child,
    );
    String summary(final int id) => tester
        .widget<Text>(find.byKey(ValueKey('colonisation-summary-$id')))
        .data!;
    String toBuy(final int id) => tester
        .widget<Text>(
          inSite(
            id,
            find.byKey(const ValueKey('colonisation-tobuy-powergenerators')),
          ),
        )
        .data!;
    Finder shoppingAmount(final String value) => find.descendant(
      of: find.byKey(const ValueKey('colonisation-buy-powergenerators')),
      matching: find.text(value),
    );
    expect(summary(1), contains('10 of it in the hold'));
    expect(summary(2), contains('10 on the carrier'));
    expect(summary(3), contains('4 on the carrier'));
    expect(toBuy(4), '10 t to buy');
    expect(
      find.byKey(const ValueKey('colonisation-buy-powergenerators')),
      findsOneWidget,
    );
    expect(shoppingAmount('16'), findsOneWidget);
    List<double> segments(final int id) => tester
        .widget<StackedBar>(find.byKey(ValueKey('colonisation-bar-$id')))
        .parts
        .map((part) => part.$1)
        .toList();
    expect(segments(1), [0, 1, 0]);
    expect(segments(2), [0, 0, 1]);
    expect(segments(3), [0, 0, 0.4]);
    expect(segments(4), [0, 0, 0]);

    final fourthTitle = find.text('SITE 4');
    final fourthSummary = find.byKey(const ValueKey('colonisation-summary-4'));
    await tester.tap(fourthTitle);
    await tester.pumpAndSettle();
    expect(fourthSummary, findsNothing);

    final title = find.text('SITE 2');
    final start = tester.getCenter(title);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, -22));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('colonisation-summary-2')), findsNothing);
    final firstTitle = find.text('SITE 1');
    final firstPosition = tester.getCenter(firstTitle);
    final compactHeight = tester
        .getSize(find.byKey(const ValueKey('colonisation-depot-2')))
        .height;
    await gesture.moveTo(firstPosition - const Offset(0, 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getCenter(firstTitle).dy, greaterThan(firstPosition.dy));
    expect(
      tester.getCenter(firstTitle).dy,
      lessThan(firstPosition.dy + compactHeight),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(firstTitle).dy,
      closeTo(firstPosition.dy + compactHeight, 0.1),
    );
    expect(tracker.state.depots.map((d) => d.marketId), [1, 2, 3, 4]);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tracker.state.depots.map((d) => d.marketId), [2, 1, 3, 4]);
    expect(summary(2), contains('10 of it in the hold'));
    expect(summary(1), contains('10 on the carrier'));
    expect(shoppingAmount('16'), findsOneWidget);
    expect(fourthSummary, findsNothing);
    await tester.tap(fourthTitle);
    await tester.pumpAndSettle();
    expect(fourthSummary, findsOneWidget);

    Finder commodity() => inSite(2, find.text('Power Generators'));
    final result = find.byKey(const ValueKey('nearby-Galileo'));
    await tester.tap(commodity());
    await tester.pumpAndSettle();
    expect(result, findsOneWidget);
    final checkbox = find.byKey(const ValueKey('colonisation-enabled-2'));
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(result, findsNothing);
    final toggle = find.byKey(const ValueKey('colonisation-toggle-2'));
    expect(tester.widget<IconButton>(toggle).onPressed, isNull);
    expect(commodity(), findsNothing);
    expect(summary(1), contains('10 of it in the hold'));
    expect(summary(3), contains('10 on the carrier'));
    expect(summary(4), contains('4 on the carrier'));
    expect(shoppingAmount('6'), findsOneWidget);
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(commodity(), findsNothing);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(result, findsNothing);
    expect(summary(2), contains('10 of it in the hold'));
    update(() => ship = 6);
    await tester.pumpAndSettle();
    expect(
      summary(2),
      allOf(contains('6 of it in the hold'), contains('4 on the carrier')),
    );
    expect(summary(1), contains('10 on the carrier'));
    expect(toBuy(3), '10 t to buy');
    expect(shoppingAmount('20'), findsOneWidget);

    update(() => ship = 26);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('colonisation-shopping')), findsNothing);
  });

  testWidgets('a site taller than the viewport can be dragged by its title', (
    tester,
  ) async {
    const height = 400.0;
    await tester.binding.setSurfaceSize(const Size(800, height));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tall = _site().copyWith(
      resources: [
        for (var i = 0; i < 20; i++)
          ConstructionResource(
            symbol: 'commodity-$i',
            name: 'Commodity $i',
            required: 100,
            provided: 0,
          ),
      ],
    );
    final other = ConstructionDepot(
      marketId: 8,
      station: 'Second Site',
      updated: tall.updated,
    );
    final depots = ValueNotifier([tall, other]);
    addTearDown(depots.dispose);
    await tester.pumpWidget(
      _host(
        ValueListenableBuilder(
          valueListenable: depots,
          builder: (_, order, _) => ColonisationView(
            state: ColonisationState(depots: order),
            onMove: (id, before) async {
              expect((id, before), (7, null));
              depots.value = [other, tall];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tallPanel = find.byKey(const ValueKey('colonisation-depot-7'));
    expect(tester.getSize(tallPanel).height, greaterThan(height));
    final title = find.text('FOUNDERS REST');
    final dragIcon = find.descendant(
      of: tallPanel,
      matching: find.byIcon(Icons.drag_handle),
    );
    expect(
      tester.getCenter(dragIcon).dx,
      lessThan(tester.getTopLeft(title).dx),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(title),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, 32));
    await tester.pumpAndSettle();
    expect(tester.getSize(tallPanel).height, lessThan(80));
    final secondTitle = tester.getCenter(find.text('SECOND SITE'));
    await gesture.moveTo(secondTitle + const Offset(0, 8));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(depots.value, [other, tall]);
    expect(tester.getSize(tallPanel).height, greaterThan(height));

    final cancelled = await tester.startGesture(
      tester.getCenter(title),
      kind: PointerDeviceKind.mouse,
    );
    await cancelled.moveBy(const Offset(0, 30));
    await tester.pumpAndSettle();
    expect(tester.getSize(tallPanel).height, lessThan(80));
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(depots.value, [other, tall]);
    expect(tester.getSize(tallPanel).height, greaterThan(height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the docked market tells what to buy for the site', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          hold: const {'steel': 400},
          market: const [
            MarketItem(
              symbol: 'steel',
              name: 'Steel',
              buyPrice: 4900,
              stock: 10000,
            ),
            MarketItem(symbol: 'gold', name: 'Gold', buyPrice: 9000, stock: 5),
            // Listed, but none to sell.
            MarketItem(symbol: 'water', name: 'Water', buyPrice: 300),
          ],
          marketStation: 'Jameson Memorial',
        ),
      ),
    );
    expect(find.text('BUY HERE: JAMESON MEMORIAL'), findsOneWidget);
    // Less what is aboard already.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('colonisation-buy-steel')),
        matching: find.text('3,600'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('colonisation-buy-water')), findsNothing);
    expect(find.byKey(const ValueKey('colonisation-buy-gold')), findsNothing);
  });

  testWidgets('Buy here skips the commander’s carrier market', (tester) async {
    final session = SessionStorage();
    final previousCarrier = session.carrier;
    final previousInventory = session.fleetCarrier;
    final previousStation = session.station;
    final previousColonisation = session.colonisation;
    addTearDown(() {
      session.carrier = previousCarrier;
      session.fleetCarrier = previousInventory;
      session.station = previousStation;
      session.colonisation = previousColonisation;
    });
    const ownCarrier = CarrierState(id: 42, callsign: 'ABC-123');
    session.carrier = ownCarrier;
    session.fleetCarrier = const FleetCarrierSnapshot(
      carrier: ownCarrier,
      cargo: {'steel': 400},
    );
    session.colonisation = ColonisationState(depots: [_site()]);

    Future<void> showMarket(final int id, final String name) async {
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
      session.station = StationServices.tryFromJson(tracker.state.toJson())!;
      await tester.pumpWidget(_host(ColonisationPage(key: ValueKey(id))));
    }

    final shopping = find.byKey(const ValueKey('colonisation-shopping'));
    await showMarket(42, 'Own carrier');
    expect(shopping, findsNothing);
    expect(find.text('400 on the carrier'), findsOneWidget);

    await showMarket(43, 'DEF-456');
    expect(shopping, findsOneWidget);
  });

  testWidgets('a missing commodity, opened, tells where to buy it nearby', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final asked = <NearbyQuery>[];
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          hold: const {'steel': 400},
          capacity: 720,
          pad: 3,
          nearby: (q) async {
            asked.add(q);
            return [
              NearbyMarket(
                station: 'Galileo',
                system: 'Sol',
                price: 3767,
                distanceLy: 12.4,
                supply: 480356,
                arrivalLs: 506,
                updated: DateTime.utc(2026, 12, 9),
              ),
            ];
          },
        ),
      ),
    );
    // Nothing is asked before the player opens it.
    expect(asked, isEmpty);
    await tester.tap(_needOf('steel'));
    await tester.pumpAndSettle();
    final q = asked.single;
    expect(q.commodity, 'Steel');
    expect(q.reference, 'Col 285 Sector PT-Q c5-24');
    expect(q.buying, isTrue);
    // A full hold; less would be missing more than the hold takes.
    expect(q.minSupply, 720);
    expect((q.toRequest()['filters'] as Map)['has_large_pad'], isNotNull);
    expect(find.byKey(const ValueKey('nearby-Galileo')), findsOneWidget);
    expect(find.textContaining('480,356  ·  Galileo'), findsOneWidget);
    expect(find.textContaining('506 ls'), findsOneWidget);
    expect(find.byKey(const ValueKey('nearby-copy-Galileo')), findsOneWidget);
    expect(find.textContaining('Market data from Spansh'), findsNothing);
    final result = tester.widget<Text>(
      find.textContaining('480,356  ·  Galileo'),
    );
    expect(result.style?.color, EdnaTheme.textHighEmphasis);
    expect(result.style?.fontWeight, FontWeight.bold);
    await tester.tap(_needOf('steel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nearby-Galileo')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an opened commodity survives leaving the page and coming back', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    await tester.pumpWidget(
      _host(
        ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, show, _) => show
              ? ColonisationView(
                  state: ColonisationState(depots: [_site()]),
                  nearby: (q) async => const [
                    NearbyMarket(
                      station: 'Galileo',
                      system: 'Sol',
                      price: 3767,
                      distanceLy: 12.4,
                    ),
                  ],
                )
              : const SizedBox(),
        ),
      ),
    );
    await tester.tap(_needOf('steel'));
    await tester.pumpAndSettle();
    shown.value = false;
    await tester.pumpAndSettle();
    shown.value = true;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('nearby-Galileo')), findsOneWidget);
  });

  testWidgets('completed sites alone leave no active shopping list', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site(complete: true)]),
        ),
      ),
    );
    expect(find.text('No active construction sites.'), findsOneWidget);
    expect(find.byKey(const ValueKey('colonisation-shopping')), findsNothing);
  });

  testWidgets('a finished site and the claim', (tester) async {
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(
            claim: ColonisationClaim(
              system: 'Col 285 Sector PT-Q c5-24',
              at: DateTime.utc(2025, 4, 9),
            ),
            depots: [_site(complete: true)],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('colonisation-claim')), findsOneWidget);
    expect(
      find.textContaining('deploy the colonisation beacon'),
      findsOneWidget,
    );
    expect(find.text('Complete'), findsNothing);
    expect(find.byKey(const ValueKey('colonisation-need-steel')), findsNothing);
    expect(find.byKey(const ValueKey('colonisation-shopping')), findsNothing);
  });

  testWidgets('a site is removed by hand once the player confirms', (
    tester,
  ) async {
    final removed = <int>[];
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          onRemove: (id) async => removed.add(id),
        ),
      ),
    );
    // Cancelled: nothing happens.
    await tester.tap(find.byKey(const ValueKey('colonisation-remove-7')));
    await tester.pumpAndSettle();
    expect(find.text('Remove Founders Rest?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removed, isEmpty);
    // Confirmed.
    await tester.tap(find.byKey(const ValueKey('colonisation-remove-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('colonisation-remove-confirm')));
    await tester.pumpAndSettle();
    expect(removed, [7]);
  });

  testWidgets('a failed removal says why', (tester) async {
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          onRemove: (id) async => throw Exception('no connection'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('colonisation-remove-7')));
    await tester.pumpAndSettle();
    // An active site: the dialog warns.
    expect(find.textContaining('still being built'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('colonisation-remove-confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no connection'), findsOneWidget);
  });

  testWidgets('without a way to remove, there is no button', (tester) async {
    await tester.pumpWidget(
      _host(ColonisationView(state: ColonisationState(depots: [_site()]))),
    );
    expect(find.byKey(const ValueKey('colonisation-remove-7')), findsNothing);
  });

  testWidgets('nothing yet says how to begin', (tester) async {
    await tester.pumpWidget(
      _host(const ColonisationView(state: ColonisationState())),
    );
    expect(find.byKey(const ValueKey('colonisation-empty')), findsOneWidget);
  });

  group('Raven Colonial', () {
    const project = RavenProject(buildId: 'b-42');

    Future<List<ConstructionDepot>> show(
      final WidgetTester tester,
      final Future<RavenProject?> Function() answer, {
      final int? systemAddress = 99,
      final Future<RavenRegistration> Function(ConstructionDepot)? registration,
      final RavenRegistrationSubmit? register,
    }) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final asked = <ConstructionDepot>[];
      await tester.pumpWidget(
        _host(
          ColonisationView(
            state: ColonisationState(
              depots: [_site(systemAddress: systemAddress)],
            ),
            ravenProject: (d) {
              asked.add(d);
              return answer();
            },
            ravenRegistration: registration ?? fetchRavenRegistration,
            ravenRegister: register ?? registerRavenProject,
          ),
        ),
      );
      await tester.pump();
      return asked;
    }

    testWidgets(
      'a tracked project shows its link without moving the construction summary',
      (tester) async {
        final answer = Completer<RavenProject?>();
        final asked = await show(tester, () => answer.future);
        expect(asked.single.systemAddress, 99);
        final link = find.byKey(const ValueKey('raven-open')).hitTestable();
        final summary = find.byKey(const ValueKey('colonisation-summary-7'));
        final system = find.text('Col 285 Sector PT-Q c5-24');
        final summaryBefore = tester.getRect(summary);
        final systemBefore = tester.getRect(system);
        expect(link, findsNothing);
        answer.complete(project);
        await tester.pumpAndSettle();
        expect(link, findsOneWidget);
        expect(find.text('Raven Colonial'), findsOneWidget);
        expect(tester.getRect(summary), summaryBefore);
        expect(tester.getRect(system), systemBefore);
        expect(
          tester.getTopLeft(link).dy,
          lessThan(tester.getTopLeft(summary).dy),
        );
        expect(find.byKey(const ValueKey('raven-summary')), findsNothing);
        expect(find.byKey(const ValueKey('raven-mine')), findsNothing);
      },
    );

    testWidgets('an unregistered site offers registration', (tester) async {
      await show(tester, () async => null);
      expect(
        find.byKey(const ValueKey('raven-open')).hitTestable(),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('raven-register')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets(
      'registers a selected plan and replaces the button with a link',
      (tester) async {
        var attempts = 0;
        await show(
          tester,
          () async => null,
          registration: (_) async => const RavenRegistration(
            canCreate: true,
            types: {'no_truss': 'Coriolis Starport'},
            plans: {'planned': 'Orbital port · Coriolis Starport'},
          ),
          register: (depot, {required buildName, buildType, planId}) async {
            attempts++;
            expect(depot.marketId, 7);
            expect(buildName, 'Founders Rest');
            expect(buildType, isNull);
            expect(planId, 'planned');
            return project;
          },
        );
        final register = find
            .byKey(const ValueKey('raven-register'))
            .hitTestable();
        await tester.tap(register);
        await tester.pumpAndSettle();
        expect(attempts, 0);
        await tester.tap(find.text('New project'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Orbital port · Coriolis Starport').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Register'));
        await tester.pumpAndSettle();
        expect(attempts, 1);
        expect(register, findsNothing);
        expect(
          find.byKey(const ValueKey('raven-open')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('an unavailable project leaves the construction data visible', (
      tester,
    ) async {
      await show(tester, () async => throw Exception('down'));
      expect(
        find.byKey(const ValueKey('raven-open')).hitTestable(),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('colonisation-summary-7')),
        findsOneWidget,
      );
    });

    testWidgets('a site without its system is not asked about', (tester) async {
      final asked = await show(
        tester,
        () async => project,
        systemAddress: null,
      );
      expect(asked, isEmpty);
      expect(
        find.byKey(const ValueKey('raven-open')).hitTestable(),
        findsNothing,
      );
    });
  });

  testWidgets('site panels collapse independently under the Colonies title', (
    tester,
  ) async {
    final first = _site(systemAddress: 99);
    final other = ConstructionDepot(
      marketId: 8,
      systemAddress: 101,
      updated: DateTime.utc(2025, 4, 10),
      station: 'Second Site',
      system: 'Sol',
      resources: first.resources,
    );
    final session = SessionStorage();
    final previous = session.colonisation;
    addTearDown(() => session.colonisation = previous);
    session.colonisation = ColonisationState(depots: [first]);
    expect(appBarText('colonisation'), 'Colonies');
    final state = session.colonisation = ColonisationState(
      depots: [first, other],
    );
    expect(appBarText('colonisation'), 'Colonies');

    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: state,
          onRemove: (_) async {},
          ravenProject: (depot) async =>
              depot.marketId == 7 ? const RavenProject(buildId: 'b-42') : null,
        ),
      ),
    );
    await tester.pump();
    final firstPanel = find.byKey(const ValueKey('colonisation-depot-7'));
    final otherPanel = find.byKey(const ValueKey('colonisation-depot-8'));
    final link = find.byKey(const ValueKey('raven-open')).hitTestable();
    expect(find.descendant(of: firstPanel, matching: link), findsOneWidget);
    expect(find.descendant(of: otherPanel, matching: link), findsNothing);
    expect(find.text('SECOND SITE'), findsOneWidget);

    final title = find.text('FOUNDERS REST');
    final firstHeader = find.ancestor(
      of: title,
      matching: find.byType(ListTile),
    );
    final toggle = find.byKey(const ValueKey('colonisation-toggle-7'));
    final firstSummary = find.byKey(const ValueKey('colonisation-summary-7'));
    final otherSummary = find.byKey(const ValueKey('colonisation-summary-8'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(firstSummary, findsNothing);
    expect(otherSummary, findsOneWidget);
    expect(find.byKey(const ValueKey('colonisation-remove-7')), findsOneWidget);

    final surface = find
        .descendant(of: firstPanel, matching: find.byType(Material))
        .first;
    final hitArea = find
        .descendant(of: firstHeader, matching: find.byType(InkWell))
        .first;
    final panelRect = tester.getRect(surface);
    expect(tester.getRect(hitArea), panelRect);
    expect(tester.getTopLeft(title).dx, panelRect.left + 12);

    await tester.tapAt(panelRect.centerLeft + const Offset(1, 0));
    await tester.pumpAndSettle();
    expect(firstSummary, findsOneWidget);
    expect(otherSummary, findsOneWidget);
    expect(find.descendant(of: firstPanel, matching: link), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// The name of the commodity [symbol] in the list of what the site needs:
/// where the player taps to open it.
Finder _needOf(final String symbol) => find
    .descendant(
      of: find.byKey(ValueKey('colonisation-need-$symbol')),
      matching: find.byType(Text),
    )
    .first;
