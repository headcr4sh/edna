import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _address = 1234;

Map<String, dynamic> ev(final String name, [final Map<String, dynamic>? m]) => {
  'timestamp': '2026-12-08T10:00:00Z',
  'event': name,
  ...?m,
};

Map<String, dynamic> scan(
  final int id,
  final String name, {
  final String? planet,
  final String? star,
  final String tf = '',
  final bool landable = false,
  final double ls = 100,
}) => ev('Scan', {
  'ScanType': 'Detailed',
  'BodyName': name,
  'BodyID': id,
  'StarSystem': 'Col 285 Sector AB-C d1',
  'SystemAddress': _address,
  'DistanceFromArrivalLS': ls,
  'PlanetClass': ?planet,
  'StarType': ?star,
  'TerraformState': tf,
  'Landable': landable,
  'MassEM': 1.0,
  'StellarMass': 1.0,
  'WasDiscovered': false,
  'WasMapped': false,
});

const _sys = 'Col 285 Sector AB-C d1';
const _stratum = r'$Codex_Ent_Stratum_Genus_Name;';
const _tectonicas = r'$Codex_Ent_Stratum_07_Name;';
const _tectonicasLime = r'$Codex_Ent_Stratum_07_K_Name;';

Map<String, dynamic> oxygenWorld() => {
  ...scan(2, '$_sys 2', planet: 'High metal content body', landable: true),
  'AtmosphereType': 'Oxygen',
  'SurfaceTemperature': 180,
  'SurfaceGravity': 3.0,
};

Map<String, dynamic> codex(
  final String variant, {
  final int body = 2,
  final int system = _address,
  final int? entry,
  final String? name,
}) => ev('CodexEntry', {
  'SystemAddress': system,
  'BodyID': body,
  'EntryID': ?entry,
  'Name': variant,
  'Name_Localised': ?name,
  'IsNewEntry': false,
});

Map<String, dynamic> signals(
  final int id,
  final int bio, [
  final List<Object>? g,
]) => ev(g == null ? 'FSSBodySignals' : 'SAASignalsFound', {
  'BodyName': '$_sys $id',
  'BodyID': id,
  'SystemAddress': _address,
  'Signals': [
    {
      'Type': r'$SAA_SignalType_Biological;',
      'Type_Localised': 'Biological',
      'Count': bio,
    },
  ],
  'Genuses': ?g,
});

Map<String, dynamic> organic(
  final int body,
  final String genus,
  final String t,
) => ev('ScanOrganic', {
  'ScanType': t,
  'Genus': '\$Codex_Ent_${genus}_Genus_Name;',
  'Genus_Localised': genus,
  'SystemAddress': _address,
  'Body': body,
});

/// Arrived, honked, found everything, mapped what is worth it.
SurveyTracker surveyed() {
  final t = SurveyTracker();
  for (final e in [
    ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}),
    ev('FSSDiscoveryScan', {
      'BodyCount': 4,
      'NonBodyCount': 2,
      'Progress': 0.25,
      'SystemAddress': _address,
    }),
    scan(0, _sys, star: 'K', ls: 0),
    scan(1, '$_sys 1', planet: 'Earthlike body', ls: 500),
    scan(2, '$_sys 2', planet: 'Icy body', landable: true, ls: 900),
    scan(3, '$_sys 3', planet: 'Sudarsky class I gas giant', ls: 1500),
    // A belt cluster: no star, no planet, not counted.
    ev('Scan', {
      'ScanType': 'Detailed',
      'BodyName': '$_sys A Belt Cluster 1',
      'BodyID': 9,
      'SystemAddress': _address,
    }),
    signals(2, 2),
    ev('FSSAllBodiesFound', {'SystemAddress': _address, 'Count': 4}),
  ]) {
    t.apply(e);
  }
  return t;
}

void main() {
  testWidgets('body prediction only shows useful scores during FSS', (
    tester,
  ) async {
    final visible = find.byKey(const ValueKey('survey-body-prediction'));
    Future<void> show(
      SystemSurvey survey, {
      Map<String, double> scores = const {
        'elw': .0519,
        'terraformable': .8176,
        'water': .11,
      },
      SystemMap? map,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SurveyView(
            survey: survey,
            systemMap: map,
            bodyPrediction: HonkPrediction.tryFromJson(scores),
          ),
        ),
      );
    }

    await show(const SystemSurvey(system: _sys));
    expect(visible, findsNothing);
    const pending = SystemSurvey(system: _sys, honked: true, bodyCount: 16);
    await show(pending);
    expect(visible, findsOneWidget);
    expect(find.text('Earth-like world'), findsOneWidget);
    expect(find.text('81.8%'), findsOneWidget);
    expect(find.text('Water world'), findsNothing);
    expect(find.text('Ammonia world'), findsNothing);
    const low = {'elw': .0199, 'terraformable': .2999, 'water': .1499};
    await show(pending, scores: {...low, 'ammonia': .0299});
    expect(visible, findsNothing);
    await show(pending, scores: {...low, 'ammonia': .03});
    expect(find.text('Ammonia world'), findsOneWidget);
    expect(find.text('3%'), findsOneWidget);
    await show(pending, scores: {...low, 'ammonia': .05});
    expect(tester.widget<Text>(find.text('5%')).style?.color, EdnaTheme.orange);
    await show(pending, scores: {...low, 'ammonia': .08});
    expect(tester.widget<Text>(find.text('8%')).style?.color, EdnaTheme.ok);

    await show(
      pending,
      map: const SystemMap(name: _sys, bodyCount: 16, allBodiesFound: true),
    );
    expect(visible, findsNothing);
    await show(
      const SystemSurvey(
        system: _sys,
        honked: true,
        bodyCount: 16,
        allFound: true,
      ),
    );
    expect(visible, findsNothing);
  });

  testWidgets('predictions flow in score order and wrap as label/value pairs', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1500, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: SurveyView(
          survey: const SystemSurvey(system: _sys, honked: true, bodyCount: 16),
          bodyPrediction: HonkPrediction.tryFromJson({
            'elw': .045,
            'terraformable': .75,
            'water': .39,
            'ammonia': .087,
          }),
        ),
      ),
    );
    const pairs = [
      ('Terraformable planet', '75%'),
      ('Water world', '39%'),
      ('Ammonia world', '8.7%'),
      ('Earth-like world', '4.5%'),
    ];
    Rect bounds(String text) => tester.getRect(find.text(text));
    final y = bounds(pairs.first.$1).center.dy;
    var right = 0.0;
    for (final (label, score) in pairs) {
      expect(bounds(label).center.dy, closeTo(y, 1));
      expect(bounds(label).left, greaterThan(right));
      right = bounds(score).right;
    }
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      bounds(pairs.last.$1).top,
      greaterThan(bounds(pairs.first.$1).bottom),
    );
    for (final (label, score) in pairs) {
      expect(bounds(score).center.dy, closeTo(bounds(label).center.dy, 1));
      expect(bounds(score).left - bounds(label).right, inInclusiveRange(0, 8));
    }
  });

  tearDown(() => TrLocale.language = null);

  group('SurveyTracker', () {
    testWidgets(
      'Explore lists noteworthy signals below Bodies for the active system',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final tracker = SurveyTracker();
        Map<String, dynamic> discovered(
          final String name, {
          final String? type,
          final int address = _address,
          final bool? station,
          final int? expiry,
        }) => ev('FSSSignalDiscovered', {
          'SignalName': name,
          'SignalType': ?type,
          'SystemAddress': address,
          'IsStation': ?station,
          'TimeRemaining': ?expiry,
        });

        tracker.apply(
          ev('Location', {'StarSystem': 'Departure', 'SystemAddress': 42}),
        );
        tracker.apply(
          discovered('Beacon Elsewhere', type: 'TouristBeacon', address: 7),
        );
        tracker.apply(discovered('Exploration One ABC-123', station: true));
        tracker.apply(discovered(r'$Fixed_Event_Life_Cloud;'));
        expect(tracker.survey.systemSignals, isEmpty);

        tracker.apply(
          ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}),
        );
        tracker.apply(scan(0, _sys, star: 'G'));
        tracker.apply(scan(1, '$_sys 1', planet: 'Earthlike body'));
        tracker.apply(
          discovered('Exploration One ABC-123', type: 'FleetCarrier'),
        );
        tracker.apply(discovered('Gagarin Gate', type: 'StationAsteroid'));
        tracker.apply(discovered('Guardian Beacon', type: 'Generic'));
        tracker.apply(discovered('Guardian Beacon', type: 'Generic'));
        tracker.apply(
          discovered('Unidentified signal source', type: 'USS', expiry: 180),
        );
        tracker.apply(
          discovered('Resource Extraction Site', type: 'ResourceExtraction'),
        );
        tracker.apply(discovered('Nav Beacon', type: 'NavBeacon'));

        final survey = SystemSurvey.tryFromJson(tracker.survey.toJson());
        expect(
          survey.systemSignals.map((signal) => signal.kind),
          unorderedEquals([
            SystemSignalKind.fleetCarrier,
            SystemSignalKind.station,
            SystemSignalKind.stellarPhenomena,
            SystemSignalKind.guardianBeacon,
          ]),
        );
        await tester.pumpWidget(MaterialApp(home: SurveyView(survey: survey)));
        final box = find.byKey(const ValueKey('survey-system-signals'));
        final bodies = find.byKey(const ValueKey('survey-bodies'));
        final mapping = find.byKey(const ValueKey('survey-map'));
        expect(
          tester.getTopLeft(box).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(bodies).dy),
        );
        expect(
          tester.getBottomLeft(box).dy,
          lessThanOrEqualTo(tester.getTopLeft(mapping).dy),
        );
        expect(
          find.text(
            'Exploration One ABC-123 · Fleet Carrier',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.text('Gagarin Gate · Station', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Notable stellar phenomena', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Guardian Beacon', findRichText: true),
          findsOneWidget,
        );

        tracker.apply(
          ev('FSDJump', {'StarSystem': 'Next', 'SystemAddress': 7}),
        );
        tracker.apply(
          ev('FSSDiscoveryScan', {
            'SystemAddress': 7,
            'BodyCount': 1,
            'NonBodyCount': 2,
          }),
        );
        tracker.apply(discovered('Nav Beacon', type: 'NavBeacon', address: 7));
        tracker.apply(
          discovered('Unidentified signal source', type: 'USS', address: 7),
        );
        expect(tracker.survey.nonBodyCount, 2);
        expect(tracker.survey.systemSignals, isEmpty);
        await tester.pumpWidget(
          MaterialApp(home: SurveyView(survey: tracker.survey)),
        );
        expect(box, findsNothing);
      },
    );

    testWidgets('non-routine body signals make a mapping target', (
      tester,
    ) async {
      final tracker = surveyed();
      Map<String, dynamic> surface(
        final String event,
        final int id,
        final List<(String, int)> types, {
        final String suffix = '',
      }) => ev(event, {
        'BodyName': '$_sys $id$suffix',
        'BodyID': id,
        'SystemAddress': _address,
        'Signals': [
          for (final (type, count) in types) {'Type': type, 'Count': count},
        ],
      });
      const guardian = r'$SAA_SignalType_Guardian;';
      tracker.apply(
        surface('FSSBodySignals', 4, const [
          (r'$SAA_SignalType_Geological;', 3),
          (r'$PlanetaryMiningLocation_Name;', 2),
        ]),
      );
      expect(
        tracker.apply(
          surface('FSSBodySignals', 6, const [
            (r'$PlanetaryMiningLocation_Name;', 2),
          ]),
        ),
        isFalse,
      );
      tracker.apply(
        surface('SAASignalsFound', 5, const [
          ('Platinum', 1),
        ], suffix: ' A Ring'),
      );
      expect(tracker.survey.mapTargets.map((b) => b.id), [1, 2]);

      tracker.apply(surface('FSSBodySignals', 3, const [(guardian, 1)]));
      tracker.apply(signals(3, 1));
      tracker.apply(
        surface('SAASignalsFound', 3, const [
          (guardian, 2),
          (r'$SAA_SignalType_Thargoid;', 1),
          (r'$SAA_SignalType_Human;', 1),
          (r'$SAA_SignalType_Other;', 1),
        ]),
      );
      // An FSS update may omit the surface signals the DSS has already seen.
      tracker.apply(
        surface('FSSBodySignals', 3, const [
          (r'$SAA_SignalType_Geological;', 1),
        ]),
      );
      final survey = SystemSurvey.tryFromJson(tracker.survey.toJson());
      expect(survey.mapTargets.map((b) => b.id), [3, 1, 2]);
      expect(survey.mapTargets.first.bio, 1);
      expect(
        survey.mapTargets.first.surfaceSignals.map((s) => (s.type, s.count)),
        [('guardian', 2), ('thargoid', 1), ('human', 1), ('other', 1)],
      );
      await tester.pumpWidget(MaterialApp(home: SurveyView(survey: survey)));
      expect(find.text('Guardian signals · 2'), findsOneWidget);
      expect(find.text('Thargoid signals · 1'), findsOneWidget);
      expect(find.text('Human signals · 1'), findsOneWidget);
      expect(find.text('Other surface signals · 1'), findsOneWidget);
    });

    test('arriving asks for the honk, the honk tells the count', () {
      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      expect(t.survey.system, _sys);
      expect(t.survey.step, SurveyStep.honk);
      t.apply(
        ev('FSSDiscoveryScan', {'BodyCount': 4, 'SystemAddress': _address}),
      );
      expect(t.survey.honked, isTrue);
      expect(t.survey.bodyCount, 4);
      expect(t.survey.step, SurveyStep.fss);
    });

    test('scans fill the list; mapping and organics follow', () {
      final t = surveyed();
      expect(
        t.apply(
          ev('SAAScanComplete', {
            'BodyID': 18,
            'BodyName': '$_sys 3 B Ring',
            'SystemAddress': _address,
          }),
        ),
        isFalse,
      );
      final s = t.survey;
      expect(s.scanned, 4, reason: 'the belt cluster is not a body');
      expect(s.fssDone, isTrue);
      expect(s.mapTargets.map((b) => b.id), [1, 2]);
      expect(s.mapTargets.first.valuableClass, isTrue);
      expect(s.mapTargets.first.mapValue, isNotNull);
      expect(s.bioTargets.single.bio, 2);
      expect(s.step, SurveyStep.map);

      t.apply(ev('SAAScanComplete', {'BodyID': 1, 'SystemAddress': _address}));
      t.apply(ev('SAAScanComplete', {'BodyID': 2, 'SystemAddress': _address}));
      t.apply(
        signals(2, 2, [
          {
            'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
            'Genus_Localised': 'Bacterium',
          },
          {
            'Genus': r'$Codex_Ent_Stratum_Genus_Name;',
            'Genus_Localised': 'Stratum',
          },
        ]),
      );
      expect(t.survey.step, SurveyStep.bio);
      expect(t.survey.bioTargets.single.genuses.map((g) => g.name), [
        'Bacterium',
        'Stratum',
      ]);

      for (final type in ['Log', 'Sample', 'Analyse']) {
        t.apply(organic(2, 'Bacterial', type));
      }
      final body = t.survey.bioTargets.single;
      expect(body.genuses.first.done, isTrue);
      expect(body.analysed, 1);
      expect(body.bioDone, isFalse);
      for (final type in ['Log', 'Sample', 'Analyse']) {
        t.apply(organic(2, 'Stratum', type));
      }
      expect(t.survey.bioTargets.single.analysed, 2);
      expect(t.survey.bioTargets.single.bioDone, isFalse);
      expect(t.survey.step, SurveyStep.bio);
      t.apply(codex(r'$Codex_Ent_Bacterial_01_O_Name;'));
      t.apply(codex(_tectonicasLime, entry: 2420702));
      expect(t.survey.bioTargets.single.bioDone, isTrue);
      expect(t.survey.step, SurveyStep.done);
    });

    test('FSS candidates use the scan and are narrowed by mapped genera', () {
      final t = surveyed()
        ..apply(signals(2, 2))
        ..apply(oxygenWorld());
      SurveyBody body() => t.survey.bioTargets.single;
      expect(body().genuses, isEmpty);
      expect(body().possibleSpecies.map((final s) => (s.name, s.value)), [
        ('Bacterium Volu', 7774700),
        ('Stratum Tectonicas', 19010800),
      ]);
      t.apply({...oxygenWorld(), 'SurfaceTemperature': 160});
      expect(body().possibleSpecies.map((final s) => s.name), [
        'Bacterium Volu',
      ]);
      t
        ..apply(oxygenWorld())
        ..apply(
          signals(2, 2, [
            {'Genus': _stratum, 'Genus_Localised': 'Stratum'},
          ]),
        );
      expect(body().possibleSpecies.single.name, 'Stratum Tectonicas');
      t.apply({
        ...organic(2, 'Stratum', 'Log'),
        'Species': _tectonicas,
        'Species_Localised': 'Stratum Tectonicas',
      });
      expect(body().possibleSpecies, isEmpty);
      expect(body().genuses.single.species?.value, 19010800);
      expect(body().genuses.single.codexScanned, isFalse);
    });

    test('ammonia-bearing gas giants use the gas giant valuation', () {
      SystemBody planet(final String type) => SystemBody(
        id: 1,
        name: '$_sys 1',
        kind: BodyKind.planet,
        subType: type,
        earthMasses: 120,
      );
      final gas = planet('Gas giant with ammonia based life');
      expect(
        estimateScanValue(gas),
        estimateScanValue(planet('Class I gas giant')),
      );
      expect(
        estimateMappingValue(gas)!,
        lessThan(estimateMappingValue(planet('Ammonia world'))!),
      );
    });

    test('system values narrow on identification and count completed work', () {
      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}))
        ..apply(
          ev('FSSDiscoveryScan', {'BodyCount': 1, 'SystemAddress': _address}),
        )
        ..apply(oxygenWorld());
      final body = t.survey.bodies.single;
      final cartographics = body.scanValue! + body.mapValue!;
      SurveyPayout estimate() => SurveyPayout.estimate(t.survey);
      expect(estimate().scanned, body.scanValue);
      expect(estimate().potential, (low: cartographics, high: cartographics));

      t.apply(signals(2, 2));
      final both = cartographics + 7774700 + 19010800;
      expect(estimate().potential, (low: both, high: both));

      t.apply(signals(2, 1));
      expect(estimate().potential, (
        low: cartographics + 7774700,
        high: cartographics + 19010800,
      ));
      t.apply({...organic(2, 'Stratum', 'Log'), 'Species': _tectonicas});
      final identified = cartographics + 19010800;
      expect(estimate().potential, (low: identified, high: identified));
      expect(estimate().scanned, body.scanValue);

      t.apply({...organic(2, 'Stratum', 'Analyse'), 'Species': _tectonicas});
      expect(estimate().scanned, body.scanValue! + 19010800);
      t.apply(
        ev('SAAScanComplete', {
          'BodyID': 2,
          'SystemAddress': _address,
          'ProbesUsed': 5,
          'EfficiencyTarget': 4,
        }),
      );
      final mappedValue = estimateMappingValue(
        SystemBody.fromScan(oxygenWorld())!,
        efficient: false,
        firstMapped: true,
      )!;
      final achieved = body.scanValue! + mappedValue + 19010800;
      expect(estimate().scanned, achieved);
      expect(estimate().potential, (low: achieved, high: achieved));
      t.apply({...oxygenWorld(), 'WasMapped': true});
      expect(estimate().scanned, achieved);
      expect(
        SurveyPayout.estimate(
          SystemSurvey.tryFromJson(t.survey.toJson()),
        ).scanned,
        achieved,
      );
    });

    test(
      'EDSM bodies contribute to potential once, with unpriced signals marked partial',
      () {
        final t = SurveyTracker()
          ..apply(
            ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}),
          )
          ..apply(
            ev('FSSDiscoveryScan', {'BodyCount': 2, 'SystemAddress': _address}),
          )
          ..apply(oxygenWorld())
          ..apply(signals(2, 3));
        const remote = SystemBody(
          id: 1,
          name: _sys,
          kind: BodyKind.star,
          solarMasses: 1,
          knownToEdsm: true,
        );
        final estimate = SurveyPayout.estimate(
          t.survey,
          SystemMap(
            name: _sys,
            bodies: [remote, SystemBody.fromScan(oxygenWorld())!],
          ),
        );
        final progress = t.survey.bodies.single;
        final potential =
            progress.scanValue! +
            progress.mapValue! +
            estimateScanValue(remote)! +
            7774700 +
            19010800;
        expect(estimate.scanned, progress.scanValue);
        expect(estimate.potential, (low: potential, high: potential));
        expect(estimate.partial, isTrue);
      },
    );

    test('EDSM previews complement early signals without inventing a scan', () {
      final tracker = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      final planet = SystemBody.fromEdsm({
        'name': '$_sys 2',
        'bodyId': 2,
        'type': 'Planet',
        'subType': 'High metal content world',
        'atmosphereType': 'Thin Oxygen',
        'isLandable': true,
        'gravity': 0.3,
        'surfaceTemperature': 180,
        'earthMasses': 1,
      })!;
      final map = SystemMap(
        name: _sys,
        address: _address,
        bodies: [
          planet,
          SystemBody.fromEdsm({
            'name': '$_sys 3',
            'type': 'Planet',
            'subType': 'Water world',
            'earthMasses': 1,
          })!,
        ],
      );
      SystemSurvey preview() => tracker.survey.withEdsmTargets(map);
      expect(preview().mapTargets.single.name, '$_sys 3');
      expect(preview().bioTargets, isEmpty);
      expect(tracker.survey.bodies, isEmpty);
      tracker.apply(signals(2, 1));
      final enriched = preview();
      expect(
        enriched.bioTargets.single.predictedSpecies,
        contains('Stratum Tectonicas'),
      );
      expect(enriched.mapTargets, hasLength(2));
      expect(enriched.scanned, 0);
      expect(tracker.survey.bioTargets.single.predictedSpecies, isEmpty);
      final value = SurveyPayout.estimate(enriched, map);
      expect(value.scanned, 0);
      expect(value.bioByBody[2]?.high, 19010800);
      tracker.apply(scan(2, '$_sys 2', planet: 'Icy body'));
      expect(preview().bioTargets.single.subType, 'Icy body');
      expect(preview().bioTargets.single.predictedSpecies, isEmpty);
      tracker.apply(scan(3, '$_sys 3', planet: 'Water world'));
      expect(preview().mapTargets, hasLength(2));
      expect(preview().mapTargets.first.id, 3);
      expect(preview().scanned, 2);
    });

    test('Codex can identify a variant before the DSS and genetic sampler', () {
      final t = surveyed()..apply(signals(2, 1));
      SurveyBody body() => t.survey.bioTargets.single;
      expect(t.apply(codex(_tectonicasLime, system: 999)), isFalse);
      expect(
        t.apply(codex(r'$Codex_Ent_Green_Water_Giant_Name;', entry: 1200102)),
        isFalse,
      );
      expect(body().genuses, isEmpty);
      final entry = codex(
        _tectonicasLime,
        name: 'Stratum Tectonicas - Limette',
      );
      expect(t.apply(entry), isTrue);
      expect(t.apply(entry), isFalse);
      expect(body().codexScanned, 1);
      expect(body().analysed, 0);
      t
        ..apply(
          signals(2, 1, [
            {'Genus': _stratum, 'Genus_Localised': 'Stratum'},
          ]),
        )
        ..apply({
          ...organic(2, 'Stratum', 'Sample'),
          'Species': _tectonicas,
          'Species_Localised': 'Stratum Tectonicas',
        });
      final organism = body().genuses.single;
      expect(organism.identifiedName, 'Stratum Tectonicas - Limette');
      expect(organism.codexScanned, isTrue);
      expect(organism.samples, 2);
      t.apply({
        ...organic(2, 'Stratum', 'Analyse'),
        'Variant': _tectonicasLime,
        'WasLogged': false,
      });
      expect(body().bioDone, isTrue);
    });

    test('WasLogged records Codex progress without undoing analysis', () {
      final t = surveyed()
        ..apply(organic(2, 'Bacterial', 'Analyse'))
        ..apply({...organic(2, 'Bacterial', 'Log'), 'WasLogged': true});
      final organism = t.survey.bioTargets.single.genuses.single;
      expect(organism.samples, 3);
      expect(organism.codexScanned, isTrue);
    });

    test('only DSS and sampling on this visit move the active body', () {
      final t = surveyed();
      expect(t.survey.lastSurfaceBodyId, isNull);
      t.apply(ev('SAAScanComplete', {'BodyID': 2}));
      expect(t.survey.lastSurfaceBodyId, 2);
      t
        ..apply(signals(1, 1))
        ..apply(codex(_tectonicasLime, body: 1))
        ..apply(
          ev('SAAScanComplete', {'BodyID': 9, 'BodyName': '$_sys 1 A Ring'}),
        );
      expect(t.survey.lastSurfaceBodyId, 2);
      t.apply(
        signals(1, 1, [
          {'Genus': _stratum},
        ]),
      );
      expect(t.survey.lastSurfaceBodyId, 1);
      final rows = (
        bodies: const <SystemBody>[],
        progress: [signals(1, 1, []), organic(1, 'Stratum', 'Analyse')],
      );
      for (final sample in ['Log', 'Sample', 'Analyse']) {
        t.apply(ev('SAAScanComplete', {'BodyID': 1}));
        t.apply(organic(2, 'Bacterial', sample));
        t.restore(_sys, _address, rows);
        final client = SystemSurvey.tryFromJson(t.survey.toJson());
        expect(client.lastSurfaceBodyId, 2);
        expect(
          client.withEdsmTargets(const SystemMap(name: _sys)).lastSurfaceBodyId,
          2,
        );
      }
      t.apply(
        ev('FSDJump', {'StarSystem': 'Sol', 'SystemAddress': 10477373803}),
      );
      expect(t.survey.lastSurfaceBodyId, isNull);
      t.restore(_sys, _address, rows);
      expect(t.survey.lastSurfaceBodyId, isNull);
    });

    test('other systems are left out; a jump starts a new survey', () {
      final t = surveyed();
      expect(
        t.apply(ev('SAAScanComplete', {'BodyID': 1, 'SystemAddress': 999})),
        isFalse,
      );
      // The game tells where one is after a restart: same system, kept.
      expect(
        t.apply(
          ev('Location', {'StarSystem': _sys, 'SystemAddress': _address}),
        ),
        isFalse,
      );
      t.apply(
        ev('FSDJump', {'StarSystem': 'Sol', 'SystemAddress': 10477373803}),
      );
      expect(t.survey.system, 'Sol');
      expect(t.survey.bodies, isEmpty);
      expect(t.survey.step, SurveyStep.honk);
    });

    test('the survey survives the way to the clients', () {
      final survey =
          (surveyed()
                ..apply(oxygenWorld())
                ..apply(codex(_tectonicasLime)))
              .survey;
      expect(
        SystemSurvey.tryFromJson(survey.toJson()).toJson(),
        survey.toJson(),
      );
      final storage = SessionStorage();
      StateSections.instance.applyAll(
        GameStateMessage.tryDecode(
          GameStateMessage(
            loading: false,
            running: true,
            status: Status.fromServer(
              online: true,
              flags: 0,
              flags2: 0,
              guiFocus: 0,
            ),
            journal: const {},
            sections: {'survey': survey.toJson()},
          ).encode(),
        )!.sections,
      );
      expect(storage.survey.scanned, 4);
      final bio = storage.survey.bioTargets.single;
      expect(bio.genuses.single.codexScanned, isTrue);
      expect(bio.genuses.single.species?.value, 19010800);
      expect(bio.possibleSpecies.single.name, 'Bacterium Volu');
      StateSections.instance.applyAll(null);
      expect(storage.survey.isEmpty, isTrue);
    });
  });

  group('page', () {
    setUpAll(PlayerJournal.new);

    final vertical = find.byWidgetPredicate(
      (final widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );

    Future<void> show(
      final WidgetTester tester,
      final SystemSurvey s, {
      final Size size = const Size(360, 640),
      final SystemMap? map,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SurveyView(survey: s, systemMap: map),
          ),
        ),
      );
      // The honk pulse repeats: no pumpAndSettle.
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }

    testWidgets('before the honk', (tester) async {
      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      await show(tester, t.survey);
      expect(find.byKey(const ValueKey('survey-honk')), findsOneWidget);
      expect(find.text('Honk!'), findsOneWidget);
      expect(find.byIcon(Icons.campaign), findsOneWidget);
    });

    testWidgets(
      'EDSM previews targets and sights without replacing the honk prompt',
      (tester) async {
        const arrived = SystemSurvey(system: _sys, address: _address);
        final planet = SystemBody.fromEdsm({
          'name': '$_sys 1',
          'bodyId': 1,
          'type': 'Planet',
          'subType': 'Water world',
          'earthMasses': 1.3,
          'distanceToArrival': 123,
          'rotationalPeriod': 0.1,
        })!;
        final map = SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.ok,
          bodyCount: 18,
          bodies: [
            planet,
            for (var i = 2; i <= 18; i++)
              SystemBody(
                id: i,
                name: '$_sys $i',
                kind: BodyKind.planet,
                subType: 'Rocky body',
                terraformState: i == 2 ? 'Candidate for terraforming' : null,
                knownToEdsm: true,
              ),
          ],
        );
        final preview = arrived.withEdsmTargets(map);
        expect(preview.mapTargets.map((b) => b.id), [1, 2]);
        expect(preview.mapTargets.first.wasMapped, isNull);
        expect(preview.mapTargets.last.terraformable, isTrue);
        expect(
          SurveyPayout.estimate(preview, map).potential,
          SurveyPayout.estimate(arrived, map).potential,
        );
        await show(tester, arrived, map: map, size: const Size(1024, 940));
        expect(find.byKey(const ValueKey('survey-count')), findsNothing);
        expect(find.byIcon(Icons.campaign), findsOneWidget);
        expect(find.text('Honk!'), findsOneWidget);
        expect(
          find.text('EDSM body list complete (18 loaded)'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('survey-curiosities')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('survey-map-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('survey-map-2')), findsOneWidget);
        expect(find.textContaining('123 ls  ·  EDSM'), findsOneWidget);
        expect(find.text('First to map'), findsNothing);
        expect(find.byKey(const ValueKey('survey-bio')), findsNothing);
        expect(find.text('All bodies found'), findsNothing);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('survey-scanned-value')))
              .data,
          '≈ ${formatCredits(0)}',
        );

        // The player's discovery scan corrects the community count.
        await show(
          tester,
          const SystemSurvey(
            system: _sys,
            address: _address,
            honked: true,
            bodyCount: 19,
          ),
          map: map,
        );
        expect(find.text('0/19'), findsOneWidget);
        expect(
          find.text('EDSM only lists 18 of 19 bodies for this system.'),
          findsOneWidget,
        );

        await show(
          tester,
          const SystemSurvey(system: _sys, address: 999),
          map: map,
        );
        expect(find.byIcon(Icons.campaign), findsOneWidget);
        expect(find.byKey(const ValueKey('survey-map')), findsNothing);
        expect(find.byKey(const ValueKey('survey-curiosities')), findsNothing);
      },
    );

    testWidgets('a complete honk shows all bodies found without new scans', (
      tester,
    ) async {
      final arrival = ev('FSDJump', {
        'StarSystem': _sys,
        'SystemAddress': _address,
      });
      Map<String, dynamic> honk(final double progress) => ev(
        'FSSDiscoveryScan',
        {'SystemAddress': _address, 'BodyCount': 10, 'Progress': progress},
      );
      final tracker = SurveyTracker()..apply(arrival);

      tracker.apply(honk(0.99));
      await show(tester, tracker.survey);
      expect(find.text('All bodies found'), findsNothing);
      tracker.apply(
        ev('FSSAllBodiesFound', {'SystemAddress': _address, 'Count': 10}),
      );
      await show(tester, tracker.survey);
      expect(find.text('10/10'), findsOneWidget);
      expect(find.text('All bodies found'), findsOneWidget);

      tracker
        ..clear()
        ..apply(arrival)
        ..apply(honk(1));
      expect(tracker.survey.bodies, isEmpty);
      await show(tester, tracker.survey);
      expect(find.text('10/10'), findsOneWidget);
      expect(find.text('All bodies found'), findsOneWidget);
      expect(find.byKey(const ValueKey('survey-done')), findsNothing);
    });

    testWidgets(
      'curiosities follow scans, open both bodies and clear on jump',
      (tester) async {
        const survey = SystemSurvey(
          system: _sys,
          address: _address,
          honked: true,
        );
        final moon = SystemBody.fromScan({
          ...scan(2, '$_sys 1 a', planet: 'Rocky body'),
          'Parents': [
            {'Planet': 1},
          ],
          'Radius': 500000,
          'SemiMajorAxis': 7000000,
          'Eccentricity': 0,
          'OrbitalPeriod': 86.4,
        })!;
        final host = SystemBody.fromEdsm({
          'bodyId': 1,
          'name': '$_sys 1',
          'type': 'Planet',
          'radius': 6000,
        })!;
        final partial = SystemMap(
          name: _sys,
          address: _address,
          bodies: [host],
        );
        final full = SystemMap.tryFromJson(
          SystemMap(
            name: _sys,
            address: _address,
            bodies: [host, moon],
          ).toJson(),
        );
        final panel = find.byKey(const ValueKey('survey-curiosities'));
        await show(tester, survey, map: partial);
        expect(panel, findsNothing);
        await show(tester, survey, map: full);
        expect(
          tester.getTopLeft(panel).dy,
          greaterThanOrEqualTo(
            tester
                .getBottomLeft(find.byKey(const ValueKey('survey-bodies')))
                .dy,
          ),
        );
        expect(
          find.textContaining('≈ 500 km between surfaces', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Fast orbit · 1 min 26 s', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text('EDSM')),
          findsOneWidget,
        );
        for (final name in ['1', '1 a']) {
          await tester.tap(
            find.descendant(of: panel, matching: find.text(name)).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('$_sys $name'), findsOneWidget);
          await tester.tap(find.byIcon(Icons.close));
          await tester.pumpAndSettle();
        }
        await show(
          tester,
          const SystemSurvey(system: _sys, address: _address + 1),
          map: full,
        );
        expect(panel, findsNothing);
      },
    );

    testWidgets('body scans keep updating the ring while Bodies is collapsed', (
      tester,
    ) async {
      final survey = SystemSurvey(
        system: _sys,
        address: _address,
        honked: true,
        bodyCount: 27,
        bodies: [
          for (var id = 1; id <= 12; id++)
            SurveyBody(id: id, name: '$_sys $id', scanned: true),
        ],
      );
      final panel = find.byKey(const ValueKey('survey-bodies'));
      final diagram = find.byType(SystemOrbits);
      final heading = find.descendant(of: panel, matching: find.text('BODIES'));
      await show(tester, survey);
      expect(find.text('12/27'), findsOneWidget);
      expect(diagram, findsOneWidget);
      final expandedHeight = tester.getSize(panel).height;

      await tester.tap(heading);
      await tester.pumpAndSettle();
      expect(diagram, findsNothing);
      expect(tester.getSize(panel).height, lessThan(expandedHeight));

      const newScan = SystemBody(
        id: 13,
        name: '$_sys 13',
        kind: BodyKind.planet,
        scannedByPlayer: true,
      );
      const edsmOnly = SystemBody(
        id: 14,
        name: '$_sys 14',
        kind: BodyKind.planet,
        knownToEdsm: true,
      );
      const observed = SystemMap(
        name: _sys,
        address: _address,
        bodies: [newScan, edsmOnly],
      );
      await show(tester, survey, map: observed);
      expect(find.text('13/27'), findsOneWidget);
      expect(diagram, findsNothing);

      await tester.tap(heading);
      await tester.pumpAndSettle();
      expect(diagram, findsOneWidget);
      expect(find.text('13/27'), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('orbit-body-planet-1'))),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orbit-body-details')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await mouse.removePointer();
      await tester.pumpAndSettle();

      final orbitScroller = find.descendant(
        of: diagram,
        matching: find.byType(Scrollable),
      );
      await show(tester, survey, map: observed, size: const Size(2000, 640));
      expect(orbitScroller, findsNothing);
      await show(tester, survey, map: observed);
      expect(orbitScroller, findsOneWidget);

      await show(
        tester,
        survey,
        map: const SystemMap(
          name: _sys,
          address: _address,
          bodies: [newScan, edsmOnly],
          allBodiesFound: true,
        ),
      );
      expect(find.text('27/27'), findsOneWidget);
      expect(find.text('All bodies found'), findsOneWidget);
    });

    testWidgets('the EDSM status stays below the current progress prompt', (
      tester,
    ) async {
      final session = SessionStorage();
      addTearDown(() => session.applyServerState(null));
      const arrived = SystemSurvey(system: _sys, address: _address);
      const unknownToEdsm = SystemMap(
        name: _sys,
        address: _address,
        edsm: EdsmStatus.notKnown,
      );
      void publish(final SystemSurvey survey, final SystemMap map) {
        session.applyServerState(
          GameStateMessage(
            loading: false,
            running: true,
            status: Status.fromServer(
              online: true,
              flags: 0,
              flags2: 0,
              guiFocus: 0,
            ),
            journal: const {},
            system: map.toJson(),
            sections: {'survey': survey.toJson()},
          ),
        );
      }

      publish(arrived, const SystemMap(name: _sys, address: _address));
      await tester.pumpWidget(const MaterialApp(home: SurveyPage()));
      final notice = find.byKey(const ValueKey('survey-edsm'));
      expect(notice, findsNothing);
      final unlisted = find.text('This system is not listed in EDSM.');
      final lookupFailed = find.text(
        'Could not check whether EDSM lists this system.',
      );
      publish(
        arrived,
        const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.unavailable,
        ),
      );
      await tester.pump();
      expect(lookupFailed, findsOneWidget);
      expect(unlisted, findsNothing);
      publish(arrived, unknownToEdsm);
      await tester.pump();
      expect(unlisted, findsOneWidget);
      expect(lookupFailed, findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('survey-honk')),
          matching: notice,
        ),
        findsOneWidget,
      );
      final prompt = find.text(
        'Fire the discovery scanner to find out how many bodies the system has.',
      );
      expect(tester.getTopLeft(notice).dx, tester.getTopLeft(prompt).dx);
      expect(
        tester.getTopLeft(notice).dy,
        greaterThan(tester.getBottomLeft(prompt).dy),
      );

      publish(
        const SystemSurvey(system: 'Sol', address: 10477373803),
        unknownToEdsm,
      );
      await tester.pump();
      expect(notice, findsNothing);

      publish(
        const SystemSurvey(
          system: _sys,
          address: _address,
          honked: true,
          allFound: true,
        ),
        unknownToEdsm,
      );
      await tester.pump();
      final count = find.byKey(const ValueKey('survey-count'));
      expect(
        tester.getTopLeft(notice).dx,
        greaterThan(tester.getTopRight(count).dx),
      );
      expect(
        tester.getTopLeft(notice).dy,
        greaterThan(tester.getBottomLeft(find.text('All bodies found')).dy),
      );
      expect(find.byKey(const ValueKey('survey-done')), findsOneWidget);
    });

    testWidgets('EDSM status counts bodies from the service and its cache', (
      tester,
    ) async {
      const arrived = SystemSurvey(system: _sys, address: _address);
      const listed = [
        SystemBody(
          id: 0,
          name: _sys,
          kind: BodyKind.star,
          solarMasses: 1,
          knownToEdsm: true,
        ),
        SystemBody(
          id: 1,
          name: '$_sys A Belt Cluster 1',
          kind: BodyKind.planet,
          knownToEdsm: true,
        ),
      ];
      const missing = SystemBody(
        id: 2,
        name: '$_sys 2',
        kind: BodyKind.planet,
        subType: 'Icy body',
        scannedByPlayer: true,
      );
      await show(
        tester,
        arrived,
        map: const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.ok,
          bodyCount: 21,
          bodies: [missing],
        ),
      );
      expect(
        find.text('EDSM has no body scans for this system yet.'),
        findsOneWidget,
      );
      expect(find.textContaining('EDSM only lists'), findsNothing);
      expect(find.text('This system is not listed in EDSM.'), findsNothing);
      await show(
        tester,
        arrived,
        map: const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.ok,
          bodyCount: 3,
          bodies: [...listed, missing],
        ),
      );
      final partial = find.text(
        'EDSM only lists 1 of 3 bodies for this system.',
      );
      final honk = find.byIcon(Icons.campaign);
      expect(honk, findsOneWidget);
      final pulse = find.descendant(
        of: find.byKey(const ValueKey('survey-honk')),
        matching: find.byType(CustomPaint),
      );
      expect(
        tester.getTopLeft(partial).dx,
        greaterThan(tester.getTopRight(pulse).dx),
      );
      await show(
        tester,
        arrived,
        map: const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.ok,
          bodies: [...listed, missing],
        ),
      );
      expect(find.text('EDSM body data incomplete (1 loaded)'), findsOneWidget);
      expect(honk, findsOneWidget);
      await show(
        tester,
        arrived,
        map: const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.ok,
          bodyCount: 1,
          bodies: listed,
        ),
      );
      expect(find.text('EDSM body list complete (1 loaded)'), findsOneWidget);
      expect(honk, findsOneWidget);
      await show(
        tester,
        arrived,
        map: const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.ok,
          bodies: listed,
        ),
      );
      expect(honk, findsOneWidget);
      expect(find.text('EDSM bodies loaded: 1'), findsOneWidget);
      await show(
        tester,
        arrived,
        map: const SystemMap(
          name: _sys,
          address: _address,
          edsm: EdsmStatus.stale,
          bodyCount: 3,
          bodies: listed,
        ),
      );
      expect(find.text('EDSM bodies loaded from cache: 1'), findsOneWidget);
    });

    testWidgets(
      'values sit beside the progress ring and update as samples are analysed',
      (tester) async {
        final t = surveyed()
          ..apply(oxygenWorld())
          ..apply(signals(2, 1));
        final potential = find.byKey(const ValueKey('survey-potential-value'));
        final scanned = find.byKey(const ValueKey('survey-scanned-value'));
        final count = find.byKey(const ValueKey('survey-count'));
        await show(tester, t.survey, size: const Size(920, 660));
        expect(tester.widget<Text>(potential).data, contains(' – '));
        expect(
          tester.widget<Text>(potential).style!.fontSize,
          tester.widget<Text>(count).style!.fontSize,
        );
        expect(
          tester.getTopRight(potential).dx,
          tester.getTopRight(scanned).dx,
        );
        expect(
          tester.getTopLeft(potential).dx,
          greaterThan(tester.getTopRight(count).dx),
        );

        final before = SurveyPayout.estimate(t.survey).scanned;
        t.apply({...organic(2, 'Stratum', 'Analyse'), 'Species': _tectonicas});
        await show(tester, t.survey);
        expect(tester.widget<Text>(potential).data, isNot(contains(' – ')));
        expect(
          tester.widget<Text>(scanned).data,
          '≈ ${formatCredits(before + 19010800)}',
        );
      },
    );

    testWidgets('progress, mapping targets and organisms', (tester) async {
      final t = surveyed()
        ..apply(ev('SAAScanComplete', {'BodyID': 2, 'SystemAddress': _address}))
        ..apply({
          ...scan(2, '$_sys 2', planet: 'Icy body', landable: true, ls: 900),
          'WasMapped': true,
        })
        ..apply(
          signals(2, 2, [
            {
              'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
              'Genus_Localised': 'Bacterium',
            },
          ]),
        );
      await show(tester, t.survey);
      expect(find.byKey(const ValueKey('survey-honk')), findsNothing);
      expect(find.text('4/4'), findsOneWidget);
      expect(find.text('All bodies found'), findsOneWidget);
      expect(find.byKey(const ValueKey('survey-map-1')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('survey-map-2')),
          matching: find.text('First to map'),
        ),
        findsOneWidget,
      );
      final progress = find.byKey(const ValueKey('survey-progress'));
      final ring = find.descendant(
        of: progress,
        matching: find.byType(CustomPaint),
      );
      final count = find.byKey(const ValueKey('survey-count'));
      expect(
        tester.getCenter(count),
        offsetMoreOrLessEquals(tester.getCenter(ring)),
      );
      expect(
        find.descendant(of: progress, matching: find.text('bodies')),
        findsNothing,
      );
      final map = find.byKey(const ValueKey('survey-map'));
      final bio = find.byKey(const ValueKey('survey-bio'));
      expect(tester.getTopLeft(bio).dy, greaterThan(tester.getTopLeft(map).dy));
      await tester.scrollUntilVisible(
        find.byKey(
          const ValueKey(r'survey-genus-2-$Codex_Ent_Bacterial_Genus_Name;'),
        ),
        200,
        scrollable: vertical,
      );
      expect(find.text('0 of 2 analysed'), findsOneWidget);
      expect(find.text('0 of 2 logged in Codex'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'wide layout puts bodies before the targets and estimates last',
      (tester) async {
        final t = surveyed()..apply(oxygenWorld());
        await show(tester, t.survey, size: const Size(920, 960));
        expect(find.text(_sys.toUpperCase()), findsNothing);
        final bodies = find.byKey(const ValueKey('survey-bodies'));
        final map = find.byKey(const ValueKey('survey-map'));
        final bio = find.byKey(const ValueKey('survey-bio'));
        expect(find.byKey(const ValueKey('survey-step-bio')), findsNothing);
        expect(
          tester.getTopLeft(map).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(bodies).dy),
        );
        expect(tester.getTopLeft(bio).dy, tester.getTopLeft(map).dy);
        expect(
          tester.getTopLeft(bio).dx,
          greaterThan(tester.getTopRight(map).dx),
        );
        final estimates = find.byKey(const ValueKey('survey-estimates'));
        expect(
          tester.getTopLeft(estimates).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(bio).dy),
        );
        expect(
          tester.getTopLeft(estimates).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(map).dy),
        );
        final text = tester.widget<Text>(estimates).data;
        expect(text, contains('Mapping values are estimated'));
        expect(text, contains('Canonn provides base payouts'));
        expect(
          tester.getTopLeft(estimates).dy,
          greaterThan(tester.getBottomLeft(bodies).dy),
        );
        expect(find.text('Arrival star'), findsOneWidget);
      },
    );

    testWidgets(
      'targets sort by completion and maximum value and slide into their new order',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const first = SurveyBody(
          id: 1,
          name: '$_sys 1',
          scanned: true,
          scanValue: 400,
          mapValue: 700,
          distanceLs: 900,
          bio: 1,
          predictedSpecies: ['Bacterium Volu'],
        );
        const second = SurveyBody(
          id: 2,
          name: '$_sys 2',
          scanned: true,
          scanValue: 400,
          mapValue: 200,
          distanceLs: 30,
          bio: 1,
          predictedSpecies: ['Bacterium Aurasus', 'Bacterium Informem'],
        );
        const complete = SurveyBody(
          id: 3,
          name: '$_sys 3',
          scanned: true,
          mapped: true,
          scanValue: 250,
          mapValue: 2000,
          bio: 1,
          genuses: [
            SurveyGenus(
              id: _stratum,
              name: 'Stratum',
              symbol: _tectonicas,
              samples: 3,
              codexScanned: true,
            ),
          ],
        );

        Future<void> render(final SurveyBody updated, {int? latest}) =>
            tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: SurveyView(
                    survey: SystemSurvey(
                      system: _sys,
                      honked: true,
                      bodyCount: 3,
                      lastSurfaceBodyId: latest,
                      bodies: [second, complete, updated],
                    ),
                  ),
                ),
              ),
            );
        double y(final String panel, final int id) =>
            tester.getTopLeft(find.byKey(ValueKey('survey-$panel-$id'))).dy;

        await render(first);
        final beforeMapping = y('map', 1);
        final beforeBio = y('bio', 1);
        expect(beforeMapping, lessThan(y('map', 2)));
        expect(y('map', 2), lessThan(y('map', 3)));
        expect(y('bio', 2), lessThan(beforeBio));
        expect(beforeBio, lessThan(y('bio', 3)));

        await render(
          first.copyWith(
            mapped: true,
            genuses: const [
              SurveyGenus(
                id: r'$Codex_Ent_Bacterial_Genus_Name;',
                name: 'Bacterium',
                symbol: r'$Codex_Ent_Bacterial_09_Technetium_Name;',
                samples: 3,
                codexScanned: true,
              ),
            ],
          ),
        );
        expect(y('map', 1), closeTo(beforeMapping, 0.001));
        expect(y('bio', 1), closeTo(beforeBio, 0.001));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final duringMapping = y('map', 1);
        final duringBio = y('bio', 1);
        expect(duringMapping, greaterThan(beforeMapping));
        expect(duringBio, greaterThan(beforeBio));
        await tester.pumpAndSettle();
        expect(y('map', 1), greaterThan(duringMapping));
        expect(y('bio', 1), greaterThan(duringBio));
        for (final panel in ['map', 'bio']) {
          expect(y(panel, 2), lessThan(y(panel, 3)));
          expect(y(panel, 3), lessThan(y(panel, 1)));
        }

        // Even a just-completed planet stays on top of the bio list alone.
        await render(first, latest: 3);
        await tester.pumpAndSettle();
        expect(y('bio', 3), lessThan(y('bio', 2)));
        expect(y('bio', 2), lessThan(y('bio', 1)));
        expect(y('map', 3), greaterThan(y('map', 2)));
      },
    );

    testWidgets(
      'the combined credits remain visible without biological signals',
      (tester) async {
        await show(
          tester,
          const SystemSurvey(
            system: _sys,
            honked: true,
            bodies: [SurveyBody(id: 1, name: '$_sys 1', scanned: true)],
          ),
        );
        expect(find.byKey(const ValueKey('survey-bio')), findsNothing);
        final footer = find.byKey(const ValueKey('survey-estimates'));
        final text = tester.widget<Text>(footer).data;
        expect(text, contains('community formula'));
        expect(text, contains('Deep Space Network'));
        expect(text, contains('Canonn'));
        expect(
          tester.getTopLeft(footer).dy,
          greaterThan(
            tester
                .getBottomLeft(find.byKey(const ValueKey('survey-bodies')))
                .dy,
          ),
        );
      },
    );

    testWidgets(
      'the orbital tree keeps axes aligned and scrolls with a mouse',
      (tester) async {
        const survey = SystemSurvey(
          system: _sys,
          address: _address,
          honked: true,
          bodyCount: 30,
          bodies: [
            SurveyBody(
              id: 101,
              name: '$_sys A 1',
              mapped: true,
              wasMapped: false,
              bio: 2,
            ),
          ],
        );
        final map = SystemMap(
          name: _sys,
          address: _address,
          bodies: [
            for (var n = 26; n > 0; n--)
              SystemBody(
                id: 100 + n,
                name: '$_sys A $n',
                kind: BodyKind.planet,
                radiusKm: n == 1 ? 1700 : 68000,
                parents: [
                  if (n <= 2) const BodyParent('Null', 90),
                  const BodyParent('Star', 1),
                  const BodyParent('Null', 0),
                ],
              ),
            const SystemBody(
              id: 1,
              name: '$_sys A',
              kind: BodyKind.star,
              parents: [BodyParent('Null', 0)],
            ),
            const SystemBody(
              id: 2,
              name: '$_sys B',
              kind: BodyKind.star,
              parents: [BodyParent('Null', 0)],
            ),
            const SystemBody(
              id: 50,
              name: '$_sys A 1 a',
              kind: BodyKind.planet,
              parents: [BodyParent('Planet', 101), BodyParent('Star', 1)],
            ),
            const SystemBody(
              id: 51,
              name: '$_sys A 1 a a',
              kind: BodyKind.planet,
              parents: [BodyParent('Planet', 50), BodyParent('Planet', 101)],
            ),
          ],
        );
        await show(tester, survey, size: const Size(920, 640), map: map);
        Finder body(final String kind, final int id) =>
            find.byKey(ValueKey('orbit-body-$kind-$id'));
        Finder glyph(final String kind, final int id) => find.descendant(
          of: body(kind, id),
          matching: find.byType(BodyGlyph),
        );
        Offset axis(final String kind, final int id) =>
            tester.getCenter(glyph(kind, id));
        final bar = find.byWidgetPredicate(
          (widget) =>
              widget is Scrollbar &&
              widget.scrollbarOrientation == ScrollbarOrientation.bottom,
        );
        final scrollbar = tester.widget<Scrollbar>(bar);
        final scroll = scrollbar.controller!;
        expect(scrollbar.scrollbarOrientation, ScrollbarOrientation.bottom);
        expect(scroll.position.maxScrollExtent, greaterThan(400));
        expect(body('barycentre', 0), findsNothing);
        expect(body('barycentre', 90), findsNothing);
        expect(axis('star', 1).dx, axis('star', 2).dx);
        expect(axis('star', 2).dy, greaterThan(axis('star', 1).dy));
        expect(axis('planet', 101).dx, greaterThan(axis('star', 1).dx));
        expect(axis('planet', 101).dy, closeTo(axis('planet', 102).dy, 0.001));
        expect(tester.getSize(glyph('star', 1)).width, 78);
        expect(tester.getSize(glyph('planet', 50)).width, 33);
        expect(
          tester.getSize(glyph('planet', 102)).width,
          greaterThan(tester.getSize(glyph('planet', 101)).width),
        );
        expect(axis('planet', 102).dx, lessThan(axis('planet', 110).dx));
        expect(axis('planet', 50).dx, axis('planet', 101).dx);
        expect(axis('planet', 50).dy, greaterThan(axis('planet', 101).dy));
        expect(axis('planet', 51).dx, greaterThan(axis('planet', 50).dx));
        expect(axis('planet', 51).dy, closeTo(axis('planet', 50).dy, 0.001));

        final target = body('planet', 101);
        expect(
          find.descendant(of: target, matching: find.byType(Icon)),
          findsNothing,
        );
        final label = find.descendant(of: target, matching: find.text('A 1'));
        expect(tester.widget<Text>(label).style!.color, EdnaTheme.ok);
        final dimmed = find.descendant(
          of: body('planet', 102),
          matching: find.byType(ColorFiltered),
        );
        expect(dimmed, findsOneWidget);
        expect(
          find.descendant(of: dimmed, matching: find.text('A 2')),
          findsOneWidget,
        );
        final radius = BodyGlyph.discRadius(
          BodyKind.planet,
          tester.getSize(glyph('planet', 101)).width,
        );
        expect(
          tester.getTopLeft(label).dy - axis('planet', 101).dy - radius,
          closeTo(6, 0.1),
        );
        await tester.tap(target);
        await tester.pumpAndSettle();
        final details = find.byKey(const ValueKey('orbit-body-details'));
        expect(
          find.descendant(
            of: details,
            matching: find.text('Mapped · First to map'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: details,
            matching: find.text('0 of 2 logged in Codex'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        final start = tester.getTopLeft(bar) + const Offset(450, 30);
        Future<void> wheel(final Offset delta) async {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              kind: PointerDeviceKind.mouse,
              position: start,
              scrollDelta: delta,
            ),
          );
          await tester.pumpAndSettle();
        }

        await wheel(const Offset(0, 200));
        expect(scroll.offset, 0);
        await wheel(const Offset(120, 0));
        expect(scroll.offset, 120);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await wheel(const Offset(0, 120));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expect(scroll.offset, 240);
        for (var drag = 0; drag < 8; drag++) {
          await tester.dragFrom(
            start,
            const Offset(-380, 0),
            kind: PointerDeviceKind.mouse,
          );
          await tester.pumpAndSettle();
        }
        expect(scroll.offset, scroll.position.maxScrollExtent);
        expect(axis('planet', 126).dx, lessThan(tester.getTopRight(bar).dx));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('only the stellar branch starts at a cross', (tester) async {
      const survey = SystemSurvey(
        system: _sys,
        address: _address,
        honked: true,
      );
      final map = SystemMap(
        name: _sys,
        address: _address,
        bodies: [
          const SystemBody(
            id: 1,
            name: '$_sys A',
            kind: BodyKind.star,
            parents: [BodyParent('Null', 0)],
          ),
          const SystemBody(
            id: 2,
            name: '$_sys B',
            kind: BodyKind.star,
            parents: [BodyParent('Null', 0)],
          ),
          for (var n = 1; n <= 22; n++)
            SystemBody(
              id: 100 + n,
              name: '$_sys A $n',
              kind: BodyKind.planet,
              parents: const [BodyParent('Star', 1), BodyParent('Null', 0)],
            ),
          const SystemBody(
            id: 10,
            name: '$_sys AB 1',
            kind: BodyKind.planet,
            parents: [BodyParent('Null', 20), BodyParent('Null', 0)],
          ),
          const SystemBody(
            id: 11,
            name: '$_sys AB 2',
            kind: BodyKind.planet,
            parents: [BodyParent('Null', 20), BodyParent('Null', 0)],
          ),
          const SystemBody(
            id: 12,
            name: '$_sys AB 1 a',
            kind: BodyKind.planet,
            parents: [BodyParent('Null', 20), BodyParent('Null', 0)],
          ),
        ],
      );
      await show(tester, survey, size: const Size(920, 640), map: map);
      Finder body(final String kind, final int id) =>
          find.byKey(ValueKey('orbit-body-$kind-$id'));
      Offset axis(final String kind, final int id) => tester.getCenter(
        find.descendant(of: body(kind, id), matching: find.byType(BodyGlyph)),
      );
      final diagram = find.descendant(
        of: find.byType(SystemOrbits),
        matching: find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.child is Stack,
        ),
      );
      final origin = tester.getTopLeft(diagram);
      final canvas = TestRecordingCanvas();
      tester
          .widget<CustomPaint>(diagram)
          .painter!
          .paint(canvas, tester.getSize(diagram));
      final lines = [
        for (final record in canvas.invocations)
          if (record.invocation.memberName == #drawPath)
            for (final metric
                in (record.invocation.positionalArguments.first as Path)
                    .computeMetrics())
              (
                origin + metric.getTangentForOffset(0)!.position,
                origin + metric.getTangentForOffset(metric.length)!.position,
              ),
      ];
      final stellarJunction = lines
          .singleWhere(
            (line) =>
                (line.$1.dx - axis('star', 1).dx).abs() < 0.001 &&
                (line.$1.dy - axis('planet', 10).dy).abs() < 0.001 &&
                line.$2.dx > axis('star', 1).dx,
          )
          .$1;
      final diagonals = lines.where((line) {
        final delta = line.$2 - line.$1;
        return (delta.dx.abs() - delta.dy.abs()).abs() < 0.001;
      });
      expect(diagonals, hasLength(2));
      for (final (start, end) in diagonals) {
        expect(
          (start + end) / 2,
          offsetMoreOrLessEquals(stellarJunction, epsilon: 0.001),
        );
      }
      final planetaryJunction = lines
          .singleWhere(
            (line) => (line.$2 - axis('planet', 12)).distance < 0.001,
          )
          .$1;
      expect(stellarJunction.dy, greaterThan(axis('star', 1).dy));
      expect(stellarJunction.dy, lessThan(axis('star', 2).dy));
      expect(axis('star', 1).dx, axis('star', 2).dx);
      expect(axis('planet', 10).dy, closeTo(stellarJunction.dy, 0.001));
      expect(axis('planet', 10).dy, closeTo(axis('planet', 11).dy, 0.001));
      expect(planetaryJunction.dx, greaterThan(axis('planet', 10).dx));
      expect(planetaryJunction.dx, lessThan(axis('planet', 11).dx));
      expect(axis('planet', 12).dx, closeTo(planetaryJunction.dx, 0.001));
      expect(axis('planet', 12).dy, greaterThan(axis('planet', 10).dy));
      final bar = find.byType(Scrollbar);
      final scroll = tester.widget<Scrollbar>(bar).controller!;
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(axis('planet', 122).dx, lessThan(tester.getTopRight(bar).dx));
      expect(
        find.byWidgetPredicate(
          (widget) => widget is BodyGlyph && widget.kind == BodyKind.barycentre,
        ),
        findsNothing,
      );
    });

    testWidgets('bio predictions belong to their signal and sort by payout', (
      tester,
    ) async {
      final t = surveyed()..apply(oxygenWorld());
      await show(tester, t.survey);
      await tester.scrollUntilVisible(
        find.text('Possible species'),
        160,
        scrollable: vertical,
      );
      final stratumPrediction = find.text('Stratum Tectonicas · 19,010,800 CR');
      final bacteriumPrediction = find.text('Bacterium Volu · 7,774,700 CR');
      expect(
        tester.getTopLeft(stratumPrediction).dy,
        lessThan(tester.getTopLeft(bacteriumPrediction).dy),
      );
      t
        ..apply(
          signals(2, 2, [
            {
              'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
              'Genus_Localised': 'Bacterium',
            },
            {'Genus': _stratum, 'Genus_Localised': 'Stratum'},
          ]),
        )
        ..apply(codex(_tectonicasLime));
      await show(tester, t.survey);
      final stratum = find.text('Stratum Tectonicas - Lime');
      await tester.scrollUntilVisible(stratum, 160, scrollable: vertical);
      final bacterium = find.byKey(
        const ValueKey(r'survey-genus-2-$Codex_Ent_Bacterial_Genus_Name;'),
      );
      expect(
        tester.getTopLeft(stratum).dy,
        lessThan(tester.getTopLeft(bacterium).dy),
      );
      expect(
        find.descendant(of: bacterium, matching: bacteriumPrediction),
        findsOneWidget,
      );
      expect(stratumPrediction, findsNothing);
      expect(find.text('19,010,800 CR'), findsOneWidget);
      expect(find.byTooltip('Codex logged'), findsOneWidget);
      expect(find.byTooltip('0/3 samples'), findsNWidgets(2));
      expect(find.text('1 of 2 logged in Codex'), findsOneWidget);
      expect(find.text('0 of 2 analysed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('samples set signal priority independently of Codex progress', (
      tester,
    ) async {
      final t = surveyed()
        ..apply(oxygenWorld())
        ..apply(
          signals(2, 2, [
            {'Genus': _stratum, 'Genus_Localised': 'Stratum'},
            {
              'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
              'Genus_Localised': 'Bacterium',
            },
          ]),
        )
        ..apply(codex(r'$Codex_Ent_Bacterial_09_Technetium_Name;'));
      final bacterium = find.text('Bacterium Volu - Lime');
      final stratum = find.text('Stratum');
      Future<void> check({required bool bacteriumFirst}) async {
        await show(tester, t.survey);
        await tester.scrollUntilVisible(bacterium, 160, scrollable: vertical);
        expect(
          tester.getTopLeft(bacterium).dy < tester.getTopLeft(stratum).dy,
          bacteriumFirst,
        );
      }

      await check(bacteriumFirst: false); // Codex only, sort by value.
      t.apply(organic(2, 'Bacterial', 'Log'));
      await check(bacteriumFirst: true);
      t.apply(organic(2, 'Bacterial', 'Sample'));
      await check(bacteriumFirst: true);
      t.apply(organic(2, 'Stratum', 'Log'));
      await check(
        bacteriumFirst: false,
      ); // Both in progress, higher value first.
      t.apply(organic(2, 'Stratum', 'Analyse'));
      await check(bacteriumFirst: true); // 3/3, even without the Codex entry.
      t.apply(organic(2, 'Bacterial', 'Analyse'));
      await check(bacteriumFirst: false);
    });

    testWidgets('nothing yet, and German', (tester) async {
      await show(tester, const SystemSurvey());
      expect(find.byKey(const ValueKey('survey-empty')), findsOneWidget);
      TrLocale.language = 'de';
      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      await show(tester, t.survey);
      expect(find.text('Honken!'), findsOneWidget);
      expect(
        find.textContaining('Löse den Entdeckungsscanner aus'),
        findsOneWidget,
      );
    });
  });
}
