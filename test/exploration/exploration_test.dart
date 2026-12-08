import 'package:edna/exploration/exploration_tracker.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(final String n, [final Map<String, dynamic>? m]) => {
  'timestamp': '2026-12-08T10:00:00Z',
  'event': n,
  ...?m,
};

Map<String, dynamic> scan(
  final int id,
  final String cls, {
  final bool disc = true,
  final double mass = 1.0,
  final String tf = '',
}) => ev('Scan', {
  'ScanType': 'Detailed',
  'BodyName': 'Sol $id',
  'BodyID': id,
  'SystemAddress': 1,
  'PlanetClass': cls,
  'MassEM': mass,
  'Radius': 6371000.0,
  'TerraformState': tf,
  'WasDiscovered': disc,
  'WasMapped': false,
  'DistanceFromArrivalLS': 100.0,
});

void main() {
  test('the journal names Earth-like worlds differently from EDSM', () {
    final journal = SystemBody.fromScan(scan(3, 'Earthlike body'))!;
    final edsm = SystemBody.fromScan(scan(3, 'Earth-like world'))!;
    expect(estimateScanValue(journal), estimateScanValue(edsm));
  });

  test('value of a one-earth-mass earth-like world is in the known range', () {
    final b = SystemBody.fromScan(scan(3, 'Earth-like world'))!;
    final v = estimateScanValue(b)!;
    // About 280k credits, with a generous tolerance: the table is from memory.
    expect(v, inInclusiveRange(220000, 340000));
    final mapped = estimateMappingValue(b)!;
    expect(mapped, greaterThan(v * 3));
    expect(estimateScanValue(b, firstDiscovered: true)!, greaterThan(v * 2));
  });

  test('stars and unknown things', () {
    final star = SystemBody.fromScan(
      ev('Scan', {
        'ScanType': 'AutoScan',
        'BodyName': 'Sol',
        'BodyID': 0,
        'StarType': 'G',
        'StellarMass': 1.0,
        'Radius': 695700000.0,
      }),
    )!;
    expect(estimateScanValue(star), greaterThan(2000));
    expect(estimateMappingValue(star), isNull);
  });

  test('unsold data piles up and is sold', () {
    final t = ExplorationTracker();
    t.apply(ev('Location', {'StarSystem': 'Sol'}));
    expect(t.apply(scan(3, 'Earth-like world')), isTrue);
    t.apply(scan(3, 'Earth-like world')); // the same body again
    expect(t.state.unsoldBodies, 1);
    t.apply(scan(4, 'Icy body', mass: 0.1));
    expect(t.state.unsoldBodies, 2);
    final scansOnly = t.state.unsoldScans;
    expect(
      t.apply(
        ev('SAAScanComplete', {
          'BodyID': 3,
          'SystemAddress': 1,
          'ProbesUsed': 5,
          'EfficiencyTarget': 6,
        }),
      ),
      isTrue,
    );
    expect(t.state.unsoldMapped, 1);
    expect(t.state.unsoldScans, greaterThan(scansOnly));
    t.apply(ev('SellExplorationData'));
    expect(t.state.unsoldBodies, 0);
    expect(t.state.unsoldScans, 0);
    t.apply(scan(5, 'Icy body'));
    t.apply(ev('Died'));
    expect(t.state.isEmpty, isTrue);
  });

  test('organic samples go log, sample, analyse', () {
    final t = ExplorationTracker();
    t.apply(
      ev('ScanOrganic', {
        'ScanType': 'Log',
        'Genus_Localised': 'Bacterium',
        'Species_Localised': 'Bacterium Aurasus',
      }),
    );
    expect(t.state.organic!.samples, 1);
    expect(t.state.organic!.minDistance, 500);
    t.apply(
      ev('ScanOrganic', {'ScanType': 'Sample', 'Genus_Localised': 'Bacterium'}),
    );
    expect(t.state.organic!.samples, 2);
    t.apply(
      ev('ScanOrganic', {
        'ScanType': 'Analyse',
        'Genus_Localised': 'Bacterium',
      }),
    );
    expect(t.state.organic, isNull);
    expect(t.state.unsoldOrganisms, 1);
    t.apply(ev('SellOrganicData'));
    expect(t.state.unsoldOrganisms, 0);
    expect(
      ExplorationState.tryFromJson(t.state.toJson()).toJson(),
      t.state.toJson(),
    );
  });

  testWidgets('system map shows worth, unsold data and organic progress', (
    tester,
  ) async {
    final t = ExplorationTracker();
    t.apply(ev('Location', {'StarSystem': 'Sol'}));
    t.apply(scan(3, 'Earth-like world'));
    t.apply(
      ev('ScanOrganic', {'ScanType': 'Log', 'Genus_Localised': 'Bacterium'}),
    );
    final body = SystemBody.fromScan(scan(3, 'Earth-like world'))!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            map: SystemMap(name: 'Sol', bodies: [body]),
            exploration: t.state,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('system-worth')), findsOneWidget);
    expect(find.byKey(const ValueKey('exploration-unsold')), findsOneWidget);
    expect(find.textContaining('500 m'), findsOneWidget);
  });
}
