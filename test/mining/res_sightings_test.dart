import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/mining/edtools_res.dart';
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/mining/res_sightings.dart';
import 'package:edna/mining/mining_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _kuang = 2869708727649;

Map<String, dynamic> ev(
  final String event,
  final String at, [
  final Map<String, dynamic> f = const {},
]) => {'timestamp': '2030-01-01T$at:00Z', 'event': event, ...f};

Map<String, dynamic> signal(final String at, final int scenario) =>
    ev('FSSSignalDiscovered', at, {
      'SystemAddress': _kuang,
      'SignalName': '\$MULTIPLAYER_SCENARIO${scenario}_TITLE;',
      'SignalName_Localised': 'Resource Extraction Site',
    });

final jump = ev('FSDJump', '10:01', {
  'StarSystem': 'Kuang',
  'SystemAddress': _kuang,
  'StarPos': [55.0625, -93.625, 90.5],
});

final drop = ev('SupercruiseDestinationDrop', '10:05', {
  'Type': r'$MULTIPLAYER_SCENARIO79_TITLE;',
  'Type_Localised': 'Resource Extraction Site [Hazardous]',
  'Threat': 2,
});

final exit = ev('SupercruiseExit', '10:05', {
  'StarSystem': 'Kuang',
  'SystemAddress': _kuang,
  'Body': 'Kuang 4 A Ring',
  'BodyID': 12,
  'BodyType': 'PlanetaryRing',
});

/// Kuang as edtools.cc lists it, and a system the journal does not know.
final _list = ResList.tryFromJson({
  'Kuang': {
    'x': '55.0625',
    'y': '-93.625',
    'z': '90.5',
    'high': '3,4',
    'low': '4',
    'notes': 'station in system, Emp',
    'dist_ls': {'3': 95, '4': 174},
  },
  'Pera': {
    'x': '30.59375',
    'y': '-84.15625',
    'z': '63.03125',
    'haz': '3',
    'dist_ls': {'3': 2997},
  },
});

void main() {
  test('the mining session knows the RES the player is in', () {
    final t = MiningTracker();
    expect(t.apply(drop), isTrue);
    expect(t.session.site, ResKind.hazardous);
    expect(t.session.isEmpty, isTrue, reason: 'nothing mined yet');
    expect(
      MiningSession.tryFromJson(t.session.toJson())!.site,
      ResKind.hazardous,
      reason: 'the trip to clients',
    );
    expect(t.apply(drop), isFalse);
    expect(t.apply(ev('SupercruiseEntry', '10:30')), isTrue);
    expect(t.session.site, isNull);
    t.apply(drop);
    expect(t.apply(ev('LoadGame', '11:00')), isTrue);
    expect(t.session.site, isNull);
    // Dropping at anything else is not a RES.
    t.apply(drop);
    t.apply(ev('SupercruiseDestinationDrop', '11:10', {'Type': 'Kuang 4'}));
    expect(t.session.site, isNull);
  });

  test('signals before the jump get their system when it comes', () {
    final t = ResSightingTracker();
    // The game writes the signals of a system before the jump into it.
    expect(t.apply(signal('10:00', 78)).single.system, isNull);
    final named = t.apply(jump);
    expect(named.single.system?.name, 'Kuang');
    expect(t.apply(signal('10:02', 77)).single.name, 'Kuang');
    // Other signals are no RES.
    expect(t.apply(signal('10:02', 80)), isEmpty);
    expect(t.sightings, hasLength(2));
  });

  test('a drop into a RES tells its ring', () {
    final t = ResSightingTracker()..apply(jump);
    expect(t.apply(drop), isEmpty);
    final ring = t.apply(exit).single;
    expect(ring.kind, ResKind.hazardous);
    expect(ring.ring, 'Kuang 4 A Ring');
    expect(ring.shortRing, '4 A Ring');
    expect(ring.system?.x, 55.0625);
    // Leaving at a station after supercruise is no RES.
    t
      ..apply(ev('SupercruiseEntry', '10:40'))
      ..apply(ev('SupercruiseExit', '10:41', {...exit, 'BodyType': 'Station'}));
    expect(t.sightings, hasLength(1));
    expect(
      ResSighting.tryFromJson(ring.toJson())!.toJson(),
      ring.toJson(),
      reason: 'the trip to clients',
    );
  });

  test('the journal goes before the list, whose notes stay', () {
    final t = ResSightingTracker()
      ..apply(jump)
      ..apply(signal('10:02', 79))
      ..apply(drop)
      ..apply(exit)
      ..apply(signal('10:03', 77));
    final merged = withSightings(_list, t.sightings);
    final kuang = merged.systems.firstWhere((s) => s.name == 'Kuang');
    expect(kuang.fromJournal, isTrue);
    expect(kuang.sites, {
      ResKind.hazardous: [('4 A Ring', null)],
      ResKind.low: <(String, int?)>[],
    });
    expect(kuang.notes, 'station in system, Emp');
    final pera = merged.systems.firstWhere((s) => s.name == 'Pera');
    expect(pera.fromJournal, isFalse);

    // A system the list lacks joins it.
    final other = ResSighting(
      address: 1,
      kind: ResKind.high,
      seen: DateTime.utc(2030),
      name: 'Elsewhere',
      x: 0,
      y: 0,
      z: 0,
    );
    expect(withSightings(_list, [other]).systems.map((s) => s.name), [
      'Kuang',
      'Pera',
      'Elsewhere',
    ]);
    // One whose place is not known yet cannot be placed.
    final unplaced = ResSighting(
      address: 2,
      kind: ResKind.high,
      seen: DateTime.utc(2030),
    );
    expect(withSightings(_list, [unplaced]), same(_list));
  });

  testWidgets('mining names the site and marks journal systems', (
    tester,
  ) async {
    final miner = MiningTracker()..apply(drop);
    final t = ResSightingTracker()
      ..apply(jump)
      ..apply(drop)
      ..apply(exit);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(child: RefinedList(mining: miner.session)),
              Expanded(
                child: ResNearbyList(
                  here: const GalaxySystem(
                    name: 'Kuang',
                    x: 55.0625,
                    y: -93.625,
                    z: 90.5,
                  ),
                  ask: () => Future.error(StateError('offline')),
                  sightings: t.sightings,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mining-site')), findsOneWidget);
    expect(find.text('Hazardous RES'), findsWidgets);
    // Even without the list, the journal tells.
    expect(
      find.byKey(const ValueKey('mining-res-journal-Kuang')),
      findsOneWidget,
    );
    expect(find.text('Hazardous RES: 4 A Ring'), findsOneWidget);
  });
}
