import 'package:edna/colonisation/colony_stats.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/news/local_news.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/status/survey_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_info.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final map = SystemMap(
    name: 'Example',
    stations: [
      SystemStation.fromJson({
        'name': 'Alpha',
        'market_id': 1,
        'station_type': 'Dodec',
        'primary_port': 1,
      }),
      SystemStation.fromJson({
        'name': 'Beta',
        'market_id': 2,
        'station_type': 'Installation',
        'subtype': 'Communication',
      }),
      SystemStation.fromJson({
        'name': 'Gamma',
        'market_id': 3,
        'station_type': 'Outpost',
      }),
    ],
  );

  test('every editable classification has one set of effects', () {
    expect(facilityPoints.keys.toSet(), {
      for (final type in facilityLayouts.entries)
        for (final subtype in type.value.keys) (type.key, subtype),
    });
    for (final points in facilityPoints.values) {
      expect(points, hasLength(ColonyStat.values.length));
    }
  });

  test(
    'only classified stations count, with signed primary and secondary effects',
    () {
      final stats = ColonyStats(map.stations);
      expect(stats.total(ColonyStat.score), 18);
      expect(stats.total(ColonyStat.security), -4.7);
      expect(stats.total(ColonyStat.tech), 11.85);
      expect(stats.total(ColonyStat.development), 14);
      expect(stats.missing.single.name, 'Gamma');
    },
  );

  testWidgets('system information follows the viewed system and activity', (
    tester,
  ) async {
    final session = SessionStorage();
    final previous = session.localNews;
    addTearDown(() => session.localNews = previous);
    session.localNews = LocalNewsState(
      current: LocalBulletin(
        at: DateTime.utc(2026),
        system: 'Elsewhere',
        government: 'Wrong',
      ),
      history: [
        LocalBulletin(
          at: DateTime.utc(2026),
          system: map.name,
          population: 1234,
          government: 'Democracy',
          economy: 'High Tech',
          secondEconomy: 'Agriculture',
          security: 'High',
        ),
      ],
    );
    await tester.binding.setSurfaceSize(const Size(380, 550));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox())),
    );
    for (final colonising in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemInfoDialog(
              map: map,
              colonising: colonising,
              onClose: () {},
              onStation: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final value in [
        '1,234',
        'Democracy',
        'High Tech',
        'Agriculture',
        'High',
      ]) {
        expect(find.text(value), findsOneWidget);
      }
      expect(find.text('Wrong'), findsNothing);
      expect(
        find.byType(ColonyStatsPanel),
        colonising ? findsOneWidget : findsNothing,
      );
    }
  });

  testWidgets(
    'a contribution opens station details and keeps system totals open',
    (tester) async {
      final session = SessionStorage();
      final previous = session.localNews;
      addTearDown(() => session.localNews = previous);
      session.localNews = LocalNewsState(
        current: LocalBulletin(
          at: DateTime.utc(2026),
          system: map.name,
          population: 100,
        ),
      );
      await tester.binding.setSurfaceSize(const Size(1500, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SurveyView(
              survey: SystemSurvey(system: map.name),
              systemMap: map,
              colonising: true,
              exploration: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('system-info')));
      Finder inPanel(Type type, String text) =>
          find.descendant(of: find.byType(type), matching: find.text(text));
      final header = inPanel(SystemInfoDialog, 'EXAMPLE');
      final before = tester.getCenter(header);
      final drag = await tester.startGesture(
        before,
        kind: PointerDeviceKind.mouse,
      );
      // Multiple mouse samples arrive between rendered frames.
      for (var frame = 1; frame <= 5; frame++) {
        for (var sample = 0; sample < 10; sample++) {
          await drag.moveBy(const Offset(-3, 1));
        }
        await tester.pump();
        expect(
          tester.getCenter(header),
          before + Offset(-30.0 * frame, 10.0 * frame),
        );
      }
      await drag.up();
      await tester.pumpAndSettle();
      await tap(inPanel(ColonyStatsPanel, 'Security'));
      expect(inPanel(ColonyStatsPanel, '-5.6'), findsOneWidget);
      expect(inPanel(ColonyStatsPanel, 'Dodec'), findsNothing);
      final clear = tester.getCenter(header);
      await tap(inPanel(ColonyStatsPanel, 'Alpha'));
      expect(tester.getCenter(header), clear);
      expect(find.byType(SystemInfoDialog), findsOneWidget);
      expect(inPanel(ColonyStatsPanel, 'Beta'), findsOneWidget);
      await tap(inPanel(StationContributions, 'Security'));
      expect(
        inPanel(StationContributions, 'Primary Port penalty'),
        findsOneWidget,
      );
      expect(inPanel(StationContributions, '-3.6'), findsOneWidget);
      expect(inPanel(StationContributions, '-2'), findsOneWidget);
      await tap(inPanel(StationContributions, 'Security'));
      await tap(inPanel(StationContributions, 'System score'));
      expect(inPanel(StationContributions, '15'), findsOneWidget);
      expect(inPanel(StationContributions, 'Dodec'), findsNothing);
      final development = inPanel(StationContributions, 'Development level');
      await tester.ensureVisible(development);
      await tester.pumpAndSettle();
      await tap(development);
      expect(inPanel(StationContributions, '14'), findsOneWidget);
      expect(inPanel(StationContributions, 'Dodec'), findsOneWidget);
      expect(inPanel(StationContributions, '9'), findsOneWidget);
      expect(
        inPanel(StationContributions, 'Primary Port bonus'),
        findsOneWidget,
      );
      expect(inPanel(StationContributions, '+5'), findsOneWidget);
      await tap(inPanel(ColonyStatsPanel, 'Beta'));
      expect(inPanel(StationContributions, '0.9'), findsOneWidget);

      expect(
        find.descendant(
          of: find.byType(StationContributions),
          matching: find.byIcon(Icons.expand_more),
        ),
        findsNothing,
      );
      final details = find.byKey(const ValueKey('orbit-body-details'));
      final close = find.descendant(
        of: details,
        matching: find.byIcon(Icons.close),
      );
      await tap(close);
      await tester.drag(header, const Offset(350, 0));
      await tester.pumpAndSettle();
      final preferred = tester.getCenter(header);
      await tester.tap(inPanel(ColonyStatsPanel, 'Alpha'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final moving = tester.getCenter(header);
      expect(moving.dx, lessThan(preferred.dx));
      expect(moving.dy, preferred.dy);
      final surface = find
          .descendant(
            of: find.byType(SystemInfoDialog),
            matching: find.byType(Material),
          )
          .first;
      double gap() =>
          tester.getTopLeft(details).dx - tester.getTopRight(surface).dx;
      expect(gap(), closeTo(10, 0.01));
      await tester.pumpAndSettle();
      expect(tester.getCenter(header).dx, lessThan(moving.dx));
      expect(gap(), closeTo(10, 0.01));
      await tap(close);
      expect(tester.getCenter(header), preferred);
      await tester.binding.setSurfaceSize(const Size(850, 900));
      await tester.pumpAndSettle();
      await tap(inPanel(ColonyStatsPanel, 'Alpha'));
      expect(gap(), closeTo(10, 0.01));
    },
  );
}
