import 'package:edna/colonisation/colony_blueprint.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const slots = {1: (orbit: 3, surface: 1)};
  const relay = FacilityData(
    parentId: 1,
    type: 'Installation',
    subtype: 'Relay',
    layout: 'Enodia',
  );
  const twin = FacilityData(
    parentId: 1,
    type: 'Installation',
    subtype: 'Relay',
    layout: 'Ichnaea',
  );
  const port = FacilityData(parentId: 1, type: 'Dodec');

  test(
    'matches by parent, type and subtype, one market per requested facility',
    () {
      final result = PlanReconciliation(
        const [BlueprintFacility('A', relay), BlueprintFacility('B', relay)],
        const [
          BlueprintFacility('Already built', twin, marketId: 10),
          BlueprintFacility(
            'Different body',
            FacilityData(parentId: 2, type: 'Installation', subtype: 'Relay'),
            marketId: 11,
          ),
          BlueprintFacility(
            'Different subtype',
            FacilityData(
              parentId: 1,
              type: 'Installation',
              subtype: 'Communication',
            ),
            marketId: 12,
          ),
        ],
        slots,
      );
      expect(result.builds.single.name, 'B');
      expect(result.builds.single.layout, 'Enodia');
      expect(result.demolitions, {11, 12});
      expect(result.conflicts, isEmpty);
    },
  );

  test(
    'prefers protected ports, then exact markets, then finished stations',
    () {
      const wanted = [BlueprintFacility('One', port, marketId: 5)];
      const built = BlueprintFacility('Built', port, marketId: 4);
      const site = BlueprintFacility('Building', port, marketId: 5, site: true);
      const primary = BlueprintFacility(
        'Primary',
        port,
        marketId: 8,
        primary: true,
      );
      expect(
        PlanReconciliation(wanted, [site, built, primary], slots).demolitions,
        {4, 5},
      );
      expect(PlanReconciliation(wanted, [site, built], slots).demolitions, {4});
      final two = PlanReconciliation(
        [...wanted, const BlueprintFacility('Second', port)],
        [site, built, primary],
        slots,
      );
      expect(two.demolitions, {4});
      expect(two.builds, isEmpty);
      expect(
        PlanReconciliation(
          const [BlueprintFacility('New', port)],
          const [
            BlueprintFacility('Older depot', port, marketId: 2, site: true),
            built,
            BlueprintFacility('Later port', port, marketId: 6),
          ],
          slots,
        ).demolitions,
        {2, 6},
      );
    },
  );

  test(
    'unknown details, completed depots and primary ports prevent automatic demolition',
    () {
      final result = PlanReconciliation([], const [
        BlueprintFacility('Primary', port, marketId: 8, primary: true),
        BlueprintFacility(
          'Missing type',
          FacilityData(parentId: 1),
          marketId: 9,
        ),
        BlueprintFacility(
          'Missing subtype',
          FacilityData(parentId: 1, type: 'Outpost'),
          marketId: 10,
        ),
        BlueprintFacility(
          'Finished',
          relay,
          marketId: 11,
          site: true,
          completed: true,
        ),
      ], slots);
      expect(result.demolitions, isEmpty);
      expect(
        result.conflicts.map((c) => c.reason),
        unorderedEquals(['primary', 'unknown', 'unknown', 'completed']),
      );
    },
  );

  test(
    'a demolition frees its own layer and occupied names are disambiguated',
    () {
      final result = PlanReconciliation(
        const [
          BlueprintFacility('Beacon', relay),
          BlueprintFacility('No room', relay),
          BlueprintFacility(
            'Missing body',
            FacilityData(type: 'Dodec', parentId: 3),
          ),
        ],
        const [
          BlueprintFacility('BEACON', port, marketId: 7),
          BlueprintFacility(
            'Port',
            FacilityData(parentId: 1, type: 'CraterPort'),
            marketId: 9,
            surface: true,
          ),
        ],
        const {1: (orbit: 0, surface: 1)},
      );
      expect(result.demolitions, {7, 9});
      expect(result.builds.single.name, 'Beacon (2)');
      expect(result.conflicts.map((c) => c.reason), [
        'renamed',
        'slots',
        'location',
      ]);
      expect(result.conflicts.first.replacement, 'Beacon (2)');
    },
  );

  test('a station without subtypes matches a journal alias', () {
    final result = PlanReconciliation(
      const [
        BlueprintFacility('A', FacilityData(parentId: 1, type: 'Ocellus')),
      ],
      const [
        BlueprintFacility(
          'B',
          FacilityData(parentId: 1, type: 'Bernal'),
          marketId: 2,
        ),
      ],
      {},
    );
    expect(result.preview('').stations, 1);
    expect(result.demolitions, isEmpty);
    expect(result.builds, isEmpty);
  });
}
