import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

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
  tearDown(() => TrLocale.language = null);

  group('SurveyTracker', () {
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
    final vertical = find.byWidgetPredicate(
      (final widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );

    Future<void> show(
      final WidgetTester tester,
      final SystemSurvey s, {
      final Size size = const Size(360, 640),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SurveyView(survey: s)),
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
    });

    testWidgets('progress, mapping targets and organisms', (tester) async {
      final t = surveyed()
        ..apply(ev('SAAScanComplete', {'BodyID': 2, 'SystemAddress': _address}))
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
      final bodies = find.byKey(const ValueKey('survey-bodies'));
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
      expect(
        tester.getTopLeft(bodies).dy,
        greaterThan(tester.getTopLeft(progress).dy),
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

    testWidgets('wide layout puts bodies and targets side by side', (
      tester,
    ) async {
      final t = surveyed()..apply(oxygenWorld());
      await show(tester, t.survey, size: const Size(920, 640));
      final bodies = find.byKey(const ValueKey('survey-bodies'));
      final progress = find.byKey(const ValueKey('survey-progress'));
      final hero = find.byKey(const ValueKey('survey-hero'));
      expect(find.descendant(of: hero, matching: bodies), findsOneWidget);
      expect(
        tester.getTopLeft(bodies).dx,
        greaterThan(tester.getTopRight(progress).dx),
      );
      final map = find.byKey(const ValueKey('survey-map'));
      final bio = find.byKey(const ValueKey('survey-bio'));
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
    });

    testWidgets('predictions and progress show the species and base payouts', (
      tester,
    ) async {
      final t = surveyed()..apply(oxygenWorld());
      await show(tester, t.survey);
      await tester.scrollUntilVisible(
        find.text('Possible species'),
        160,
        scrollable: vertical,
      );
      expect(find.text('Stratum Tectonicas · 19,010,800 CR'), findsOneWidget);
      t.apply(codex(_tectonicasLime));
      await show(tester, t.survey);
      await tester.scrollUntilVisible(
        find.text('Stratum Tectonicas - Lime'),
        160,
        scrollable: vertical,
      );
      expect(find.text('19,010,800 CR'), findsOneWidget);
      expect(find.byTooltip('Codex logged'), findsOneWidget);
      expect(find.byTooltip('0/3 samples'), findsOneWidget);
      expect(find.text('1 of 2 logged in Codex'), findsOneWidget);
      expect(find.text('0 of 2 analysed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nothing yet, and German', (tester) async {
      await show(tester, const SystemSurvey());
      expect(find.byKey(const ValueKey('survey-empty')), findsOneWidget);
      TrLocale.language = 'de';
      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      await show(tester, t.survey);
      expect(find.text('Honken!'), findsOneWidget);
      expect(find.text('Kartieren'), findsOneWidget);
    });
  });
}
