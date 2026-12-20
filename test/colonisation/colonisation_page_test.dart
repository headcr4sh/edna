import 'dart:async' show Completer;

import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/navigation.dart' show appBarText;
import 'package:edna/station/station_services.dart' show MarketItem;
import 'package:edna/status/colonisation_page.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
    expect(
      find.text('ORBITAL CONSTRUCTION SITE: FOUNDERS REST'),
      findsOneWidget,
    );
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
      greaterThan(
        tester
            .getTopLeft(find.text('ORBITAL CONSTRUCTION SITE: FOUNDERS REST'))
            .dx,
      ),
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
    expect(
      find.byKey(const ValueKey('colonisation-buy-steel')),
      findsOneWidget,
    );
    // Less what is aboard already.
    expect(find.text('3,600 t needed'), findsOneWidget);
    expect(find.byKey(const ValueKey('colonisation-buy-water')), findsNothing);
    expect(find.byKey(const ValueKey('colonisation-buy-gold')), findsNothing);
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
    expect(find.text('Complete'), findsOneWidget);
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
          state: ColonisationState(depots: [_site(complete: true)]),
          onRemove: (id) async => removed.add(id),
        ),
      ),
    );
    // Cancelled: nothing happens.
    await tester.tap(find.byKey(const ValueKey('colonisation-remove-7')));
    await tester.pumpAndSettle();
    expect(
      find.text('Remove Orbital Construction Site: Founders Rest?'),
      findsOneWidget,
    );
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

    testWidgets('no project there shows nothing', (tester) async {
      await show(tester, () async => null);
      expect(
        find.byKey(const ValueKey('raven-open')).hitTestable(),
        findsNothing,
      );
    });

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

  testWidgets('multiple sites get their own panels under one page title', (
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
    expect(appBarText('colonisation'), 'Colonisation');
    final state = session.colonisation = ColonisationState(
      depots: [first, other],
    );
    expect(appBarText('colonisation'), 'Colonisation');

    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: state,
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
