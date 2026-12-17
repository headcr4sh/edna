import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/exploration/geo_prediction.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/status/survey_tags.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _body = SurveyBody(id: 1, name: 'Test 1');

SystemBody _scan(Map<String, Object> fields) => SystemBody.fromScan({
  'BodyName': _body.name,
  'BodyID': _body.id,
  ...fields,
})!;

void main() {
  test('geology uses class, volcanism aliases and intensity', () {
    List<String> geo(String type, String volcanism) => [
      for (final feature in GeoFeature.predict(type, volcanism))
        feature.entry.name,
    ];
    expect(
      geo('Metal rich body', 'metallic magma volcanism'),
      unorderedEquals(['Sulphur Dioxide Fumarole', 'Sulphur Dioxide Gas Vent']),
    );
    expect(
      geo('Rocky body', 'minor metallic magma volcanism'),
      unorderedEquals([
        'Sulphur Dioxide Fumarole',
        'Sulphur Dioxide Gas Vent',
        'Iron Magma Lava Spout',
      ]),
    );
    expect(
      geo('High metal content body', 'major rocky magma volcanism'),
      unorderedEquals([
        'Sulphur Dioxide Fumarole',
        'Sulphur Dioxide Gas Vent',
        'Silicate Vapour Gas Vent',
        'Silicate Magma Lava Spout',
      ]),
    );
    expect(
      geo('Icy body', 'minor ammonia magma volcanism'),
      unorderedEquals(['Ammonia Ice Geyser', 'Ammonia Ice Fumarole']),
    );
    expect(geo('Rocky ice body', 'minor water magma volcanism'), [
      'Water Ice Fumarole',
    ]);
    expect(
      geo('Rocky ice world', 'Major Water Magma'),
      unorderedEquals([
        'Water Ice Geyser',
        'Water Ice Fumarole',
        'Water Gas Vent',
      ]),
    );
    expect(geo('Rocky body', 'No volcanism'), isEmpty);
  });

  test('DSS count does not hide other possible geological features', () {
    final source = _scan({
      'PlanetClass': 'Icy body',
      'Volcanism': 'carbon dioxide geysers volcanism',
    });
    final body = _body.copyWith(
      geo: 1,
      geologicalFeatures: {
        canonnCodex[1400259]!.symbol: 'Carbon Dioxide Ice Geyser',
      },
    );
    expect(_body.possibleGeology(source), isEmpty);
    expect(body.possibleGeology(source), [GeoFeature.carbonDioxideIceFumarole]);
  });

  testWidgets('a mapped body separates logged features from predictions', (
    tester,
  ) async {
    final scan = _scan({
      'PlanetClass': 'Icy body',
      'Volcanism': 'carbon dioxide geysers volcanism',
    });
    final tracker = SurveyTracker()
      ..apply({'event': 'SAAScanComplete', 'BodyID': 1})
      ..apply({
        'event': 'SAASignalsFound',
        'BodyID': 1,
        'Signals': [
          {'Type': r'$SAA_SignalType_Geological;', 'Count': 2},
        ],
        'Genuses': [],
      });
    Future<void> showTag() async {
      final body = tracker.survey.bodies.single;
      expect(body.mapped, isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: surveyTags(body, scan).single)),
        ),
      );
      await tester.pumpAndSettle();
    }

    await showTag();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(find.text('2 geo')));
    await tester.pumpAndSettle();
    expect(find.text('Codex logged'), findsNothing);
    expect(find.text('Predicted from body data'), findsOneWidget);

    tracker.apply({'event': 'CodexEntry', 'BodyID': 1, 'EntryID': 1400159});
    await showTag();
    final fumarole = find.text('Carbon Dioxide Ice Fumarole');
    final geyser = find.text('Carbon Dioxide Ice Geyser');
    expect(find.text('Codex logged'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    final split = tester.getCenter(find.text('Predicted from body data')).dy;
    expect(tester.getCenter(fumarole).dy, lessThan(split));
    expect(tester.getCenter(geyser).dy, greaterThan(split));

    tracker.apply({'event': 'CodexEntry', 'BodyID': 1, 'EntryID': 1400259});
    await showTag();
    expect(find.text('Predicted from body data'), findsNothing);
    expect(find.byIcon(Icons.check), findsNWidgets(2));
    expect(fumarole, findsOneWidget);
    expect(geyser, findsOneWidget);
    await mouse.removePointer();
    await tester.pumpAndSettle();
  });
}
