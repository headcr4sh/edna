import 'dart:convert';

import 'package:edna/data/remote_data.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/system_map/installations_panel.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

SystemStation _station(int id, String name, Map<String, dynamic> fields) =>
    SystemStation.fromJson({'name': name, 'market_id': id, ...fields});

const _star = SystemBody(
  name: 'Test A',
  kind: BodyKind.star,
  id: 0,
  solarRadii: 1,
);

final _stations = [
  _station(1, 'Tower', {'station_type': 'Installation'}),
  _station(2, 'Zenith', {'station_type': 'Outpost', 'station_body_id': 0}),
  _station(3, 'Enterprise', {
    'station_type': 'Orbis',
    'station_state': 'Construction',
    'parent_body_id': 0,
    'parent_source': 'ConstructionSite',
    'market_id': 123456789,
    'station_body_id': 42,
  }),
  _station(4, 'Base', {
    'station_type': 'Outpost',
    'parent_body_id': 6,
    'parent_name': 'Test A 5',
  }),
];

Widget _panel({
  List<SystemStation>? stations,
  List<SurveySystemSignal> carriers = const [],
  bool star = true,
}) => MaterialApp(
  theme: EdnaTheme.darkTheme,
  home: Scaffold(
    body: SystemBodiesPanel(
      carriers: carriers,
      map: SystemMap(
        name: 'Test',
        bodies: star ? const [_star] : const [],
        stations: stations ?? _stations,
      ),
    ),
  ),
);

void main() {
  test('station metadata travels with the map without adding discoveries', () {
    final map = SystemMap(
      name: 'Test',
      bodies: const [_star],
      stations: _stations,
    );
    final copy = SystemMap.tryFromJson(jsonDecode(jsonEncode(map.toJson())))!;
    expect(copy.knownBodies, 1);
    expect(copy.bodies, hasLength(1));
    expect(copy.stations, hasLength(4));
    expect(copy.stations[2].parentId, 0);
  });

  test('a legacy map cannot publish a name-only installation', () {
    final map = SystemMap.tryFromJson({
      'name': 'Test',
      'stations': [
        {'id': 1, 'name': 'Ghost', 'signal_type': 'Installation'},
        {'id': 2, 'name': 'Invalid', 'market_id': 0},
        {'id': 3, 'name': 'Port', 'market_id': 123},
      ],
    })!;
    expect(map.stations.single.name, 'Port');
  });

  test('group by facility type, leaving missing data unclassified', () {
    StationGroup group(String? type) =>
        _station(1, 'Example', {'station_type': type}).group;
    expect(group('AsteroidBase'), StationGroup.starports);
    expect(group('SurfaceStation'), StationGroup.other);
    expect(group('Dodec'), StationGroup.starports);
    expect(group('Outpost'), StationGroup.outposts);
    expect(group('Installation'), StationGroup.orbital);
    expect(group('CraterPort'), StationGroup.ports);
    expect(group('CraterOutpost'), StationGroup.ports);
    expect(group('OnFootSettlement'), StationGroup.settlements);
    expect(group(null), StationGroup.other);
  });

  testWidgets(
    'navigation symbols use the station type and settlement pad size',
    (tester) async {
      final stations = [
        _station(1, 'Dodec', {'station_type': 'Dodec'}),
        _station(2, 'Orbis', {'station_type': 'Orbis'}),
        _station(3, 'Outpost', {'station_type': 'Outpost'}),
        _station(4, 'Large', {
          'station_type': 'OnFootSettlement',
          'pads_large': 1,
        }),
        _station(5, 'Small', {
          'station_type': 'OnFootSettlement',
          'pads_large': 0,
        }),
        _station(6, 'Port', {'station_type': 'CraterPort'}),
        _station(7, 'Surface outpost', {'station_type': 'CraterOutpost'}),
        _station(8, 'Relay', {'station_type': 'Installation'}),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              for (final station in stations) StationGlyph(station, size: 20),
            ],
          ),
        ),
      );
      final icons = tester.widgetList<Icon>(find.byType(Icon));
      expect(icons.map((icon) => icon.icon), [
        IcarusIcons.dodecStarport,
        IcarusIcons.orbisStarport,
        IcarusIcons.outpost,
        IcarusIcons.planetaryPort,
        IcarusIcons.settlement,
        IcarusIcons.planetaryPortLarge,
        IcarusIcons.planetaryPortLarge,
      ]);
      expect(icons.every((icon) => icon.color == EdnaTheme.orange), isTrue);
      expect(
        find.descendant(
          of: find.byType(StationGlyph).last,
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('the system map only lists carriers from the current visit', (
    tester,
  ) async {
    Future<void> show(int address, {bool catalogue = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemMapView(
              map: SystemMap(
                name: 'Test',
                address: address,
                bodies: const [_star],
              ),
              survey: const SystemSurvey(
                system: 'Test',
                address: 42,
                systemSignals: [
                  SurveySystemSignal(
                    id: 'ABC-123',
                    kind: SystemSignalKind.fleetCarrier,
                  ),
                ],
              ),
              catalogueOnly: catalogue,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(42);
    expect(find.text('ABC-123'), findsOneWidget);
    await show(43);
    expect(find.byType(InstallationsPanel), findsNothing);
    await show(42, catalogue: true);
    expect(find.byType(InstallationsPanel), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('station edits prefill the name and require explicit deletion', (
    tester,
  ) async {
    final data = RemoteData.instance;
    final previous = data.remote;
    addTearDown(() => data.remote = previous);
    final edits = <Map<String, Object?>>[];
    data.remote = (kind, params) async {
      expect(kind, DataKind.editStation);
      edits.add(params);
      return true;
    };
    await tester.pumpWidget(_panel());
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).hitTestable());
      await tester.pumpAndSettle();
    }

    await tap('Base');
    await tap('Rename');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Base',
    );
    expect(tester.widget<TextField>(find.byType(TextField)).maxLength, isNull);
    final longName = 'New base ' * 20;
    await tester.enterText(find.byType(TextField), ' $longName');
    await tester.pumpAndSettle();
    await tap('Save');
    expect(find.byType(AlertDialog), findsNothing);
    await tap('Delete');
    await tap('Cancel');
    expect(edits, [
      {'marketId': 4, 'name': longName.trim()},
    ]);
    await tap('Delete');
    await tap('Delete');
    expect(edits.last, {'marketId': 4, 'delete': true});
    await tester.pumpWidget(const SizedBox());
  });

  test('squadron tags require a pipe in the displayed name', () {
    for (final (label, expected) in [
      ('EDEN', 'Eden'),
      ('CODEX OF EDEN', 'Codex Of Eden'),
    ]) {
      final signal = SurveySystemSignal(
        id: 'CODEX OF EDEN | SKSA',
        kind: SystemSignalKind.squadronCarrier,
        name: label,
      );
      expect(signal.carrierLabel, (name: expected, callsign: null));
    }
  });

  testWidgets(
    'carrier callsigns follow title-cased names in smaller grey text',
    (tester) async {
      final tracker = SurveySignalTracker();
      for (final (kind, label) in [
        ('FleetCarrier', 'THE BLODDY MARRY XZJ-4XZ'),
        ('SquadronCarrier', 'CODEX OF EDEN SERAPHIM | SKSA'),
      ]) {
        tracker.discover({'SignalType': kind, 'SignalName': label});
      }
      await tester.pumpWidget(_panel(carriers: tracker.destinations.toList()));
      await tester.pumpAndSettle();
      for (final (name, id) in [
        ('The Bloddy Marry', 'XZJ-4XZ'),
        ('Codex Of Eden Seraphim', 'SKSA'),
      ]) {
        final title = tester.widget<Text>(find.text('$name $id'));
        final line = title.textSpan! as TextSpan;
        final suffix = line.children!.last as TextSpan;
        expect(line.text, name);
        expect(suffix.text, id);
        expect(suffix.style!.color, EdnaTheme.textMediumEmphasis);
        expect(suffix.style!.fontSize, title.style!.fontSize! * .7);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('carrier categories follow stations in one scrolling list', (
    tester,
  ) async {
    Future<void> show(int ports, int carriers) async {
      await tester.pumpWidget(
        _panel(
          stations: [
            for (var i = 1; i <= ports; i++)
              _station(i, 'Port $i', {'station_type': 'Orbis'}),
          ],
          carriers: [
            for (var i = 1; i <= carriers; i++)
              SurveySystemSignal(
                id: 'Carrier $i',
                kind: i == 1
                    ? SystemSignalKind.squadronCarrier
                    : SystemSignalKind.fleetCarrier,
              ),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(0, 2);
    expect(find.byIcon(IcarusIcons.fleetCarrierLg), findsOneWidget);
    expect(find.byIcon(IcarusIcons.fleetCarrier), findsOneWidget);
    await show(1, 2);
    void checkColumns() {
      final port = find.descendant(
        of: find.byType(InstallationsPanel),
        matching: find.text('Port 1'),
      );
      final x = tester.getTopLeft(port).dx;
      final center = tester.getCenter(find.byType(StationGlyph)).dx;
      for (final (label, icon) in [
        ('Carrier 1', IcarusIcons.fleetCarrierLg),
        ('Carrier 2', IcarusIcons.fleetCarrier),
      ]) {
        expect(tester.getTopLeft(find.text(label)).dx, x);
        expect(tester.getCenter(find.byIcon(icon)).dx, center);
      }
    }

    checkColumns();
    await tester.tap(find.text('Port 1'));
    await tester.pumpAndSettle();
    checkColumns();
    await show(30, 30);
    expect(find.text('INSTALLATIONS'), findsNothing);
    expect(find.text('CARRIERS'), findsNothing);
    final squadron = tester.getTopLeft(find.text('SQUADRON CARRIERS')).dy;
    expect(squadron, greaterThan(tester.getTopLeft(find.text('Port 9')).dy));
    expect(
      squadron,
      lessThan(tester.getTopLeft(find.text('FLEET CARRIERS')).dy),
    );
    final scrolls = find.descendant(
      of: find.byType(InstallationsPanel),
      matching: find.byType(Scrollable),
    );
    final positions = tester
        .stateList<ScrollableState>(scrolls)
        .map((s) => s.position)
        .toList();
    expect(positions.length, 1);
    expect(positions.every((p) => p.maxScrollExtent > 0), isTrue);
    await tester.drag(scrolls.last, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(positions.last.pixels, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a full height list occupies its own column in both map modes', (
    tester,
  ) async {
    await tester.pumpWidget(_panel());
    await tester.pumpAndSettle();
    final list = find.byType(InstallationsPanel);
    final rect = tester.getRect(list);
    expect(rect.right, 800);
    expect(rect.height, 600);
    expect(tester.getRect(find.byType(SystemOrbits)).right, rect.left);
    for (final size in ['S', 'M', 'L']) {
      expect(find.text(size), findsNothing);
    }
    for (final (first, second) in [
      ('Enterprise', 'Base'),
      ('Base', 'Zenith'),
      ('Zenith', 'Tower'),
    ]) {
      expect(
        tester.getCenter(find.text(first)).dy,
        lessThan(tester.getCenter(find.text(second)).dy),
      );
    }
    await tester.tap(find.byIcon(Icons.blur_circular));
    await tester.pumpAndSettle();
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is OrreryScene,
    );
    final scene = tester.widget<CustomPaint>(canvas).painter! as OrreryScene;
    expect(scene.positions.keys.map((node) => node.body), [_star]);
    expect(tester.getRect(list), rect);
    await tester.tap(find.text('Base'));
    await tester.pumpAndSettle();
    expect(find.text('Test A 5'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('orbit-body-details'))).right,
      rect.left,
    );
    await tester.pumpWidget(_panel(stations: const []));
    await tester.pumpAndSettle();
    expect(list, findsNothing);
    expect(find.text('Test A 5'), findsNothing);
    expect(tester.getRect(find.byType(SystemOrbits)).right, 800);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the list fits its contents and keeps settlements together', (
    tester,
  ) async {
    final list = find.byType(InstallationsPanel);
    await tester.pumpWidget(_panel(stations: [_stations[1]]));
    await tester.pumpAndSettle();
    final compact = tester.getSize(list).width;
    await tester.pumpWidget(
      _panel(
        stations: [
          _station(1, 'Alpha', {
            'station_type': 'OnFootSettlement',
            'pads_small': 1,
          }),
          _station(2, 'Beta', {
            'station_type': 'OnFootSettlement',
            'pads_large': 1,
          }),
          _station(3, 'Gamma', {
            'station_type': 'OnFootSettlement',
            'pads_medium': 1,
          }),
          _station(
            4,
            'Long installation name that must wrap across several lines',
            {'station_type': 'Outpost'},
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final wide = tester.getSize(list).width;
    expect(wide, greaterThan(compact));
    expect(wide, lessThanOrEqualTo(800 * .38));
    expect(find.text('SETTLEMENTS'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Beta')).dy,
      lessThan(tester.getCenter(find.text('Gamma')).dy),
    );
    expect(
      tester.getCenter(find.text('Gamma')).dy,
      lessThan(tester.getCenter(find.text('Alpha')).dy),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'show only present pads, station services and the next strongest economy',
    (tester) async {
      await tester.pumpWidget(
        _panel(
          stations: [
            _station(1, 'Ian Bell Institute', {
              'station_type': 'CraterPort',
              'pads_small': 0,
              'pads_medium': 2,
              'pads_large': 0,
              'services': ['refuel'],
              'economy': r'$economy_Industrial;',
              'economy_label': 'Industrial',
              'economies': [
                {'Name': 'Agriculture', 'Proportion': 0.4},
                {
                  'Name': r'$economy_Industrial;',
                  'Name_Localised': 'Industrial',
                  'Proportion': 3.5,
                },
                {
                  'Name': r'$economy_Extraction;',
                  'Name_Localised': 'Extraction',
                  'Proportion': 1.2,
                },
              ],
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ian Bell Institute'));
      await tester.pumpAndSettle();
      expect(find.text('Small'), findsNothing);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Large'), findsNothing);
      expect(find.text('STATION SERVICES'), findsOneWidget);
      expect(find.text('Secondary economy'), findsOneWidget);
      expect(find.text('Extraction'), findsNWidgets(2));
      expect(find.text('Industrial'), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'do not pick an arbitrary secondary economy for a tie or missing weights',
    () {
      String? secondary(List<num> weights) => _station(1, 'Port', {
        'economy': 'Primary',
        'economies': [
          for (final (i, weight) in weights.indexed)
            {'Name': 'Other $i', 'Proportion': weight},
        ],
      }).secondaryEconomy;
      expect(secondary([]), isNull);
      expect(secondary([0]), isNull);
      expect(secondary([0.05]), 'Other 0');
      expect(secondary([0.05, 0.05]), isNull);
      expect(secondary([0.05, 0.05, 0.2]), 'Other 2');
    },
  );

  testWidgets(
    'details update the body name without disclosing raw IDs, inference or stale state',
    (tester) async {
      final details = find.byKey(const ValueKey('orbit-body-details'));
      await tester.pumpWidget(_panel(star: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enterprise'));
      await tester.pumpAndSettle();
      expect(details, findsOneWidget);
      expect(find.text('Orbis'), findsOneWidget);
      expect(find.text('Parent body'), findsNothing);
      await tester.pumpWidget(_panel());
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: details, matching: find.text('Test A')),
        findsOneWidget,
      );
      for (final text in [
        'Station state',
        'ADMINISTRATION',
        'Construction',
        'Placement',
        'Market ID',
        '123456789',
        'Station body ID',
        '42',
        'Search Inara',
        'Schematic position',
      ]) {
        expect(find.textContaining(text), findsNothing);
      }
      await tester.tap(find.text('Zenith'));
      await tester.pumpAndSettle();
      expect(find.text('Outpost'), findsOneWidget);
      expect(find.text('Parent body'), findsNothing);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
