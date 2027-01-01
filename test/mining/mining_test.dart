import 'package:edna/feed/feed_tracker.dart';
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/mining/mining_panels.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(
  final String event,
  final String at, [
  final Map<String, dynamic> f = const {},
]) => {'timestamp': '2030-01-01T$at:00Z', 'event': event, ...f};

final prospect = ev('ProspectedAsteroid', '10:01', {
  'Materials': [
    {'Name': 'Bauxite', 'Proportion': 12.5},
    {'Name': 'painite', 'Name_Localised': 'Painite', 'Proportion': 30.25},
  ],
  'MotherlodeMaterial': 'LowTemperatureDiamond',
  'MotherlodeMaterial_Localised': 'Low Temperature Diamonds',
  'Content': r'$AsteroidMaterialContent_High;',
  'Content_Localised': 'Material Content: High',
  'Remaining': 100.0,
});

void main() {
  test('prospects, limpets, refining and tons per hour', () {
    final t = MiningTracker();
    t
      ..apply(ev('LaunchDrone', '10:00', {'Type': 'Prospector'}))
      ..apply(prospect)
      ..apply(ev('LaunchDrone', '10:02', {'Type': 'Collection'}))
      ..apply(ev('AsteroidCracked', '10:03', {'Body': 'Ring A'}));
    for (var i = 0; i < 6; i++) {
      t.apply(
        ev('MiningRefined', '10:${(10 + i * 2).toString().padLeft(2, '0')}', {
          'Type': r'$painite_name;',
          'Type_Localised': 'Painite',
        }),
      );
    }
    t.apply(ev('MiningRefined', '10:30', {'Type': r'$bauxite_name;'}));
    final s = t.session;
    expect(s.prospectors, 1);
    expect(s.collectors, 1);
    expect(s.prospected, 1);
    expect(s.cracked, 1);
    expect(s.refined, {'Painite': 6, 'Bauxite': 1});
    expect(s.totalRefined, 7);
    // 7 t in the half hour from the first limpet to the last ton.
    expect(s.tonsPerHour, closeTo(14, 0.001));
    final p = s.lastProspect!;
    expect(p.materials.first.name, 'Painite');
    expect(p.materials.last.name, 'Bauxite');
    expect(p.content, AsteroidContent.high);
    expect(p.motherlode, 'Low Temperature Diamonds');

    expect(
      MiningSession.tryFromJson(s.toJson())!.toJson(),
      s.toJson(),
      reason: 'the trip to clients',
    );
    expect(t.apply(ev('LoadGame', '12:00')), isTrue);
    expect(t.session.isEmpty, isTrue);
  });

  test('no rate before five minutes of mining', () {
    final t = MiningTracker()
      ..apply(ev('MiningRefined', '10:00', {'Type': 'Gold'}))
      ..apply(ev('MiningRefined', '10:02', {'Type': 'Gold'}));
    expect(t.session.tonsPerHour, isNull);
  });

  test('a motherlode is news', () {
    final feed = FeedTracker();
    expect(feed.apply(prospect), isTrue);
    expect(feed.entries.last.kind, 'motherlode');
    expect(feed.entries.last.args['material'], 'Low Temperature Diamonds');
    expect(
      feed.apply(
        {...prospect}
          ..remove('MotherlodeMaterial_Localised')
          ..remove('MotherlodeMaterial'),
      ),
      isFalse,
    );
  });

  testWidgets('the prospector result highlights chosen materials', (
    tester,
  ) async {
    final t = MiningTracker()..apply(prospect);
    final toggled = <String>[];
    Future<void> show(final Set<String> highlights) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProspectorList(
            prospect: t.session.lastProspect!,
            highlights: highlights,
            onToggleHighlight: toggled.add,
          ),
        ),
      ),
    );
    await show({});
    expect(find.byKey(const ValueKey('mining-motherlode')), findsOneWidget);
    expect(find.text('30.3 %'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('mining-material-Painite')),
        matching: find.byIcon(Icons.star_border),
      ),
    );
    expect(toggled, ['Painite']);
    await show({'Platinum'});
    expect(find.byKey(const ValueKey('mining-no-hit')), findsOneWidget);
    await show({'Painite'});
    expect(find.byKey(const ValueKey('mining-no-hit')), findsNothing);
    expect(find.byIcon(Icons.star), findsOneWidget);
  });
}
