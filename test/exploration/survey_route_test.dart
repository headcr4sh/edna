import 'package:edna/exploration/survey_options.dart';
import 'package:edna/exploration/survey_route.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _star = SystemBody(
  id: 0,
  name: 'Test A',
  kind: BodyKind.star,
  isMainStar: true,
);
final _epoch = DateTime.utc(2026);

SystemBody _planet(int id, double x, {int? parent, double period = 10000}) =>
    SystemBody(
      id: id,
      name: parent == null ? 'Test A $id' : 'Test A $parent a',
      kind: BodyKind.planet,
      parents: [
        if (parent != null) BodyParent('Planet', parent),
        const BodyParent('Star', 0),
      ],
      semiMajorAxisAu: x.abs(),
      orbitalPeriodDays: period,
      eccentricity: 0,
      orbitalInclination: 0,
      ascendingNode: 0,
      argumentOfPeriapsis: 0,
      anomalyEpoch: _epoch,
      meanAnomaly: x < 0 ? 180 : 0,
    );

List<int?> _ids(List<SystemBody> stops) => stops.map((b) => b.id).toList();

void main() {
  test('uses the moving 3D positions and a free end, not nearest first', () {
    final targets = [_planet(1, 9), _planet(2, 1), _planet(3, -2, period: 1)];
    final map = SystemMap(name: 'Test', bodies: [_star, ...targets]);
    final route = SurveyRoute(map, null, targets);
    // Visiting the closest planet first would take 15 AU instead of 13.
    expect(_ids(route.at(_epoch)), [0, 3, 2, 1]);
    expect(_ids(route.at(_epoch.add(const Duration(hours: 12)))), [0, 2, 3, 1]);
  });

  test('a mapped moon can start a route without being a target', () {
    final pending = [_planet(1, 1), _planet(2, 4)];
    final moon = _planet(4, .01, parent: 3);
    final map = SystemMap(
      name: 'Test',
      bodies: [_star, ...pending, _planet(3, 5), moon],
    );
    expect(_ids(SurveyRoute(map, null, pending).at(_epoch)), [0, 1, 2]);
    expect(_ids(SurveyRoute(map, 4, pending).at(_epoch)), [4, 2, 1]);
  });

  test('large lists visit every target once and flag an unproven route', () {
    for (final n in [20, 45]) {
      final pending = [for (var i = n; i > 0; i--) _planet(i, i.toDouble())];
      final map = SystemMap(name: 'Test', bodies: [_star, ...pending]);
      final route = SurveyRoute(map, null, pending);
      expect(_ids(route.at(_epoch)), [for (var i = 0; i <= n; i++) i]);
      expect(route.approximate, n == 45);
    }
  });

  test('an undated orbit cannot be connected to the arrival star', () {
    const undated = SystemBody(
      id: 1,
      name: 'Test A 1',
      kind: BodyKind.planet,
      parents: [BodyParent('Star', 0)],
      semiMajorAxisAu: 1,
      eccentricity: 0,
      orbitalInclination: 0,
      argumentOfPeriapsis: 0,
    );
    final other = _planet(2, 2);
    final map = SystemMap(name: 'Test', bodies: [_star, undated, other]);
    expect(_ids(SurveyRoute(map, null, [undated, other]).at(_epoch)), [0, 2]);
    expect(SurveyRoute(map, 1, [other]).at(_epoch), isEmpty);
  });

  test(
    'sorting is a local Explore preference with natural name order by default',
    () {
      const options = SurveyOptions();
      expect(options.sort, SurveySort.name);
      for (final sort in SurveySort.values) {
        final saved = options.withSort(sort).withMinimumBioValue(1).toJson();
        expect(SurveyOptions.fromJson(saved).sort, sort);
      }
      expect(SurveyOptions.fromJson({'sort': 'invalid'}).sort, SurveySort.name);
    },
  );

  testWidgets(
    'the icons reorder open targets and show that route only in the Orrery',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final map = SystemMap(
        name: 'Test',
        bodies: [
          _star,
          _planet(1, 9),
          _planet(2, 1),
          _planet(3, -2),
          _planet(4, 6),
          const SystemBody(id: 5, name: 'Test A 5', kind: BodyKind.planet),
        ],
      );
      Future<void> show({int? mapped}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SurveyView(
              systemMap: map,
              survey: SystemSurvey(
                system: 'Test',
                honked: true,
                lastMappedBodyId: mapped,
                bodies: [
                  for (final id in [11, 5, 3, 2, 9, 1, 4])
                    SurveyBody(
                      id: id,
                      name: 'Test A $id',
                      scanned: true,
                      mapped: id > 5 || id == mapped,
                      subType: 'Water world',
                      mapValue: id * 1000,
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      void expectOrder(List<int> ids) {
        final ys = [
          for (final id in ids)
            tester.getTopLeft(find.byKey(ValueKey('survey-map-$id'))).dy,
        ];
        expect(ys, orderedEquals([...ys]..sort()));
      }

      Future<void> tap(String tooltip) async {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
      }

      OrreryScene scene() =>
          tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is OrreryScene,
                    ),
                  )
                  .painter!
              as OrreryScene;

      await show();
      expectOrder([1, 2, 3, 4, 5, 9, 11]);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.sort_by_alpha)).color,
        Colors.white,
      );
      await tap('Sort by estimated value');
      expectOrder([5, 4, 3, 2, 1, 9, 11]);
      await tap('Sort by flight route');
      expectOrder([3, 2, 4, 1, 5, 9, 11]);
      expect(
        _ids(
          tester.widget<SystemOrbits>(find.byType(SystemOrbits)).flightRoute,
        ),
        [0, 3, 2, 4, 1],
      );
      await tap('Orrery');
      expect(_ids(scene().flightRoute), [0, 3, 2, 4, 1]);
      final canvas = TestRecordingCanvas();
      scene().paint(canvas, scene().view.size);
      expect(
        canvas.invocations.where(
          (call) => call.invocation.memberName == #drawLine,
        ),
        isNotEmpty,
      );
      await show(mapped: 4);
      expectOrder([1, 2, 3, 5, 4, 9, 11]);
      expect(_ids(scene().flightRoute), [4, 1, 2, 3]);
      await tap('Sort by name');
      expect(scene().flightRoute, isEmpty);
      expectOrder([1, 2, 3, 5, 4, 9, 11]);
    },
  );
}
