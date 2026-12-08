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
      expect(t.survey.bioTargets.single.bioDone, isTrue);
      expect(t.survey.step, SurveyStep.done);
    });

    test('a later Log does not undo an analysed genus', () {
      final t = surveyed();
      t.apply(organic(2, 'Bacterial', 'Analyse'));
      t.apply(organic(2, 'Bacterial', 'Log'));
      expect(
        t.survey.bodies.firstWhere((b) => b.id == 2).genuses.single.samples,
        3,
      );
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
      final survey = surveyed().survey;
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
      StateSections.instance.applyAll(null);
      expect(storage.survey.isEmpty, isTrue);
    });
  });

  group('page', () {
    Future<void> show(final WidgetTester tester, final SystemSurvey s) async {
      tester.view.physicalSize = const Size(360, 640);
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
      await tester.scrollUntilVisible(
        find.byKey(
          const ValueKey(r'survey-genus-2-$Codex_Ent_Bacterial_Genus_Name;'),
        ),
        200,
      );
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
