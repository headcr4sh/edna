import 'dart:convert';

import 'package:edna/exploration/honk_model.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/app_settings.dart';
import 'package:edna/pilot_activity.dart';
import 'package:edna/status/system_map_page.dart';
import '../mock_preferences.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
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
    // A belt cluster counts towards signals only.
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
  test('what is saved of a visit does not grow with every scan', () {
    SurveyTracker resumed(final SurveyTracker t) =>
        SurveyTracker()..resume(jsonDecode(jsonEncode(t.toJson())));
    final t = SurveyTracker()
      ..apply(
        ev('FSSSignalDiscovered', {
          'SystemAddress': _address,
          'SignalName': 'Alpha',
          'SignalType': 'Outpost',
        }),
      )
      ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}))
      ..apply(oxygenWorld())
      ..apply(signals(2, 1));
    final size = jsonEncode(t.toJson()).length;
    for (var i = 0; i < 200; i++) {
      t.apply(oxygenWorld());
    }
    expect(jsonEncode(t.toJson()), hasLength(size));
    // Signals of the next system come before the jump.
    t.apply(
      ev('FSSSignalDiscovered', {
        'SystemAddress': 99,
        'SignalName': 'Beta',
        'SignalType': 'Outpost',
      }),
    );
    final next = resumed(t);
    expect(next.survey.toJson(), t.survey.toJson());
    for (final tracker in [t, next]) {
      tracker
        ..apply(oxygenWorld())
        ..apply(
          ev('SAAScanComplete', {
            'BodyName': '$_sys 2',
            'BodyID': 2,
            'SystemAddress': _address,
            'ProbesUsed': 9,
            'EfficiencyTarget': 4,
          }),
        );
    }
    expect(next.survey.toJson(), t.survey.toJson());
    expect(next.survey.bodies.single.mapValue, isNotNull);
    for (final tracker in [t, next]) {
      tracker.apply(ev('FSDJump', {'StarSystem': 'Next', 'SystemAddress': 99}));
      expect(tracker.survey.systemSignals.single.id, 'Beta');
    }
    expect(next.toJson(), t.toJson());
  });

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
    expect(find.text('BODY PREDICTION'), findsOneWidget);
    expect(find.textContaining('Estimated chance of at least'), findsNothing);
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

    for (final (key, label) in [
      ('ringedElw', 'Ringed Earth-like world'),
      ('elwMoon', 'Earth-like moon'),
    ]) {
      await show(pending, scores: {...low, key: .00099});
      expect(visible, findsNothing);
      await show(pending, scores: {...low, key: .001});
      expect(find.text(label), findsOneWidget);
      expect(find.text('Earth-like world'), findsNothing);
      expect(find.text('0.1%'), findsOneWidget);
      await show(pending, scores: {...low, key: .003});
      expect(
        tester.widget<Text>(find.text('0.3%')).style?.color,
        EdnaTheme.orange,
      );
      await show(pending, scores: {...low, key: .005});
      expect(tester.widget<Text>(find.text('0.5%')).style?.color, EdnaTheme.ok);
    }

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

  testWidgets('predictions above the toolbar never reframe either map', (
    tester,
  ) async {
    const survey = SystemSurvey(
      system: _sys,
      honked: true,
      bodyCount: 6,
      bodies: [
        SurveyBody(id: 0, name: _sys, star: true, scanned: true),
        SurveyBody(
          id: 1,
          name: '$_sys 1',
          scanned: true,
          subType: 'Water world',
          scanValue: 200,
          mapValue: 800,
        ),
      ],
    );
    final prediction = HonkPrediction.tryFromJson({
      'elw': .05,
      'terraformable': .70,
      'water': .38,
      'ammonia': .08,
      'ringedElw': .005,
      'elwMoon': .003,
    });
    final diagram = find.byType(SystemOrbits);
    final star = find.byKey(const ValueKey('orbit-body-star-0'));
    final row = find.byKey(const ValueKey('survey-body-prediction'));
    final header = find.byKey(const ValueKey('survey-hero'));
    Future<void> show(bool visible) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SurveyView(
            survey: survey,
            bodyPrediction: visible ? prediction : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(row, visible ? findsOneWidget : findsNothing);
      if (visible) {
        expect(
          tester.getTopLeft(row).dy,
          greaterThan(tester.getBottomLeft(header).dy),
        );
        expect(tester.getTopLeft(row).dx, tester.getTopLeft(header).dx);
        expect(
          tester.getBottomLeft(row).dy,
          closeTo(tester.getTopLeft(find.byTooltip('System Map')).dy - 12, 1),
        );
      }
    }

    await show(false);
    final bounds = tester.getRect(header);
    final values = tester.getRect(find.byKey(const ValueKey('survey-values')));
    expect(bounds.left, 12);
    expect(values.right, tester.getSize(diagram).width - 12);
    expect(values.top, bounds.top);
    expect(bounds.right, lessThan(values.left));
    final areas = tester.widget<SystemOrbits>(diagram).dimmedAreas;
    expect(areas, containsAll([bounds, values]));
    final gap = Offset((bounds.right + values.left) / 2, bounds.top + 10);
    expect(areas.any((area) => area.contains(gap)), isFalse);
    final initial = tester.getRect(star);
    final padding = tester.widget<SystemOrbits>(diagram).padding;
    await show(true);
    expect(tester.getRect(star), initial);
    expect(tester.widget<SystemOrbits>(diagram).padding, padding);
    await tester.tap(find.byTooltip('Orrery'));
    await tester.pumpAndSettle();
    OrreryScene scene() =>
        tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (w) => w is CustomPaint && w.painter is OrreryScene,
                  ),
                )
                .painter!
            as OrreryScene;
    final camera = scene().view;
    await show(false);
    expect(scene().view.center, camera.center);
    expect(scene().view.distance, camera.distance);
    expect(tester.widget<SystemOrbits>(diagram).padding, padding);
    expect(find.byIcon(Icons.info_outline), findsNothing);
  });

  testWidgets('predictions align in two unbroken columns in score order', (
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
            'ringedElw': .00123,
            'elwMoon': .00568,
          }),
        ),
      ),
    );
    const pairs = [
      ('Terraformable planet', '75%'),
      ('Water world', '39%'),
      ('Ammonia world', '8.7%'),
      ('Earth-like world', '4.5%'),
      ('Earth-like moon', '0.57%'),
      ('Ringed Earth-like world', '0.12%'),
    ];
    Rect bounds(String text) => tester.getRect(find.text(text));
    final block = find.byKey(const ValueKey('survey-body-prediction'));
    final width = tester.getSize(block).width;
    expect(width, lessThan(400));
    for (final w in [1500.0, 400.0, 280.0]) {
      await tester.binding.setSurfaceSize(Size(w, 900));
      await tester.pump();
      expect(tester.getSize(block).width, closeTo(width.clamp(0, w - 24), .01));
      var previous = bounds('BODY PREDICTION');
      for (final (label, score) in pairs) {
        expect(bounds(label).top, greaterThan(previous.bottom));
        expect(
          bounds(label).left,
          closeTo(bounds('BODY PREDICTION').left, .01),
        );
        expect(bounds(score).center.dy, closeTo(bounds(label).center.dy, 1));
        expect(bounds(score).left, greaterThan(bounds(label).right));
        expect(bounds(score).right, closeTo(bounds(pairs.first.$2).right, .01));
        expect(tester.widget<Text>(find.text(label)).softWrap, isFalse);
        previous = bounds(label);
      }
      expect(tester.takeException(), isNull);
    }
  });

  tearDown(() => TrLocale.language = null);

  group('SurveyTracker', () {
    test(
      'a cached carrier label fills a live callsign only for this visit',
      () async {
        final t = SurveyTracker();
        Map<String, dynamic> signal(String label) => ev('FSSSignalDiscovered', {
          'SystemAddress': _address,
          'SignalName': label,
          'SignalType': 'FleetCarrier',
        });
        final here = ev('Location', {
          'StarSystem': _sys,
          'SystemAddress': _address,
        });
        final next = ev('FSDJump', {'StarSystem': 'Next', 'SystemAddress': 7});
        Future<Map<String, String>> lookup(List<String> ids) async {
          expect(ids, ['RZH-38L']);
          return {'RZH-38L': 'BOTANY BAY RZH-38L'};
        }

        t
          ..apply(signal('RZH-38L'))
          ..apply(here);
        expect(await t.resolveCarrierNames(lookup), isTrue);
        final sent = SystemSurvey.tryFromJson(t.survey.toJson());
        expect(sent.systemSignals.single.carrierLabel, (
          name: 'Botany Bay',
          callsign: 'RZH-38L',
        ));
        expect(t.apply(signal('RZH-38L')), isFalse);
        expect(t.apply(signal('RENAMED RZH-38L')), isTrue);
        expect(t.apply(signal('RZH-38L')), isFalse);
        expect(t.survey.systemSignals.single.carrierLabel.name, 'Renamed');
        expect(t.survey.signalsFound, 1);

        t
          ..apply(next)
          ..apply(here)
          ..apply(signal('RZH-38L'));
        final delayed = t.resolveCarrierNames(lookup);
        t.apply(signal('NEWER RZH-38L'));
        expect(await delayed, isFalse);
        expect(t.survey.systemSignals.single.carrierLabel.name, 'Newer');

        t
          ..apply(next)
          ..apply(here)
          ..apply(signal('RZH-38L'));
        final stale = t.resolveCarrierNames(lookup);
        t.apply(next);
        expect(await stale, isFalse);
        expect(t.survey.systemSignals, isEmpty);
      },
    );

    test('separate sites can have identical discovery events', () {
      final t = SurveyTracker();
      final phenomenon = ev('FSSSignalDiscovered', {
        'SystemAddress': _address,
        'SignalName': r'$Fixed_Event_Life_Cloud;',
        'SignalType': 'Codex',
      });
      final honk = ev('FSSDiscoveryScan', {
        'SystemAddress': _address,
        'BodyCount': 7,
        'NonBodyCount': 5,
      });
      // Morpheus reported three phenomena with the same timestamp and name,
      // a resource extraction site and a nav beacon.
      t
        ..apply(phenomenon)
        ..apply(phenomenon)
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}))
        ..apply(honk);
      expect(t.survey.signalsFound, 2);
      t
        ..apply(phenomenon)
        ..apply({...phenomenon, 'TimeRemaining': 0})
        ..apply({...phenomenon, 'SignalType': 'USS'})
        ..apply(signals(5, 6))
        ..apply(honk);
      expect(t.survey.signalsFound, 3);
      expect(t.survey.systemSignals, hasLength(1));
      expect(t.survey.scanned, 0);
      final beacon = {
        ...phenomenon,
        'SignalName': 'Nav Beacon',
        'SignalType': 'NavBeacon',
      };
      t
        ..apply(beacon)
        ..apply(beacon);
      expect(t.survey.signalsFound, 4);
      t.apply({
        ...phenomenon,
        'SignalName': 'Resource Extraction Site',
        'SignalType': 'ResourceExtraction',
      });
      expect(t.survey.signalsFound, 5);
      expect(t.survey.fssDone, isFalse);
      t.apply({
        ...beacon,
        'SignalName': 'New arrival',
        'SignalType': 'Outpost',
      });
      expect(t.survey.signalsFound, 5);
      t
        ..apply(ev('LoadGame'))
        ..apply(phenomenon);
      expect(t.survey.nonBodyCount, isNull);
      expect(t.survey.signalsFound, 1);
      t.apply(ev('CarrierJump', {'StarSystem': 'Next', 'SystemAddress': 42}));
      expect(t.survey.signalsFound, 0);
      expect(t.survey.systemSignals, isEmpty);
    });

    test('clusters count once across live scans, snapshots and relogging', () {
      final t = surveyed();
      expect(t.survey.signalsFound, 1);
      expect(t.survey.fssDone, isTrue);
      final cluster = scan(10, '$_sys A Belt Cluster 2');
      t
        ..apply({...cluster, 'ScanType': 'NavBeaconDetail'})
        ..apply({...cluster, 'SystemAddress': 30})
        ..apply({...cluster, 'BodyID': 9});
      expect(t.survey.signalsFound, 1);
      t.apply(cluster);
      expect(t.survey.signalsFound, 2);
      t.restore(_sys, _address, (
        reserveLevel: null,
        stations: [],
        bodies: [],
        progress: [
          {...cluster, 'event': 'BodyProgress', 'Scanned': true},
        ],
      ));
      t.apply(ev('LoadGame'));
      expect(t.survey.signalsFound, 2);
      expect(t.survey.scanned, 4);
      t.clear();
      expect(t.survey.signalsFound, 0);
    });

    testWidgets('Explore overlays noteworthy signals for the active system', (
      tester,
    ) async {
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
      tracker.apply(discovered('Jahn Relay', type: 'Installation'));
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
      expect(survey.signalsFound, 7);
      expect(
        survey.systemSignals.map((signal) => signal.kind),
        unorderedEquals([
          SystemSignalKind.fleetCarrier,
          SystemSignalKind.station,
          SystemSignalKind.installation,
          SystemSignalKind.stellarPhenomena,
          SystemSignalKind.guardianBeacon,
        ]),
      );
      await tester.pumpWidget(MaterialApp(home: SurveyView(survey: survey)));
      final box = find.byKey(const ValueKey('survey-system-signals'));
      expect(find.text('INTERESTING SIGNALS'), findsOneWidget);
      final header = find.byKey(const ValueKey('survey-hero'));
      final mapping = find.byKey(const ValueKey('survey-map'));
      expect(
        tester.getTopLeft(box).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(header).dy),
      );
      expect(
        tester.getTopLeft(box).dx,
        greaterThan(tester.getTopRight(mapping).dx),
      );
      expect(tester.getBottomLeft(box).dy, tester.getBottomLeft(mapping).dy);
      expect(find.text('Exploration One ABC-123'), findsOneWidget);
      expect(
        find.descendant(
          of: box,
          matching: find.textContaining('ABC-123', findRichText: true),
        ),
        findsNothing,
      );
      expect(
        find.text('Gagarin Gate · Station', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Notable stellar phenomena', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Guardian Beacon', findRichText: true), findsOneWidget);

      expect(
        find.text('Jahn Relay · Installation', findRichText: true),
        findsOneWidget,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SurveyView(
            survey: survey,
            systemMap: SystemMap(
              name: _sys,
              bodies: const [],
              stations: [
                SystemStation.fromJson({
                  'market_id': 1,
                  'name': 'GAGARIN GATE',
                }),
                SystemStation.fromJson({'market_id': 2, 'name': 'Jahn Relay'}),
              ],
            ),
          ),
        ),
      );
      expect(
        find.text('Gagarin Gate · Station', findRichText: true),
        findsNothing,
      );
      expect(
        find.text('Jahn Relay · Installation', findRichText: true),
        findsNothing,
      );
      expect(find.text('Jahn Relay'), findsOneWidget);
      expect(find.text('Guardian Beacon', findRichText: true), findsOneWidget);
      tracker.apply(ev('FSDJump', {'StarSystem': 'Next', 'SystemAddress': 7}));
      expect(
        tracker.survey.systemSignals.where((s) => s.id == 'Jahn Relay'),
        isEmpty,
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
      expect(tracker.survey.signalsFound, 1);
      expect(tracker.survey.systemSignals, isEmpty);
      await tester.pumpWidget(
        MaterialApp(home: SurveyView(survey: tracker.survey)),
      );
      expect(box, findsNothing);
    });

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
      expect(survey.mapTargets.map((b) => b.id), [1, 2, 3]);
      expect(survey.mapTargets.last.bio, 1);
      expect(
        survey.mapTargets.last.surfaceSignals.map((s) => (s.type, s.count)),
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
      SystemSurvey preview() => tracker.survey.withMapTargets(map);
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
      expect(preview().mapTargets.map((b) => b.id), [2, 3]);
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
      expect(t.survey.lastMappedBodyId, 2);
      t
        ..apply(signals(1, 1))
        ..apply(codex(_tectonicasLime, body: 1))
        ..apply(ev('SAAScanComplete', {'BodyID': 0, 'BodyName': _sys}))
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
      expect(t.survey.lastMappedBodyId, 2);
      final SystemScanRows rows = (
        reserveLevel: null,
        stations: [],
        bodies: const <SystemBody>[],
        progress: [signals(1, 1, []), organic(1, 'Stratum', 'Analyse')],
      );
      for (final sample in ['Log', 'Sample', 'Analyse']) {
        t.apply(ev('SAAScanComplete', {'BodyID': 1}));
        t.apply(organic(2, 'Bacterial', sample));
        t.restore(_sys, _address, rows);
        final client = SystemSurvey.tryFromJson(t.survey.toJson());
        expect(client.lastSurfaceBodyId, 2);
        expect(client.lastMappedBodyId, 1);
        expect(
          client.withMapTargets(const SystemMap(name: _sys)).lastMappedBodyId,
          1,
        );
        expect(
          client.withMapTargets(const SystemMap(name: _sys)).lastSurfaceBodyId,
          2,
        );
      }
      t.apply(
        ev('FSDJump', {'StarSystem': 'Sol', 'SystemAddress': 10477373803}),
      );
      expect(t.survey.lastSurfaceBodyId, isNull);
      t.restore(_sys, _address, rows);
      expect(t.survey.lastSurfaceBodyId, isNull);
      expect(t.survey.lastMappedBodyId, isNull);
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
      expect(storage.survey.signalsFound, 1);
      expect(storage.survey.system, _sys);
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

    final bioScroll = find.descendant(
      of: find.byKey(const ValueKey('survey-bio')),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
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

    testWidgets('journal planets use the same labels in rows and details', (
      tester,
    ) async {
      final survey = surveyed().survey;
      expect(
        survey.bodies.firstWhere((b) => b.id == 1).subType,
        'Earthlike body',
      );
      await show(tester, survey, size: const Size(1440, 900));
      await tester.pumpAndSettle();
      expect(find.text('Earthlike body'), findsNothing);
      await tester.tap(find.text('Earth-like world'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('Earth-like world'), findsNWidgets(2));
      expect(find.text('Earthlike body'), findsNothing);
    });

    testWidgets('scan status stays beside the progress circles', (
      tester,
    ) async {
      void expectStatus(String message, Finder circle) {
        final status = find.text(message);
        expect(tester.widget<Text>(status).style?.color, Colors.white);
        final bounds = tester.getRect(circle);
        expect(tester.getTopLeft(status).dx, greaterThan(bounds.right));
        expect(tester.getCenter(status).dy, closeTo(bounds.center.dy, .01));
      }

      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      await show(tester, t.survey);
      expectStatus('Discovery scan pending', find.byIcon(Icons.campaign));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('survey-honk')),
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );

      t.apply(
        ev('FSSDiscoveryScan', {
          'SystemAddress': _address,
          'BodyCount': 3,
          'NonBodyCount': 2,
        }),
      );
      await show(tester, t.survey, size: const Size(1280, 720));
      expect(find.text('Discovery scan pending'), findsNothing);
      expectStatus(
        'FSS scan incomplete',
        find.byKey(const ValueKey('survey-signals-ring')),
      );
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
        final preview = arrived.withMapTargets(map);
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
        expect(find.text('Discovery scan pending'), findsOneWidget);
        expect(find.text('EDSM body list complete'), findsOneWidget);
        expect(find.text('Fast rotation'), findsOneWidget);
        expect(find.byTooltip('2h 24m'), findsOneWidget);
        expect(find.byKey(const ValueKey('survey-map-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('survey-map-2')), findsOneWidget);
        expect(find.text('123 ls'), findsOneWidget);
        expect(find.text('EDSM'), findsNothing);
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
        expect(find.text('Fast rotation'), findsNothing);
      },
    );

    testWidgets(
      'vast rings promote one target and respect local DSS progress',
      (tester) async {
        const map = SystemMap(
          name: _sys,
          bodies: [
            SystemBody(
              id: null,
              name: '$_sys B 9',
              kind: BodyKind.planet,
              subType: 'Class I gas giant',
              earthMasses: 120,
              knownToEdsm: true,
              rings: [BodyRing(name: 'A Ring', outerRadiusKm: 2917800)],
            ),
          ],
        );
        const arrived = SystemSurvey(system: _sys);
        final preview = arrived.withMapTargets(map);
        expect(preview.mapTargets.single.id, isNegative);
        expect(preview.mapTargets.single.valueWhenMapped, isPositive);
        expect(preview.scanned, 0);
        expect(arrived.bodies, isEmpty);
        const planet = SurveyBody(
          id: 86,
          name: '$_sys B 9',
          scanned: true,
          scanValue: 200,
          mapValue: 800,
        );
        SystemSurvey local(bool mapped) => SystemSurvey(
          system: _sys,
          honked: true,
          bodyCount: 1,
          bodies: [planet.copyWith(mapped: mapped)],
        );
        final pending = local(false).withMapTargets(map);
        expect(pending.step, SurveyStep.map);
        expect(pending.mapTargets.single.id, 86);
        expect(pending.mapTargets.single.valueWhenMapped, 1000);
        expect(local(true).withMapTargets(map).step, SurveyStep.done);
        const wide = Size(1600, 800);
        await show(tester, local(false), map: map, size: wide);
        expect(find.text('Vast rings'), findsOneWidget);
        expect(find.byTooltip('Outer radius 2,917,800 km'), findsOneWidget);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer();
        await mouse.moveTo(tester.getCenter(find.text('Vast rings')));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Outer radius 2,917,800 km'), findsOneWidget);
        await mouse.removePointer();
        await show(tester, local(true), map: map, size: wide);
        expect(find.text('Vast rings'), findsOneWidget);
      },
    );

    testWidgets('stellar encounters tag both stars without adding DSS work', (
      tester,
    ) async {
      final map = SystemMap(
        name: _sys,
        bodies: [
          for (final (id, name) in [(1, 'A'), (2, 'B')])
            SystemBody.fromScan({
              ...scan(id, '$_sys $name', star: 'M'),
              'Parents': [
                {'Null': 0},
              ],
              'Radius': 100000000,
              'SemiMajorAxis': 100200000,
              'OrbitalPeriod': 18000,
              'Eccentricity': 0,
            })!,
        ],
      );
      await show(
        tester,
        const SystemSurvey(system: _sys, honked: true),
        map: map,
      );
      for (final (id, other) in [(1, 'B'), (2, 'A')]) {
        final row = find.byKey(ValueKey('survey-map-$id'));
        expect(
          find.descendant(of: row, matching: find.text('Close approach')),
          findsOneWidget,
        );
        expect(
          find.byTooltip('$_sys $other · ≈ 400 km between surfaces'),
          findsOneWidget,
        );
      }
      final preview = const SystemSurvey(
        system: _sys,
        honked: true,
      ).withMapTargets(map);
      expect(preview.mapTargets, isEmpty);
      expect(preview.stepWithDiscovery(fssDone: true), SurveyStep.done);
    });

    testWidgets('signals progress independently of completed bodies', (
      tester,
    ) async {
      final t = SurveyTracker()
        ..apply(ev('Location', {'StarSystem': _sys, 'SystemAddress': _address}))
        ..apply(scan(1, _sys, star: 'G'));
      void honk(int total) => t.apply(
        ev('FSSDiscoveryScan', {
          'BodyCount': 1,
          'NonBodyCount': total,
          'SystemAddress': _address,
        }),
      );
      const map = SystemMap(name: _sys, address: _address);
      final signals = find.byKey(const ValueKey('survey-signals-count'));
      final completion = find.text('System surveyed: nothing left to do here.');
      honk(0);
      await show(tester, t.survey, map: map);
      expect(signals, findsNothing);
      expect(completion, findsNothing);
      honk(2);
      await show(tester, t.survey, map: map);
      expect(tester.widget<Text>(signals).data, '0/2');
      expect(find.text('1/1'), findsOneWidget);
      t.apply(scan(2, '$_sys A Belt Cluster 1'));
      await show(tester, t.survey, map: map);
      expect(tester.widget<Text>(signals).data, '1/2');
      t.apply(scan(3, '$_sys A Belt Cluster 2'));
      await show(tester, t.survey, map: map);
      expect(tester.widget<Text>(signals).data, '2/2');
      expect(tester.widget<Text>(signals).style!.color, EdnaTheme.ok);
      expect(completion, findsNothing);
      await tester.pumpWidget(
        MaterialApp(
          home: SurveyView(survey: t.survey, systemMap: map, live: false),
        ),
      );
      expect(signals, findsNothing);
      expect(find.text('1/1'), findsOneWidget);
    });

    testWidgets('a complete honk fills the body circle without new scans', (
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
      expect(find.text('FSS scan incomplete'), findsOneWidget);
      expect(find.text('All bodies found'), findsNothing);
      tracker.apply(
        ev('FSSAllBodiesFound', {'SystemAddress': _address, 'Count': 10}),
      );
      await show(tester, tracker.survey);
      expect(find.text('10/10'), findsOneWidget);
      expect(find.text('FSS scan incomplete'), findsNothing);
      expect(find.text('All bodies found'), findsNothing);
      expect(find.text('Bodies'), findsOneWidget);
      expect(find.byKey(const ValueKey('survey-signals-ring')), findsNothing);

      tracker
        ..clear()
        ..apply(arrival)
        ..apply(honk(1));
      expect(tracker.survey.bodies, isEmpty);
      await show(tester, tracker.survey);
      expect(find.text('10/10'), findsOneWidget);
      expect(find.text('All bodies found'), findsNothing);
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
        final panel = find.byKey(const ValueKey('survey-map'));
        await show(tester, survey, map: partial);
        expect(panel, findsNothing);
        await show(tester, survey, map: full, size: const Size(960, 820));
        expect(
          tester.getTopLeft(panel).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.byKey(const ValueKey('survey-hero'))).dy,
          ),
        );
        expect(find.text('Close approach'), findsNWidgets(2));
        expect(find.text('Fast orbit'), findsOneWidget);
        expect(find.byTooltip('1 min 26 s'), findsOneWidget);
        for (final other in ['1', '1 a']) {
          expect(
            find.byTooltip('$_sys $other · ≈ 500 km between surfaces'),
            findsOneWidget,
          );
        }
        final details = find.byKey(const ValueKey('orbit-body-details'));
        for (final name in ['1', '1 a']) {
          final target = find
              .descendant(of: panel, matching: find.text(name))
              .first;
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          final row = tester.getRect(target);
          await tester.tap(target);
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
          expect(
            find.descendant(of: details, matching: find.text('$_sys $name')),
            findsOneWidget,
          );
          expect(tester.getRect(target), row);
          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
          expect(details, findsNothing);
        }
        await show(
          tester,
          const SystemSurvey(system: _sys, address: _address + 1),
          map: full,
        );
        expect(panel, findsNothing);
      },
    );

    testWidgets('body scans update the ring in both map modes', (tester) async {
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
      await show(tester, survey);
      expect(find.text('12/27'), findsOneWidget);
      expect(find.text('BODIES'), findsNothing);
      expect(tester.getSize(panel), const Size(360, 640));

      await tester.tap(find.byTooltip('Orrery'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Time scale'), findsOneWidget);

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
      expect(find.byTooltip('Time scale'), findsOneWidget);

      await tester.tap(find.byTooltip('System Map'));
      await tester.pumpAndSettle();
      expect(diagram, findsOneWidget);
      expect(find.text('13/27'), findsOneWidget);

      final body = find.byKey(const ValueKey('orbit-body-planet-1'));
      final details = find.byKey(const ValueKey('orbit-body-details'));
      final bodyRect = tester.getRect(body);
      final progress = tester.getRect(find.text('13/27'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(bodyRect.center);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      await mouse.removePointer();

      await tester.tap(body);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(
        tester.getRect(details).centerRight,
        tester.getRect(panel).centerRight,
      );
      expect(
        tester.getSize(details).height,
        lessThan(tester.getSize(panel).height - 20),
      );
      expect(tester.getRect(body), bodyRect);
      expect(tester.getRect(find.text('13/27')), progress);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      expect(tester.takeException(), isNull);

      final orbitScroller = find.descendant(
        of: diagram,
        matching: find.byType(Scrollable),
      );
      await show(tester, survey, map: observed, size: const Size(2000, 640));
      expect(orbitScroller, findsNothing);
      await show(tester, survey, map: observed);
      expect(orbitScroller, findsNothing);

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
      expect(find.text('All bodies found'), findsNothing);
    });

    testWidgets('EDSM stays under the values without shifting the map', (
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
      mockPreferences();
      final settings = await EdnaAppSettings().initialize();
      addTearDown(() => settings.pilotActivity = PilotActivity.cruising);
      await tester.pumpWidget(const MaterialApp(home: SystemMapPage()));
      expect(find.byTooltip('Exploration options'), findsNothing);
      settings.pilotActivity = PilotActivity.exploration;
      await tester.pump();
      expect(find.byTooltip('Exploration options'), findsOneWidget);
      expect(find.byTooltip('Current system'), findsOneWidget);
      final notice = find.byKey(const ValueKey('survey-edsm'));
      EdgeInsets padding() =>
          tester.widget<SystemOrbits>(find.byType(SystemOrbits)).padding;
      final before = padding();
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
        findsNothing,
      );
      expect(padding(), before);
      expect(
        tester.getTopLeft(notice).dx,
        greaterThan(
          tester.getTopRight(find.byKey(const ValueKey('survey-honk'))).dx,
        ),
      );

      publish(
        const SystemSurvey(system: 'Sol', address: 10477373803),
        unknownToEdsm,
      );
      await tester.pump();
      expect(notice, findsNothing);

      const complete = SystemSurvey(
        system: _sys,
        address: _address,
        honked: true,
        allFound: true,
      );
      publish(complete, const SystemMap(name: _sys, address: _address));
      await tester.pump();
      final after = padding();
      publish(complete, unknownToEdsm);
      await tester.pump();
      expect(padding(), after);
      final values = find.byKey(const ValueKey('survey-values'));
      expect(
        tester.getTopRight(notice).dx,
        closeTo(tester.getTopRight(values).dx, .01),
      );
      expect(
        tester.getTopLeft(notice).dy,
        greaterThan(tester.getBottomLeft(values).dy),
      );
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
      expect(find.text('EDSM body list complete'), findsOneWidget);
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
      'values wrap at the upper right and update as samples are analysed',
      (tester) async {
        final t = surveyed()
          ..apply(oxygenWorld())
          ..apply(signals(2, 1));
        final potential = find.byKey(const ValueKey('survey-potential-value'));
        final scanned = find.byKey(const ValueKey('survey-scanned-value'));
        final count = find.byKey(const ValueKey('survey-count'));
        await show(tester, t.survey, size: const Size(1800, 660));
        expect(tester.widget<Text>(potential).data, contains(' – '));
        expect(
          tester.widget<Text>(potential).style!.fontSize,
          greaterThan(tester.widget<Text>(count).style!.fontSize!),
        );
        expect(tester.getTopLeft(potential).dy, tester.getTopLeft(scanned).dy);
        expect(
          tester.getTopLeft(potential).dx,
          greaterThan(tester.getTopRight(scanned).dx),
        );
        await show(tester, t.survey, size: const Size(640, 660));
        expect(
          tester.getTopLeft(potential).dy,
          greaterThan(tester.getBottomLeft(scanned).dy),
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
      expect(find.text('All bodies found'), findsNothing);
      expect(find.byKey(const ValueKey('survey-map-1')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('survey-map-2')),
          matching: find.text('First to map'),
        ),
        findsOneWidget,
      );
      expect(find.text('2 other signals'), findsNothing);
      for (final (label, number) in [('Bodies', '4/4'), ('Signals', '1/2')]) {
        final ring = find.byKey(ValueKey('survey-${label.toLowerCase()}-ring'));
        final count = find.descendant(of: ring, matching: find.text(number));
        final caption = find.descendant(of: ring, matching: find.text(label));
        final center = tester.getCenter(ring);
        expect(tester.getCenter(count).dx, closeTo(center.dx, .01));
        expect(tester.getCenter(count).dy, lessThan(center.dy));
        expect(tester.getCenter(caption).dx, closeTo(center.dx, .01));
        expect(tester.getCenter(caption).dy, greaterThan(center.dy));
      }
      final map = find.byKey(const ValueKey('survey-map'));
      final bio = find.byKey(const ValueKey('survey-bio'));
      expect(tester.getBottomLeft(bio).dy, tester.getBottomLeft(map).dy);
      expect(
        tester.getTopLeft(bio).dx,
        greaterThan(tester.getTopRight(map).dx),
      );
      await tester.scrollUntilVisible(
        find.byKey(
          const ValueKey(r'survey-genus-2-$Codex_Ent_Bacterial_Genus_Name;'),
        ),
        200,
        scrollable: bioScroll,
      );
      expect(find.text('0 of 2 analysed'), findsNothing);
      expect(find.text('0 of 2 logged in Codex'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'the map fills the viewport behind independently sized target overlays',
      (tester) async {
        final t = surveyed()..apply(oxygenWorld());
        const size = Size(920, 960);
        await show(tester, t.survey, size: size);
        expect(find.text(_sys.toUpperCase()), findsNothing);
        final map = find.byKey(const ValueKey('survey-map'));
        final bio = find.byKey(const ValueKey('survey-bio'));
        expect(tester.getRect(find.byType(SystemOrbits)), Offset.zero & size);
        expect(find.byType(ListView), findsNothing);
        expect(find.byKey(const ValueKey('survey-step-bio')), findsNothing);
        expect(
          tester.getSize(map).height,
          lessThan(tester.getSize(bio).height),
        );
        expect(tester.getBottomLeft(map).dy, size.height - 12);
        expect(tester.getBottomLeft(bio).dy, size.height - 12);
        expect(
          tester.state<ScrollableState>(bioScroll).position.maxScrollExtent,
          0,
        );
        expect(
          tester.getTopLeft(bio).dx,
          greaterThan(tester.getTopRight(map).dx),
        );
        expect(find.byKey(const ValueKey('survey-estimates')), findsNothing);
        expect(
          find.textContaining('Mapping values are estimated'),
          findsNothing,
        );
        expect(find.text('Arrival star'), findsOneWidget);
      },
    );

    testWidgets('interesting bodies take the width the right lists leave', (
      tester,
    ) async {
      final t = surveyed()..apply(oxygenWorld());
      const size = Size(1400, 960);
      await show(tester, t.survey, size: size);
      final map = find.byKey(const ValueKey('survey-map'));
      final bio = find.byKey(const ValueKey('survey-bio'));
      // On a wide window Exobiology is narrower than half: the bodies use
      // the room up to it instead of scrolling beside an empty gap.
      expect(
        tester.getTopRight(map).dx,
        closeTo(tester.getTopLeft(bio).dx - 8, .01),
      );
      expect(tester.getTopRight(map).dx, greaterThan(size.width / 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'system signals and biology share the right edge and scroll independently',
      (tester) async {
        final signals = find.byKey(const ValueKey('survey-system-signals'));
        final bio = find.byKey(const ValueKey('survey-bio'));
        final values = find.byKey(const ValueKey('survey-values'));
        const viewport = Size(1050, 620);
        final signalsScroll = find.descendant(
          of: signals,
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        ScrollPosition scroll(Finder f) =>
            tester.state<ScrollableState>(f).position;
        Future<void> display(
          int destinations,
          int planets, {
          String station = 'Station',
        }) async {
          await show(
            tester,
            SystemSurvey(
              system: _sys,
              honked: true,
              allFound: true,
              systemSignals: [
                for (var i = 0; i < destinations; i++)
                  SurveySystemSignal(
                    id: '$i',
                    kind: SystemSignalKind.station,
                    name: '$station $i',
                  ),
              ],
              bodies: [
                for (var i = 0; i < planets; i++)
                  SurveyBody(
                    id: i,
                    name: '$_sys $i',
                    bio: 1,
                    scanned: true,
                    scanValue: 100,
                  ),
              ],
            ),
            size: viewport,
          );
          await tester.pumpAndSettle();
          final upper = tester.getRect(bio);
          final lower = tester.getRect(signals);
          expect(upper.right, lower.right);
          expect(lower.width, greaterThanOrEqualTo(upper.width));
          expect(upper.bottom, lower.top - 12);
          expect(upper.top, greaterThan(tester.getBottomLeft(values).dy));
          expect(lower.bottom, viewport.height - 12);
          final orbits = tester.widget<SystemOrbits>(find.byType(SystemOrbits));
          expect(orbits.dimmedAreas, containsAll([upper, lower]));
        }

        await display(32, 16);
        final half = tester.getSize(bio).height;
        double clearance() =>
            tester.getTopLeft(bio).dy - tester.getBottomLeft(values).dy;
        final limit = clearance();
        expect(tester.getSize(signals).height, closeTo(half, .01));
        expect(scroll(signalsScroll).maxScrollExtent, isPositive);
        expect(scroll(bioScroll).maxScrollExtent, isPositive);
        await tester.drag(signals, const Offset(0, -70));
        await tester.pumpAndSettle();
        expect(scroll(signalsScroll).pixels, isPositive);
        expect(scroll(bioScroll).pixels, 0);

        await display(1, 16);
        expect(scroll(signalsScroll).maxScrollExtent, 0);
        expect(scroll(bioScroll).maxScrollExtent, isPositive);
        expect(tester.getSize(bio).height, greaterThan(half));
        expect(clearance(), closeTo(limit, .01));

        await display(32, 1);
        expect(scroll(signalsScroll).maxScrollExtent, isPositive);
        expect(scroll(bioScroll).maxScrollExtent, 0);
        expect(tester.getSize(signals).height, greaterThan(half));
        expect(clearance(), closeTo(limit, .01));

        await display(1, 1);
        expect(scroll(signalsScroll).maxScrollExtent, 0);
        expect(scroll(bioScroll).maxScrollExtent, 0);
        expect(clearance(), greaterThan(limit));
        final bioWidth = tester.getSize(bio).width;
        expect(tester.getSize(signals).width, bioWidth);

        await display(1, 1, station: 'Deep Space Exploration Research Outpost');
        expect(tester.getSize(signals).width, greaterThan(bioWidth));
        expect(tester.getSize(bio).width, bioWidth);
      },
    );

    testWidgets(
      'mapping rows line up and both overlays size to their contents',
      (tester) async {
        const survey = SystemSurvey(
          system: _sys,
          honked: true,
          bodyCount: 2,
          bodies: [
            SurveyBody(
              id: 1,
              name: '$_sys 1',
              scanned: true,
              subType: 'Water world',
              distanceLs: 42,
              scanValue: 200,
              mapValue: 800,
              bio: 1,
              predictedSpecies: ['Bacterium Volu'],
            ),
            SurveyBody(
              id: 2,
              name: '$_sys AB 12',
              scanned: true,
              subType: 'Earth-like world',
              distanceLs: 2468,
              mapValue: 2500000,
              mapped: true,
              wasMapped: false,
            ),
          ],
        );
        final map = find.byKey(const ValueKey('survey-map'));
        final bio = find.byKey(const ValueKey('survey-bio'));
        final title = find.text('INTERESTING BODIES');
        Finder cell(String text) =>
            find.descendant(of: map, matching: find.text(text));
        Finder scrollArea(Finder panel) => find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
          ),
        );
        ScrollPosition horizontal(Finder panel) =>
            tester.state<ScrollableState>(scrollArea(panel)).position;

        const wide = Size(2400, 800);
        await show(tester, survey, size: wide);
        await tester.pumpAndSettle();
        expect(tester.getSize(map).width, lessThan(wide.width / 2 - 16));
        expect(tester.getSize(bio).width, lessThan(tester.getSize(map).width));
        expect(horizontal(map).maxScrollExtent, 0);
        expect(horizontal(bio).maxScrollExtent, 0);
        expect(
          find.descendant(of: map, matching: find.byType(BodyGlyph)),
          findsNothing,
        );
        expect(
          find.descendant(of: bio, matching: find.byType(BodyGlyph)),
          findsNothing,
        );
        expect(find.textContaining('when mapped'), findsNothing);
        final pending = find.descendant(
          of: map,
          matching: find.byIcon(Icons.radio_button_unchecked),
        );
        final mapped = find.descendant(
          of: map,
          matching: find.byIcon(Icons.check_circle),
        );
        expect(tester.getCenter(pending).dx, tester.getCenter(mapped).dx);
        final columns = [
          pending,
          cell('1'),
          cell('Water world'),
          cell('42 ls'),
          cell('1 bio'),
          cell('≈ 1,000 CR'),
        ];
        for (var i = 1; i < columns.length; i++) {
          expect(
            tester.getTopRight(columns[i - 1]).dx,
            lessThan(tester.getTopLeft(columns[i]).dx),
          );
        }
        expect(
          tester.getTopLeft(cell('1')).dx,
          tester.getTopLeft(cell('AB 12')).dx,
        );
        expect(
          tester.getTopLeft(cell('1 bio')).dx,
          tester.getTopLeft(cell('First to map')).dx,
        );
        expect(
          tester.getCenter(cell('1 bio')).dy,
          closeTo(tester.getCenter(cell('1')).dy, 1),
        );
        expect(
          tester.getTopLeft(cell('Water world')).dx,
          tester.getTopLeft(cell('Earth-like world')).dx,
        );
        expect(
          tester.getTopRight(cell('≈ 1,000 CR')).dx,
          tester.getTopRight(cell('≈ 2,500,000 CR')).dx,
        );
        expect(
          tester.getTopRight(cell('42 ls')).dx,
          tester.getTopRight(cell('2,468 ls')).dx,
        );
        await show(tester, survey);
        await tester.pumpAndSettle();
        expect(tester.getSize(map).width, 164);
        expect(tester.getSize(bio).width, 164);
        expect(tester.getTopLeft(bio).dx - tester.getTopRight(map).dx, 8);
        expect(horizontal(map).maxScrollExtent, greaterThan(60));
        expect(horizontal(bio).maxScrollExtent, greaterThan(60));
        final heading = tester.getCenter(title);
        final name = tester.getTopLeft(cell('1'));
        for (final panel in [map, bio]) {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              kind: PointerDeviceKind.mouse,
              position: tester.getCenter(scrollArea(panel)),
              scrollDelta: const Offset(60, 0),
            ),
          );
          await tester.pumpAndSettle();
          expect(horizontal(map).pixels, 60);
          expect(horizontal(bio).pixels, panel == bio ? 60 : 0);
          expect(tester.getTopLeft(cell('1')), name - const Offset(60, 0));
          expect(tester.getCenter(title), heading);
        }

        await show(tester, survey, size: wide);
        await tester.pumpAndSettle();
        expect(horizontal(map).pixels, 0);
        expect(horizontal(bio).pixels, 0);
      },
    );

    testWidgets(
      'target overlays scroll independently while their headings and diagram stay put',
      (tester) async {
        final survey = SystemSurvey(
          system: _sys,
          honked: true,
          bodyCount: 20,
          bodies: [
            for (var id = 1; id <= 20; id++)
              SurveyBody(
                id: id,
                name: '$_sys $id',
                scanned: true,
                scanValue: 400,
                mapValue: 800,
                bio: 1,
              ),
          ],
        );
        await show(tester, survey, size: const Size(960, 600));
        await tester.pumpAndSettle();
        final map = find.byKey(const ValueKey('survey-map'));
        final bio = find.byKey(const ValueKey('survey-bio'));
        final firstMap = find.byKey(const ValueKey('survey-map-1'));
        final firstBio = find.byKey(const ValueKey('survey-bio-1'));
        final orbits = tester.widget<SystemOrbits>(find.byType(SystemOrbits));
        expect(600 - orbits.padding.vertical, closeTo(600 * .2, .001));
        expect(
          tester.getSize(bio).height,
          greaterThan(tester.getSize(map).height),
        );
        final body = find.byKey(const ValueKey('orbit-body-planet-1'));
        final header = find.byKey(const ValueKey('survey-hero'));
        final diagramCenter = tester.getCenter(body);
        final headerCenter = tester.getCenter(header);
        final mapTitle = find.text('INTERESTING BODIES');
        final bioTitle = find.text('EXOBIOLOGY');
        final mapTitleY = tester.getCenter(mapTitle).dy;
        final bioTitleY = tester.getCenter(bioTitle).dy;
        final initialMapY = tester.getTopLeft(firstMap).dy;
        final initialBioY = tester.getTopLeft(firstBio).dy;

        Future<void> scroll(Finder panel) async {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              kind: PointerDeviceKind.mouse,
              position: tester.getCenter(panel),
              scrollDelta: const Offset(0, 60),
            ),
          );
          await tester.pumpAndSettle();
        }

        await scroll(map);
        expect(tester.getTopLeft(firstMap).dy, closeTo(initialMapY - 60, .01));
        expect(tester.getTopLeft(firstBio).dy, initialBioY);
        await scroll(bio);
        expect(tester.getTopLeft(firstBio).dy, closeTo(initialBioY - 60, .01));
        expect(tester.getTopLeft(firstMap).dy, closeTo(initialMapY - 60, .01));
        expect(tester.getCenter(mapTitle).dy, mapTitleY);
        expect(tester.getCenter(bioTitle).dy, bioTitleY);
        expect(tester.getCenter(body), diagramCenter);
        expect(tester.getCenter(header), headerCenter);
      },
    );

    testWidgets(
      'hover and toggle the same body in both lists and projections',
      (tester) async {
        const survey = SystemSurvey(
          system: _sys,
          address: _address,
          honked: true,
          bodyCount: 1,
          bodies: [
            SurveyBody(
              id: 1,
              name: '$_sys 1',
              scanned: true,
              scanValue: 400,
              mapValue: 800,
              bio: 1,
              predictedSpecies: ['Stratum Tectonicas'],
            ),
          ],
        );
        const system = SystemMap(
          name: _sys,
          address: _address,
          bodies: [
            SystemBody(
              id: 1,
              name: '$_sys 1',
              kind: BodyKind.planet,
              radiusKm: 6000,
              distanceLs: 320,
              gravityG: 1,
              landable: true,
              temperatureK: 200,
              rotationPeriodDays: 2,
              orbitalPeriodDays: 100,
            ),
          ],
        );
        await show(tester, survey, map: system, size: const Size(1280, 660));
        await tester.pumpAndSettle();
        final left = find.byKey(const ValueKey('survey-map-1'));
        final right = find.byKey(const ValueKey('survey-bio-1'));
        final details = find.byKey(const ValueKey('orbit-body-details'));
        final brackets = find.byKey(const ValueKey('orbit-body-hover'));
        final glyph = find.byType(BodyGlyph);
        final initial = [tester.getRect(left), tester.getRect(right)];
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        Future<void> hover(Offset point) async {
          await mouse.moveTo(point);
          await tester.pumpAndSettle();
          expect(
            tester.binding.mouseTracker.debugDeviceActiveCursor(1),
            SystemMouseCursors.click,
          );
        }

        void check(Color? color) {
          expect([tester.getRect(left), tester.getRect(right)], initial);
          for (final row in [left, right]) {
            final highlight = find.descendant(
              of: row,
              matching: find.byKey(const ValueKey('survey-target-highlight')),
            );
            if (color == null) {
              expect(highlight, findsNothing);
            } else {
              final box =
                  tester.widget<DecoratedBox>(highlight).decoration
                      as BoxDecoration;
              expect((box.border as Border).left.color, color);
            }
          }
          if (glyph.evaluate().isNotEmpty) {
            if (color == null) {
              expect(brackets, findsNothing);
            } else {
              final painter =
                  tester.widget<CustomPaint>(brackets).painter as BodyBrackets;
              expect(painter.color, color);
            }
          }
        }

        check(null);
        await hover(tester.getCenter(glyph));
        check(Colors.white);
        final value = tester.getRect(left).centerRight - const Offset(8, 0);
        await hover(value);
        check(Colors.white);
        await tester.tapAt(value);
        await tester.pump();
        check(EdnaTheme.orange);
        expect(details, findsNothing);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        check(EdnaTheme.orange);
        final card = tester.getRect(details);
        expect(card.centerRight, const Offset(1280, 330));
        expect(card.overlaps(tester.getRect(right)), isTrue);
        await tester.tapAt(value);
        await tester.pump();
        check(Colors.white);
        expect(details, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(details, findsNothing);
        check(Colors.white);
        await mouse.moveTo(Offset.zero);
        await tester.pumpAndSettle();
        check(null);

        await tester.tap(find.byTooltip('Orrery'));
        await tester.pumpAndSettle();
        final painting = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is OrreryScene,
        );
        OrreryScene scene() =>
            tester.widget<CustomPaint>(painting).painter as OrreryScene;
        final species =
            tester.getRect(right).bottomLeft + const Offset(24, -10);
        await hover(species);
        expect(scene().listHover?.body.id, 1);
        expect(scene().hovered, isNull);
        check(Colors.white);
        await hover(scene().view.center);
        expect(scene().hovered?.node.body.id, 1);
        expect(scene().listHover, isNull);
        check(Colors.white);
        await hover(species);
        await tester.tapAt(species);
        await tester.pump();
        check(EdnaTheme.orange);
        expect(details, findsNothing);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(scene().selected?.body.id, 1);
        expect(tester.getRect(details), card);
        check(EdnaTheme.orange);
        await tester.tapAt(value);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(scene().selected, isNull);
        expect(details, findsNothing);
        await mouse.removePointer();
        await tester.pumpAndSettle();
        check(null);
      },
    );

    testWidgets(
      'both target lists put unfinished bodies first in natural name order',
      (tester) async {
        const survey = SystemSurvey(
          system: _sys,
          honked: true,
          bodyCount: 2,
          bodies: [
            SurveyBody(
              id: 1,
              name: '$_sys A 11',
              scanned: true,
              scanValue: 100,
              mapValue: 900,
              bio: 1,
              predictedSpecies: ['Stratum Tectonicas'],
            ),
            SurveyBody(
              id: 2,
              name: '$_sys A 9',
              scanned: true,
              scanValue: 100,
              mapValue: 400,
              bio: 1,
              predictedSpecies: ['Bacterium Vesicula'],
            ),
          ],
        );
        const size = Size(1280, 800);
        bool nineFirst(String panel) {
          double y(int id) =>
              tester.getTopLeft(find.byKey(ValueKey('survey-$panel-$id'))).dy;
          return y(2) < y(1);
        }

        await show(tester, survey, size: size);
        expect(find.byTooltip('Sort by'), findsNothing);
        expect(nineFirst('map'), isTrue);
        expect(nineFirst('bio'), isTrue);
        final nine = survey.bodies.last;
        Future<void> updateNine(SurveyBody body) async {
          await show(
            tester,
            SystemSurvey(
              system: _sys,
              honked: true,
              bodyCount: 2,
              bodies: [survey.bodies.first, body],
            ),
            size: size,
          );
          await tester.pumpAndSettle();
        }

        await updateNine(nine.copyWith(mapped: true));
        expect(nineFirst('map'), isFalse);
        expect(nineFirst('bio'), isTrue);
        await updateNine(
          nine.copyWith(
            genuses: const [
              SurveyGenus(
                id: _stratum,
                name: 'Stratum',
                symbol: _tectonicas,
                samples: 3,
                codexScanned: true,
              ),
            ],
          ),
        );
        expect(nineFirst('map'), isTrue);
        expect(nineFirst('bio'), isFalse);
        await updateNine(nine);
        expect(nineFirst('map'), isTrue);
        expect(nineFirst('bio'), isTrue);
      },
    );

    testWidgets(
      'completed targets slide into name order below unfinished targets',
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
            tester.getTopLeft(find.byKey(ValueKey('survey-$panel-$id'))).dy -
            tester.getTopLeft(find.byKey(ValueKey('survey-$panel'))).dy;

        await render(first);
        final beforeMapping = y('map', 1);
        final beforeBio = y('bio', 1);
        expect(beforeMapping, lessThan(y('map', 2)));
        expect(y('map', 2), lessThan(y('map', 3)));
        expect(beforeBio, lessThan(y('bio', 2)));
        expect(y('bio', 2), lessThan(y('bio', 3)));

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
          expect(y(panel, 2), lessThan(y(panel, 1)));
          expect(y(panel, 1), lessThan(y(panel, 3)));
        }

        // A recent scan never overrides completion or natural order.
        await render(first, latest: 3);
        await tester.pumpAndSettle();
        for (final panel in ['map', 'bio']) {
          expect(y(panel, 1), lessThan(y(panel, 2)));
          expect(y(panel, 2), lessThan(y(panel, 3)));
        }
      },
    );

    testWidgets(
      'no target overlays or estimate footer when no targets remain',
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
        expect(find.byKey(const ValueKey('survey-map')), findsNothing);
        expect(find.byKey(const ValueKey('survey-estimates')), findsNothing);
        expect(find.textContaining('community formula'), findsNothing);
      },
    );

    // The test font's square letters alone exceed the entire viewport.
    Future<void> loadDiagramFont(WidgetTester tester) async {
      await tester.runAsync(
        () => (FontLoader(
          EdnaTheme.bodyFontFamily,
        )..addFont(rootBundle.load('assets/fonts/Sintony-Regular.ttf'))).load(),
      );
    }

    testWidgets(
      'the orbital tree fits the viewport and keeps axes aligned during zoom and pan',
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
                knownToEdsm: n == 2,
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
        await loadDiagramFont(tester);
        await show(tester, survey, size: const Size(920, 640), map: map);
        Finder body(final String kind, final int id) =>
            find.byKey(ValueKey('orbit-body-$kind-$id'));
        Finder glyph(final String kind, final int id) => find.descendant(
          of: body(kind, id),
          matching: find.byType(BodyGlyph),
        );
        Offset axis(final String kind, final int id) =>
            tester.getCenter(glyph(kind, id));
        await tester.pumpAndSettle();
        final diagram = find.byType(SystemOrbits);
        expect(
          find.descendant(of: diagram, matching: find.byType(Scrollbar)),
          findsNothing,
        );
        expect(axis('star', 1).dx, greaterThan(0));
        expect(axis('planet', 126).dx, lessThan(920));
        final scale =
            (tester.getTopRight(glyph('star', 1)).dx -
                tester.getTopLeft(glyph('star', 1)).dx) /
            78;
        expect(scale, inExclusiveRange(0, 1));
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
        expect(axis('planet', 50).dx, closeTo(axis('planet', 101).dx, .001));
        expect(axis('planet', 50).dy, greaterThan(axis('planet', 101).dy));
        expect(axis('planet', 51).dx, greaterThan(axis('planet', 50).dx));
        expect(axis('planet', 51).dy, closeTo(axis('planet', 50).dy, 0.001));

        final target = body('planet', 101);
        expect(
          find.descendant(of: target, matching: find.byType(Icon)),
          findsNothing,
        );
        final label = find.descendant(of: target, matching: find.text('A 1'));
        final smallWidth = tester.getRect(label).width;
        expect(smallWidth, greaterThan(0));
        await tester.sendEventToBinding(
          PointerScrollEvent(
            kind: PointerDeviceKind.mouse,
            position: axis('planet', 101),
            scrollDelta: const Offset(0, -1500),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(label).width, greaterThan(smallWidth));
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
        // A 3 came from a journal, even though this commander never scanned it.
        expect(
          find.descendant(
            of: body('planet', 103),
            matching: find.byType(ColorFiltered),
          ),
          findsNothing,
        );
        // A 1 connects left to the star, up to its binary partner and
        // down to its moon. Only the right side is free for its label.
        expect(
          tester.getTopLeft(label).dx,
          greaterThan(
            axis('planet', 101).dx +
                BodyGlyph.discRadius(
                  BodyKind.planet,
                  tester.getRect(glyph('planet', 101)).width,
                ),
          ),
        );
        expect(
          tester.getCenter(label).dy,
          closeTo(axis('planet', 101).dy, .01),
        );
        expect(
          tester.getTopRight(label).dx,
          lessThan(tester.getTopLeft(glyph('planet', 102)).dx),
        );
        await tester.tap(target);
        await tester.pump(const Duration(milliseconds: 350));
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

        await tester.tap(find.byTooltip('Fit system'));
        await tester.pumpAndSettle();
        expect(tester.getRect(label).width, closeTo(smallWidth, .01));
        final start = tester.getCenter(diagram);
        final beforeZoom = axis('planet', 126) - axis('star', 1);
        await tester.sendEventToBinding(
          PointerScrollEvent(
            kind: PointerDeviceKind.mouse,
            position: start,
            scrollDelta: const Offset(0, -180),
          ),
        );
        await tester.pumpAndSettle();
        final afterZoom = axis('planet', 126) - axis('star', 1);
        expect(afterZoom.dx, greaterThan(beforeZoom.dx));
        expect(axis('planet', 101).dy, closeTo(axis('planet', 102).dy, .001));
        final last = axis('planet', 126);
        await tester.dragFrom(
          start,
          const Offset(-96, 0),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        expect(axis('planet', 126).dx, lessThan(last.dx));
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
      await loadDiagramFont(tester);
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
      await tester.pumpAndSettle();
      final box = tester.renderObject<RenderBox>(diagram);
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
                box.localToGlobal(metric.getTangentForOffset(0)!.position),
                box.localToGlobal(
                  metric.getTangentForOffset(metric.length)!.position,
                ),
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
      expect(axis('planet', 122).dx, lessThan(920));
      expect(
        find.byWidgetPredicate(
          (widget) => widget is BodyGlyph && widget.kind == BodyKind.barycentre,
        ),
        findsNothing,
      );
    });

    testWidgets('FSS counts share one candidate list until genera are known', (
      tester,
    ) async {
      const moon = SurveyBody(
        id: 79,
        name: '$_sys B 7 d',
        scanned: true,
        bio: 2,
        predictedSpecies: [
          'Fungoida Bullarum',
          'Osseus Pumice',
          'Bacterium Vesicula',
          'Fonticulua Campestris',
        ],
      );
      await show(
        tester,
        const SystemSurvey(system: _sys, honked: true, bodies: [moon]),
      );
      final row = find.byKey(const ValueKey('survey-bio-79'));
      expect(
        find.descendant(of: row, matching: find.text('2 bio')),
        findsOneWidget,
      );
      expect(find.text('Map it to learn its genera.'), findsNothing);
      expect(find.text('Possible species'), findsOneWidget);
      for (final name in moon.predictedSpecies) {
        expect(
          find.descendant(of: row, matching: find.textContaining(name)),
          findsOneWidget,
        );
      }
    });

    testWidgets('both bio tags replace predictions as scans identify species', (
      tester,
    ) async {
      final t = surveyed()..apply(oxygenWorld());
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      Future<void> hover(String row) async {
        await show(tester, t.survey, size: const Size(1440, 900));
        await tester.pumpAndSettle();
        final tag = find.descendant(
          of: find.byKey(ValueKey('survey-$row-2')),
          matching: find.text('2 bio'),
        );
        await mouse.moveTo(tester.getCenter(tag));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('BIOLOGICAL SIGNALS'), findsOneWidget);
      }

      await hover('map');
      expect(find.text('Detected signals'), findsNothing);
      expect(find.text('Predicted from body data'), findsOneWidget);
      expect(find.text('Stratum Tectonicas'), findsOneWidget);
      expect(find.text('Bacterium Volu'), findsOneWidget);

      t.apply(
        signals(2, 2, [
          {
            'Genus': r'$Codex_Ent_Electricae_Genus_Name;',
            'Genus_Localised': 'Electricae',
          },
          {
            'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
            'Genus_Localised': 'Bacterium',
          },
        ]),
      );
      await hover('bio');
      expect(find.text('Stratum Tectonicas'), findsNothing);
      expect(find.text('Electricae · Unknown species'), findsOneWidget);
      expect(find.byIcon(Icons.question_mark), findsOneWidget);
      expect(find.text('Bacterium Volu'), findsOneWidget);

      t.apply(
        codex(r'$Codex_Ent_Electricae_01_Technetium_Name;', entry: 2360101),
      );
      await hover('bio');
      expect(find.textContaining('Unknown species'), findsNothing);
      expect(find.text('Detected signals'), findsOneWidget);
      expect(find.text('Electricae Pluma - Magenta'), findsNWidgets(2));
      expect(find.text('Bacterium Volu'), findsOneWidget);

      t.apply({
        ...organic(2, 'Bacterial', 'Log'),
        'Variant': r'$Codex_Ent_Bacterial_09_Technetium_Name;',
      });
      await hover('map');
      expect(find.text('Predicted from body data'), findsNothing);
      expect(find.text('Bacterium Volu - Lime'), findsNWidgets(2));
      expect(find.text('Electricae Pluma - Magenta'), findsNWidgets(2));
      await mouse.removePointer();
      await tester.pumpAndSettle();
    });

    testWidgets('missing species belong to the genus revealed by the DSS', (
      tester,
    ) async {
      const electricae = r'$Codex_Ent_Electricae_Genus_Name;';
      final t = surveyed()
        ..apply({...oxygenWorld(), 'AtmosphereType': 'Argon'})
        ..apply(ev('SAAScanComplete', {'BodyID': 2}))
        ..apply(
          signals(2, 2, [
            {'Genus': electricae, 'Genus_Localised': 'Electricae'},
            {
              'Genus': r'$Codex_Ent_Bacterial_Genus_Name;',
              'Genus_Localised': 'Bacterium',
            },
          ]),
        );
      await show(tester, t.survey);
      final row = find.byKey(const ValueKey('survey-genus-2-$electricae'));
      final unknown = find.text('Unknown species');
      final missing = find.text('1 signal could not be predicted');
      expect(find.descendant(of: row, matching: unknown), findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('≈ 6,284,600 CR')),
        findsOneWidget,
      );
      expect(find.text('Bacterium Vesicula · 1,000,000 CR'), findsOneWidget);
      expect(missing, findsNothing);
      expect(t.survey.bioTargets.single.unpredictedBioSignals, 1);

      // Only a third, unnamed signal should still count towards the footer.
      t.apply(signals(2, 3));
      await show(tester, t.survey);
      expect(unknown, findsOneWidget);
      expect(missing, findsOneWidget);
      expect(t.survey.bioTargets.single.unpredictedBioSignals, 2);

      t.apply(
        codex(r'$Codex_Ent_Electricae_01_Technetium_Name;', entry: 2360101),
      );
      await show(tester, t.survey);
      expect(unknown, findsNothing);
      expect(find.text('Electricae Pluma - Magenta'), findsOneWidget);
      expect(missing, findsOneWidget);
    });

    testWidgets('bio predictions belong to their signal and sort by payout', (
      tester,
    ) async {
      final t = surveyed()..apply(oxygenWorld());
      await show(tester, t.survey);
      await tester.scrollUntilVisible(
        find.text('Possible species'),
        160,
        scrollable: bioScroll,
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
      await show(tester, t.survey, size: const Size(920, 640));
      final stratum = find.text('Stratum Tectonicas - Lime');
      await tester.scrollUntilVisible(stratum, 160, scrollable: bioScroll);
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
      final price = tester.getTopLeft(find.text('19,010,800 CR'));
      expect(price.dx, tester.getTopLeft(stratum).dx + 8);
      expect(price.dx, tester.getTopLeft(find.text('Possible species')).dx);
      expect(find.byTooltip('Codex logged'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byTooltip('Codex logged')).dx -
            tester.getTopRight(stratum).dx,
        greaterThanOrEqualTo(12),
      );
      expect(find.byTooltip('0/3 samples'), findsNWidgets(2));
      expect(find.text('1 of 2 logged in Codex'), findsNothing);
      expect(find.text('0 of 2 analysed'), findsNothing);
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
      Finder dimming(Finder signal) => find.ancestor(
        of: signal,
        matching: find.byWidgetPredicate(
          (w) => w is Opacity && w.opacity == .55,
        ),
      );
      Future<void> check({required bool bacteriumFirst}) async {
        await show(tester, t.survey);
        await tester.scrollUntilVisible(bacterium, 160, scrollable: bioScroll);
        expect(
          tester.getTopLeft(bacterium).dy < tester.getTopLeft(stratum).dy,
          bacteriumFirst,
        );
      }

      await check(bacteriumFirst: false); // Codex only, sort by value.
      expect(dimming(bacterium), findsNothing);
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
      expect(dimming(stratum), findsNothing);
      t.apply(organic(2, 'Bacterial', 'Analyse'));
      await check(bacteriumFirst: false);
      expect(dimming(bacterium), findsOneWidget);
      expect(dimming(stratum), findsNothing);
      t.apply(codex(_tectonicasLime));
      await show(tester, t.survey);
      // The completed body dims the entire row, without dimming a signal twice.
      expect(dimming(bacterium), findsOneWidget);
      expect(dimming(find.text('Stratum Tectonicas - Lime')), findsOneWidget);
    });

    testWidgets('nothing yet, and German', (tester) async {
      await show(tester, const SystemSurvey());
      expect(find.byKey(const ValueKey('survey-empty')), findsOneWidget);
      TrLocale.language = 'de';
      final t = SurveyTracker()
        ..apply(ev('FSDJump', {'StarSystem': _sys, 'SystemAddress': _address}));
      await show(tester, t.survey);
      expect(find.text('Erkundungsscan ausstehend'), findsOneWidget);
      t.apply(
        ev('FSSDiscoveryScan', {'BodyCount': 3, 'SystemAddress': _address}),
      );
      await show(tester, t.survey);
      expect(find.text('VSS-Scan unvollständig'), findsOneWidget);
      t.apply(scan(1, '$_sys 1', planet: 'Earthlike body'));
      await show(tester, t.survey);
      expect(find.text('Erdähnliche Welt'), findsOneWidget);
    });
  });
}
