import 'dart:convert';

import 'package:edna/codex/codex.dart' show commodityNameOf;
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/colonisation/construction_prices.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/station/station_services.dart' show MarketItem;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ConstructionMaterials.load);

  test('every facility and primary port has named, searchable commodities', () {
    final catalog = ConstructionMaterials.current;
    for (final entry in facilityLayouts.entries) {
      for (final key in entry.value.keys) {
        for (final primary in [false, if (canBePrimary(entry.key)) true]) {
          final manifest = catalog.requirements(
            entry.key,
            key.isEmpty ? null : key,
            primary: primary,
          );
          expect(manifest, isNotEmpty, reason: '${entry.key} $key $primary');
          for (final item in manifest.entries) {
            expect(item.value, isPositive);
            expect(commodityNameOf(item.key), isNotNull, reason: item.key);
            expect(constructionPrices[item.key], isPositive, reason: item.key);
          }
        }
      }
    }
    int total(bool primary) => catalog
        .requirements('Dodec', null, primary: primary)
        .values
        .reduce((a, b) => a + b);
    expect(total(true), 269924);
    expect(total(false), 236304);
  });

  test(
    'identification compares all quantities and keeps ambiguous fields empty',
    () {
      final catalog = ConstructionMaterials.current;
      const empty = FacilityData(parentId: 7);
      FacilityData identify(String type, String? subtype) => catalog.identify(
        empty,
        catalog.requirements(type, subtype),
        primary: false,
      );
      final relay = identify('Installation', 'Relay');
      expect(relay.toJson(), {
        'type': 'Installation',
        'subtype': 'Relay',
        'parentId': 7,
      });
      expect(identify('Installation', 'Communication').toJson(), {
        'type': 'Installation',
        'parentId': 7,
      });
      expect(identify('Outpost', 'Commercial').toJson(), {
        'type': 'Outpost',
        'parentId': 7,
      });
      expect(identify('Orbis', null), same(empty));
      expect(identify('Coriolis', null), same(empty));
      expect(identify('Installation', 'Space Farm').layout, 'Demeter');
      final altered = {
        ...catalog.requirements('Installation', 'Relay'),
        'steel': 2438,
        'polymers': 194,
      };
      expect(catalog.identify(empty, altered, primary: false), same(empty));
      expect(
        catalog.identify(
          empty,
          catalog.requirements('Dodec', null, primary: true),
          primary: false,
        ),
        same(empty),
      );
      expect(
        catalog.identify(
          relay,
          catalog.requirements('Installation', 'Space Bar'),
          primary: false,
        ),
        same(relay),
      );
    },
  );

  test(
    'real and planned cargo share stock once across selected colonies and Buy Here',
    () {
      const relay = PlannedFacility(
        id: 1,
        parentId: 1,
        name: 'Relay',
        type: 'Installation',
        subtype: 'Relay',
      );
      const paused = PlannedFacility(
        id: 2,
        parentId: 1,
        name: 'Later',
        type: 'Coriolis',
        paused: true,
      );
      const second = PlannedFacility(
        id: 3,
        parentId: 2,
        name: 'Bar',
        type: 'Installation',
        subtype: 'Space Bar',
      );
      final original = ColonisationState(
        plans: const {
          '42': [relay, paused],
          '43': [second],
        },
        depots: [
          ConstructionDepot(
            marketId: 1,
            updated: DateTime.utc(2026),
            systemAddress: 42,
            resources: const [
              ConstructionResource(
                symbol: 'steel',
                name: 'Steel',
                required: 500,
                provided: 400,
              ),
            ],
          ),
        ],
      );
      final state = ColonisationState.tryFromJson(
        jsonDecode(jsonEncode(original.toJson())),
      );
      const supplies = ConstructionSupplies(
        hold: {'steel': 50},
        carrier: {'steel': 200},
        market: [
          MarketItem(
            symbol: 'steel',
            name: 'Steel',
            stock: 5000,
            buyPrice: 100,
          ),
        ],
      );
      final here = supplies.systemDemand(state, system: 'Test', address: '42');
      expect(
        here.singleWhere((r) => r.symbol == 'steel').remaining,
        2437 + 100,
      );
      expect(supplies.needs(here)['steel']!.quantity, 2437 + 100 - 250);
      expect(supplies.shoppingList(state).single.need, 2437 + 100 + 2483 - 250);
      expect(
        supplies.systemDemand(state, system: 'Elsewhere', address: '44'),
        isEmpty,
      );
      expect(state.depots, hasLength(1));
    },
  );
}
