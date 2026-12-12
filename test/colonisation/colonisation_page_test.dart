import 'package:edna/frontier/capi_model.dart' show CapiStatus;
import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/station/station_services.dart' show MarketItem;
import 'package:edna/status/colonisation_page.dart';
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

Widget _host(final Widget view) => MaterialApp(home: Scaffold(body: view));

void main() {
  testWidgets('a site shows what is missing, the hold and the trips', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          hold: const {'steel': 400},
          capacity: 720,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.text('Orbital Construction Site: Founders Rest'),
      findsOneWidget,
    );
    expect(find.text('25.0 %'), findsOneWidget);
    // 4,000 + 100 t missing, 400 t aboard: (4,100 - 400) / 720 -> 6 trips.
    final summary = tester.widget<Text>(
      find.byKey(const ValueKey('colonisation-summary-7')),
    );
    expect(summary.data, contains('4,100 t still needed'));
    expect(summary.data, contains('400 t of it in the hold'));
    expect(summary.data, contains('6 more trips'));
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
    expect(find.text('You delivered 300 t'), findsOneWidget);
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
    expect(summary.data, contains('400 t of it in the hold'));
    // 1,600 t steel + 100 t water.
    expect(summary.data, contains('1,700 t on the carrier'));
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
    expect(find.textContaining('Log in at Frontier'), findsOneWidget);
  });

  testWidgets('a carrier hold not counted while CAPI is down says so', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ColonisationView(
          state: ColonisationState(depots: [_site()]),
          carrierUncounted: true,
          capiStatus: CapiStatus.unavailable,
        ),
      ),
    );
    expect(find.textContaining('Log in at Frontier'), findsNothing);
    expect(find.textContaining('does not answer'), findsOneWidget);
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
    expect(find.text('Buy here: Jameson Memorial'), findsOneWidget);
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
    expect(find.textContaining('480,356 t'), findsOneWidget);
    expect(find.textContaining('506 ls'), findsOneWidget);
    expect(find.byKey(const ValueKey('nearby-copy-Galileo')), findsOneWidget);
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
    const project = RavenProject(
      buildId: 'b-42',
      name: 'Founders Rest',
      architect: 'Raven',
      need: {'steel': 3500, 'water': 0},
      assigned: {
        'jameson': ['steel', 'water'],
        'raven': ['steel'],
      },
      carriers: ['Shady Rest'],
    );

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
            commander: 'Jameson',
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

    testWidgets('a tracked project shows its counts and what is yours', (
      tester,
    ) async {
      final asked = await show(tester, () async => project);
      expect(asked.single.systemAddress, 99);
      expect(find.text('Raven Colonial: Founders Rest'), findsOneWidget);
      expect(find.byKey(const ValueKey('raven-summary')), findsOneWidget);
      expect(
        (tester.widget<Text>(find.byKey(const ValueKey('raven-summary')))).data,
        contains('3,500 t still needed, as its commanders counted'),
      );
      expect(
        (tester.widget<Text>(find.byKey(const ValueKey('raven-mine')))).data,
        'Assigned to you: Steel 3,500 t',
      );
      expect(find.textContaining('Architect: Raven'), findsOneWidget);
      expect(find.byKey(const ValueKey('raven-open')), findsOneWidget);
    });

    testWidgets('no project there shows nothing', (tester) async {
      await show(tester, () async => null);
      expect(find.byKey(const ValueKey('raven-project')), findsNothing);
      expect(find.byKey(const ValueKey('raven-error')), findsNothing);
    });

    testWidgets('an error is said once, quietly', (tester) async {
      await show(tester, () async => throw Exception('down'));
      expect(find.byKey(const ValueKey('raven-error')), findsOneWidget);
    });

    testWidgets('a site without its system is not asked about', (tester) async {
      final asked = await show(
        tester,
        () async => project,
        systemAddress: null,
      );
      expect(asked, isEmpty);
      expect(find.byKey(const ValueKey('raven-project')), findsNothing);
    });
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
