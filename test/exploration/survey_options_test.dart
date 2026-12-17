import 'package:edna/app_settings.dart';
import 'package:edna/exploration/geo_prediction.dart';
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_options.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

void main() {
  test('geology matches selected predictions and confirmed features', () {
    const body = SurveyBody(id: 1, name: 'Test 1', geo: 1);
    const source = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      subType: 'Rocky ice body',
      volcanism: 'Minor water magma volcanism',
    );
    const defaults = SurveyOptions();
    expect(defaults.includes(BodyInterest.geological), isFalse);
    expect(GeoFeature.values.every(defaults.includesGeo), isTrue);
    expect(body.interesting(defaults, source: source), isFalse);
    final all = defaults.withInterest(BodyInterest.geological, true);
    expect(body.interesting(all), isTrue);
    expect(body.copyWith(geo: 0).interesting(all, source: source), isFalse);

    final filtered = all.withGeo(GeoFeature.waterIceFumarole, false);
    expect(body.interesting(filtered), isFalse);
    expect(body.interesting(filtered, source: source), isFalse);
    expect(body.copyWith(terraformable: true).interesting(filtered), isTrue);
    final confirmed = body.copyWith(
      geologicalFeatures: {
        GeoFeature.ironSpout.entry.symbol: 'Lavafontäne (Eisenmagma)',
      },
    );
    expect(confirmed.interesting(filtered, source: source), isTrue);
    expect(
      confirmed.interesting(
        filtered.withGeo(GeoFeature.ironSpout, false),
        source: source,
      ),
      isFalse,
    );
    expect(confirmed.copyWith(geo: 0).interesting(filtered), isTrue);
    expect(
      filtered.withGeo(GeoFeature.waterIceFumarole, true).toJson(),
      all.toJson(),
    );
    expect(
      SurveyOptions.fromJson(filtered.toJson()).disabledGeo,
      filtered.disabledGeo,
    );
  });

  test('star type preferences apply to both journal and catalogue names', () {
    const defaults = SurveyOptions();
    for (final (journal, catalogue, type) in [
      ('N', 'Neutron Star', StarInterest.neutron),
      ('H', 'Black Hole', StarInterest.blackHole),
      (
        'SupermassiveBlackHole',
        'Supermassive Black Hole',
        StarInterest.supermassive,
      ),
      ('WC', 'Wolf-Rayet C Star', StarInterest.wolfRayet),
      ('CN', 'CN Star', StarInterest.carbon),
      ('MS', 'MS-type Star', StarInterest.ms),
      ('M_RedSuperGiant', 'M (Red super giant) Star', StarInterest.supergiant),
      ('M_RedGiant', 'M (Red giant) Star', StarInterest.giant),
      ('DAB', 'White Dwarf (DAB) Star', StarInterest.whiteDwarf),
      ('M', 'M (Red dwarf) Star', StarInterest.classM),
    ]) {
      for (final name in [starClassName(journal), catalogue]) {
        expect(StarInterest.fromSubType(name), type);
        final body = SurveyBody(
          id: 1,
          name: 'Test A',
          star: true,
          subType: name,
        );
        expect(body.interesting(defaults), type.initiallyEnabled);
        expect(body.interesting(defaults.withStar(type, true)), isTrue);
        expect(body.interesting(defaults.withStar(type, false)), isFalse);
      }
    }
    expect(StarInterest.fromSubType(null), isNull);
    expect(StarInterest.fromSubType('Unknown'), isNull);
  });

  test(
    'a stellar contact qualifies both stars independently of type filters',
    () {
      final map = SystemMap(
        name: 'Test',
        bodies: [
          for (final id in [1, 2])
            SystemBody.fromScan({
              'BodyID': id,
              'BodyName': 'Test $id',
              'StarType': 'M',
              'Radius': 100000000,
              'Parents': [
                {'Null': 0},
              ],
              'SemiMajorAxis': 99000000,
              'OrbitalPeriod': 18000,
              'Eccentricity': 0,
            })!,
        ],
      );
      final off = const SurveyOptions().withInterest(BodyInterest.stars, false);
      List<SurveyBody> matches(SurveyOptions options) => const SystemSurvey(
        system: 'Test',
      ).withMapTargets(map, options: options).interestingBodies(options);
      final contact = matches(off);
      expect(contact.map((b) => b.id), [1, 2]);
      expect(
        contact.every(
          (b) => b.star && b.curiosities.single.kind == CuriosityKind.contact,
        ),
        isTrue,
      );
      expect(
        matches(off.withCuriosities(disabled: {CuriosityKind.contact})),
        isEmpty,
      );
      expect(matches(off.withCuriosities(enabled: false)), isEmpty);
    },
  );

  test('individual interests are independent and require evidence', () {
    const defaults = SurveyOptions();
    const planet = SurveyBody(id: 1, name: 'Test 1');
    for (final (type, criterion) in [
      ('Earthlike body', BodyInterest.earthLike),
      ('Earth-like world', BodyInterest.earthLike),
      ('Water world', BodyInterest.water),
      ('Ammonia world', BodyInterest.ammonia),
    ]) {
      final body = planet.copyWith(subType: type);
      final off = defaults.withInterest(criterion, false);
      expect(body.interesting(defaults), isTrue);
      expect(body.interesting(off), isFalse);
      expect(body.copyWith(terraformable: true).interesting(off), isTrue);
      expect(
        body
            .copyWith(terraformable: true)
            .interesting(off.withInterest(BodyInterest.terraformable, false)),
        isFalse,
      );
    }
    final first = defaults.withInterest(BodyInterest.firstToMap, true);
    expect(planet.interesting(first), isFalse);
    expect(planet.copyWith(wasMapped: true).interesting(first), isFalse);
    final fresh = planet.copyWith(wasMapped: false);
    expect(fresh.interesting(defaults), isFalse);
    expect(fresh.interesting(first), isTrue);
    expect(fresh.copyWith(mapped: true).interesting(first), isTrue);
    expect(fresh.copyWith(star: true).interesting(first), isFalse);
    final site = planet.copyWith(
      surfaceSignals: const [SurveySurfaceSignal(type: 'guardian', count: 1)],
    );
    expect(site.interesting(defaults), isTrue);
    expect(
      site.interesting(
        defaults.withInterest(BodyInterest.surfaceSignals, false),
      ),
      isFalse,
    );
    final bio = planet.copyWith(bio: 1);
    expect(bio.interesting(defaults), isTrue);
    expect(bio.interesting(defaults.withMinimumBioValue(1)), isTrue);
    expect(
      bio.interesting(
        defaults.withInterest(BodyInterest.biological, false),
        bioSignalValues: const [20000000],
      ),
      isFalse,
    );
  });

  test('only matching predictions and identified species cover signals', () {
    const options = SurveyOptions(minimumBioValue: 30000000);
    const body = SurveyBody(
      id: 1,
      name: 'Test 1',
      bio: 2,
      predictedSpecies: ['Bacterium Volu', 'Bacterium Vesicula'],
    );
    expect(body.unpredictedBioSignals, 1);
    final mapped = body.copyWith(
      generaKnown: true,
      genuses: const [
        SurveyGenus(id: 'Bacterial', name: 'Bacterium'),
        SurveyGenus(id: 'Stratum', name: 'Stratum'),
      ],
    );
    expect(mapped.unpredictedBioSignals, 1);
    expect(
      mapped.interesting(options, bioSignalValues: const [7774700, 19010800]),
      isTrue,
    );
    final identified = mapped.copyWith(
      genuses: [
        mapped.genuses.first,
        const SurveyGenus(
          id: 'Stratum',
          name: 'Stratum',
          symbol: r'$Codex_Ent_Stratum_07_Name;',
        ),
      ],
    );
    expect(identified.unpredictedBioSignals, 0);
    expect(
      identified.interesting(
        options,
        bioSignalValues: const [7774700, 19010800],
      ),
      isFalse,
    );
  });

  test(
    'each signal contributes one maximum until its species is confirmed',
    () {
      const body = SurveyBody(
        id: 1,
        name: 'Test 1',
        bio: 2,
        predictedSpecies: [
          'Bacterium Volu',
          'Bacterium Cerbrus',
          'Stratum Tectonicas',
        ],
      );
      const options = SurveyOptions(
        minimumBioSignalValue: 7000000,
        minimumBioValue: 20000000,
      );
      bool included(SurveyBody planet) {
        final survey = SystemSurvey(system: 'Test', bodies: [planet]);
        final value = SurveyPayout.estimate(survey);
        return survey
            .interestingBodies(
              options,
              bioSignalValues: (id) => value.bioByBody[id]?.signalMaxima,
            )
            .isNotEmpty;
      }

      expect(included(body), isTrue);
      expect(included(body.copyWith(bio: 1)), isFalse);
      final mapped = body.copyWith(
        generaKnown: true,
        genuses: const [
          SurveyGenus(id: 'Bacterial', name: 'Bacterium'),
          SurveyGenus(id: 'Stratum', name: 'Stratum'),
        ],
      );
      expect(included(mapped), isTrue);
      final confirmed = mapped.copyWith(
        genuses: [
          const SurveyGenus(
            id: 'Bacterial',
            name: 'Bacterium',
            symbol: r'$Codex_Ent_Bacterial_12_Name;',
          ),
          mapped.genuses.last,
        ],
      );
      // Both species together still pay over 20 M, but only Stratum qualifies.
      expect(included(confirmed), isFalse);
      expect(included(confirmed.copyWith(terraformable: true)), isTrue);
      final survey = SystemSurvey(system: 'Test', bodies: [confirmed]);
      expect(
        SurveyPayout.estimate(survey).bioByBody[1]?.high,
        19010800 + 1689800,
      );
    },
  );

  test('invalid settings leave the corresponding defaults intact', () {
    final options = SurveyOptions.fromJson({
      'water': 'true',
      'disabledGeo': [0, null, 'invalid'],
      'ammonia': false,
      'minimumBioValue': -5,
      'minimumBioSignalValue': 5.5,
      'disabled': ['unknown', 'crossing'],
      'thresholds': {
        'eccentric': 1,
        'nestedMoon': 2.5,
        'sideways': 91,
        'tiny': -5,
        'giantSky': 40,
      },
    });
    final limits = options.curiosities;
    expect(options.includes(BodyInterest.water), isTrue);
    expect(options.disabledGeo, isEmpty);
    expect(options.includes(BodyInterest.ammonia), isFalse);
    expect(options.minimumBioValue, 0);
    expect(options.minimumBioSignalValue, 0);
    expect(limits.disabled, {CuriosityKind.crossing});
    expect(limits.thresholds, {CuriosityKind.giantSky: 40.0});
    expect(options.toJson(), SurveyOptions.fromJson(options.toJson()).toJson());
  });

  Future<void> show(
    WidgetTester tester,
    SystemSurvey survey, {
    SystemMap? map,
  }) async {
    mockPreferences();
    await EdnaAppSettings().initialize();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: SurveyView(survey: survey, systemMap: map),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final button = find.byTooltip('Exploration options');
  final menu = find.byKey(const ValueKey('survey-options-main'));
  final submenu = find.byKey(const ValueKey('survey-options-submenu'));
  final mapping = find.byKey(const ValueKey('survey-map'));
  Future<void> toggle(
    WidgetTester tester,
    String label, {
    Finder? inMenu,
  }) async {
    final item = find.descendant(
      of: inMenu ?? menu,
      matching: find.text(label),
    );
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  void expectAboveButton(WidgetTester tester) {
    final anchor = tester.getRect(button);
    final popup = tester.getRect(menu);
    expect(anchor.center.dx, inInclusiveRange(popup.left, popup.right));
    expect(anchor.top - popup.bottom, inInclusiveRange(0, anchor.height));
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
    expectAboveButton(tester);
    expect(submenu, findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(
      find.descendant(of: menu, matching: find.byIcon(Icons.chevron_right)),
      findsNWidgets(4),
    );
  }

  Future<void> browse(WidgetTester tester, String category) async {
    final arrow = find.byTooltip('Options for $category');
    await tester.ensureVisible(arrow);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: submenu, matching: find.text(category.toUpperCase())),
      findsOneWidget,
    );
  }

  Future<void> setLimit<T extends Object>(
    WidgetTester tester,
    T kind,
    String text,
  ) async {
    final field = find.descendant(
      of: find.byKey(ValueKey(kind)),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('geology filters the list but keeps all predictions visible', (
    tester,
  ) async {
    await show(
      tester,
      const SystemSurvey(
        system: 'Test',
        address: 42,
        honked: true,
        bodyCount: 1,
        bodies: [
          SurveyBody(
            id: 1,
            name: 'Test 1',
            scanned: true,
            wasMapped: false,
            geo: 3,
          ),
        ],
      ),
      map: const SystemMap(
        name: 'Test',
        address: 42,
        bodies: [
          SystemBody(
            id: 1,
            name: 'Test 1',
            kind: BodyKind.planet,
            subType: 'Rocky body',
            volcanism: 'metallic magma volcanism',
            landable: true,
          ),
        ],
      ),
    );
    expect(mapping, findsNothing);
    await open(tester);
    await browse(tester, 'Geological signals');
    for (final feature in GeoFeature.values) {
      expect(
        find.descendant(of: submenu, matching: find.text(feature.entry.name)),
        findsOneWidget,
      );
    }
    await toggle(tester, 'Sulphur Dioxide Fumarole', inMenu: submenu);
    expect(mapping, findsNothing);
    await toggle(tester, 'Geological signals');
    expect(mapping, findsOneWidget);
    await toggle(tester, 'Sulphur Dioxide Gas Vent', inMenu: submenu);
    expect(mapping, findsOneWidget);
    await toggle(tester, 'Iron Magma Lava Spout', inMenu: submenu);
    expect(mapping, findsNothing);
    await toggle(tester, 'Geological signals');
    await toggle(tester, 'Geological signals');
    expect(mapping, findsNothing);
    await toggle(tester, 'Iron Magma Lava Spout', inMenu: submenu);
    expect(mapping, findsOneWidget);
    expect(EdnaAppSettings().surveyOptions.disabledGeo, {
      GeoFeature.sulphurFumarole,
      GeoFeature.sulphurVent,
    });
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    const features = [
      'Sulphur Dioxide Fumarole',
      'Sulphur Dioxide Gas Vent',
      'Iron Magma Lava Spout',
    ];
    final tag = find.text('3 geo');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(tag));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('GEOLOGICAL SIGNALS'), findsOneWidget);
    expect(find.text('Predicted from body data'), findsOneWidget);
    for (final feature in features) {
      expect(find.text(feature), findsOneWidget);
    }
    await mouse.removePointer();
    await tester.tap(tag);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text(features.join('\n')), findsOneWidget);
  });

  testWidgets(
    'Stars remembers the selected types and counts a scan as complete',
    (tester) async {
      await show(
        tester,
        const SystemSurvey(
          system: 'Test',
          honked: true,
          bodyCount: 3,
          bodies: [
            SurveyBody(
              id: 1,
              name: 'Test A',
              star: true,
              scanned: true,
              subType: 'Neutron Star',
              wasMapped: false,
              scanValue: 23000,
            ),
            SurveyBody(
              id: 3,
              name: 'Test C',
              star: true,
              scanned: true,
              subType: 'G (White-Yellow) Star',
            ),
          ],
        ),
        map: const SystemMap(
          name: 'Test',
          bodies: [
            SystemBody(
              id: 2,
              name: 'Test B',
              kind: BodyKind.star,
              subType: 'Black Hole',
              knownToEdsm: true,
            ),
          ],
        ),
      );
      final neutron = find.byKey(const ValueKey('survey-map-1'));
      final hole = find.byKey(const ValueKey('survey-map-2'));
      final sun = find.byKey(const ValueKey('survey-map-3'));
      expect(
        tester.getTopLeft(hole).dy,
        lessThan(tester.getTopLeft(neutron).dy),
      );
      expect(
        find.descendant(of: neutron, matching: find.byIcon(Icons.check_circle)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: neutron, matching: find.text('≈ 23,000 CR')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: mapping, matching: find.text('1 / 2')),
        findsOneWidget,
      );
      expect(find.text('First to map'), findsNothing);
      expect(sun, findsNothing);
      await open(tester);
      await browse(tester, 'Stars');
      await toggle(tester, 'Neutron star', inMenu: submenu);
      expect(neutron, findsNothing);
      await toggle(tester, 'Class G', inMenu: submenu);
      expect(sun, findsOneWidget);
      await toggle(tester, 'Stars');
      expect(mapping, findsNothing);
      await toggle(tester, 'Stars');
      expect(hole, findsOneWidget);
      expect(sun, findsOneWidget);
      expect(neutron, findsNothing);
      await tester.tap(find.byTooltip('Reset to defaults'));
      await tester.pumpAndSettle();
      expect(neutron, findsOneWidget);
      expect(sun, findsNothing);
    },
  );

  testWidgets(
    'signal and body minimums filter only the interesting bodies list',
    (tester) async {
      await show(
        tester,
        const SystemSurvey(
          system: 'Test',
          honked: true,
          bodyCount: 1,
          bodies: [
            SurveyBody(
              id: 1,
              name: 'Test 1',
              scanned: true,
              bio: 2,
              predictedSpecies: ['Bacterium Volu', 'Stratum Tectonicas'],
            ),
          ],
        ),
      );
      await open(tester);
      await browse(tester, 'Biological signals');
      expect(
        tester.getRect(submenu).left,
        greaterThan(tester.getRect(menu).right),
      );
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text('Minimum predicted value per signal'), findsOneWidget);
      await setLimit(tester, BodyInterest.biological, '26785500');
      expect(mapping, findsOneWidget);
      await setLimit(tester, BodyInterest.biological, '26.785.501');
      expect(mapping, findsNothing);
      await setLimit(tester, BodyInterest.biological, '20000000');
      await setLimit(tester, 'minimumBioSignalValue', '7,774,700');
      expect(mapping, findsOneWidget);
      await setLimit(tester, 'minimumBioSignalValue', '7,774,701');
      expect(mapping, findsNothing);
      await setLimit(tester, BodyInterest.biological, '0');
      expect(mapping, findsOneWidget);
      await setLimit(tester, 'minimumBioSignalValue', '19,010,801');
      expect(mapping, findsNothing);
      expectAboveButton(tester);
      expect(find.byKey(const ValueKey('survey-bio-1')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(submenu, findsNothing);
      expect(menu, findsOneWidget);
      await tester.tap(find.byTooltip('Reset to defaults'));
      await tester.pumpAndSettle();
      expect(mapping, findsOneWidget);
      expect(EdnaAppSettings().surveyOptions.isDefault, isTrue);
      await toggle(tester, 'Biological signals');
      expect(mapping, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      await tester.tap(find.byTooltip('Orrery'));
      await tester.pumpAndSettle();
      await open(tester);
      await toggle(tester, 'Biological signals');
      expect(mapping, findsOneWidget);
    },
  );

  testWidgets('incomplete bio predictions bypass the price floor', (
    tester,
  ) async {
    await show(
      tester,
      const SystemSurvey(
        system: 'Test',
        honked: true,
        bodyCount: 2,
        bodies: [
          SurveyBody(
            id: 1,
            name: 'Test 1',
            scanned: true,
            bio: 2,
            predictedSpecies: ['Bacterium Volu'],
          ),
          SurveyBody(id: 2, name: 'Test 2', scanned: true, bio: 2),
        ],
      ),
    );
    await open(tester);
    await browse(tester, 'Biological signals');
    await setLimit(tester, 'minimumBioSignalValue', '30000000');
    await setLimit(tester, BodyInterest.biological, '30000000');
    for (final (id, message) in [
      (1, '1 signal could not be predicted'),
      (2, '2 signals could not be predicted'),
    ]) {
      expect(find.byKey(ValueKey('survey-map-$id')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('survey-bio-$id')),
          matching: find.text(message),
        ),
        findsOneWidget,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await toggle(tester, 'Biological signals');
    expect(mapping, findsNothing);
  });

  testWidgets(
    'changing thresholds refreshes interesting bodies in the same system',
    (tester) async {
      await show(
        tester,
        const SystemSurvey(
          system: 'Test',
          honked: true,
          bodyCount: 1,
          bodies: [
            SurveyBody(id: 1, name: 'Test 1', scanned: true, wasMapped: false),
          ],
        ),
        map: const SystemMap(
          name: 'Test',
          bodies: [
            SystemBody(
              id: 1,
              name: 'Test 1',
              kind: BodyKind.planet,
              eccentricity: .85,
            ),
          ],
        ),
      );
      expect(mapping, findsNothing);
      await open(tester);
      await browse(tester, 'Astronomical curiosities');
      expect(
        tester.getRect(submenu).left,
        greaterThan(tester.getRect(menu).right),
      );
      final adjustable = CuriosityKind.values.where(
        (kind) => kind.defaultThreshold != null,
      );
      expect(find.byType(TextField), findsNWidgets(adjustable.length));
      expect(find.text('Highly eccentric orbit (Landable)'), findsOneWidget);
      await setLimit(tester, CuriosityKind.eccentricLandable, '0.8');
      expect(mapping, findsNothing);
      await setLimit(tester, CuriosityKind.eccentric, '0,85');
      expect(mapping, findsOneWidget);
      await setLimit(tester, CuriosityKind.eccentric, '1.2');
      expect(
        EdnaAppSettings().surveyOptions.curiosities.limit(
          CuriosityKind.eccentric,
        ),
        .85,
      );
      await toggle(tester, 'Highly eccentric orbit', inMenu: submenu);
      expect(mapping, findsNothing);
      await toggle(tester, 'Highly eccentric orbit', inMenu: submenu);
      expect(mapping, findsOneWidget);
      await tester.tap(
        find.descendant(of: submenu, matching: find.byTooltip('Close')),
      );
      await tester.pumpAndSettle();
      expect(submenu, findsNothing);
      await toggle(tester, 'Astronomical curiosities');
      expect(mapping, findsNothing);
      await toggle(tester, 'First to map');
      expect(mapping, findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      final saved = EdnaAppSettings().surveyOptions;
      expect(saved.curiosities.enabled, isFalse);
      expect(saved.curiosities.limit(CuriosityKind.eccentric), .85);
      expect(saved.curiosities.limit(CuriosityKind.eccentricLandable), .8);
      expect(saved.includes(BodyInterest.firstToMap), isTrue);
    },
  );

  testWidgets('a narrow display shows one menu at a time', (tester) async {
    await show(
      tester,
      const SystemSurvey(
        system: 'Test',
        honked: true,
        bodyCount: 1,
        bodies: [SurveyBody(id: 1, name: 'Test 1', scanned: true)],
      ),
    );
    tester.view.physicalSize = const Size(360, 580);
    await tester.pumpAndSettle();
    await open(tester);
    await browse(tester, 'Astronomical curiosities');
    expect(menu, findsNothing);
    expect(tester.getRect(submenu).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(submenu).right, lessThanOrEqualTo(360));
    await tester.tap(
      find.descendant(of: submenu, matching: find.byIcon(Icons.arrow_back)),
    );
    await tester.pumpAndSettle();
    expect(submenu, findsNothing);
    expectAboveButton(tester);
    await browse(tester, 'Biological signals');
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(submenu, findsNothing);
  });
}
