import 'dart:convert';
import 'dart:io';

import 'package:edna/data/remote_data.dart';
import 'package:edna/galaxy_map/service_search.dart';
import 'package:edna/galaxy_map/service_search_sheet.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/navigation.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Object? load(final String name) =>
    jsonDecode(File('test/spansh/testdata/$name').readAsStringSync());

void main() {
  tearDown(() => TrLocale.language = null);

  test('requests carry the filter of the service and the arrival limit', () {
    final raw = const ServiceQuery(
      ServiceKind.materialTraderRaw,
      'Sol',
    ).toRequest();
    expect(raw['reference_system'], 'Sol');
    expect((raw['filters']! as Map)['material_trader'], {
      'value': ['Raw'],
    });
    expect((raw['filters']! as Map)['distance_to_arrival'], {
      'value': [0, 10000],
      'comparison': '<=>',
    });
    expect(
      const ServiceQuery(
        ServiceKind.technologyBrokerGuardian,
        'Sol',
      ).toRequest()['filters'],
      containsPair('technology_broker', {
        'value': ['Guardian'],
      }),
    );
    expect(
      const ServiceQuery(
        ServiceKind.recordCleaner,
        'Sol',
      ).toRequest()['filters'],
      containsPair('services', [
        {'name': 'UnderworldContact'},
      ]),
    );
    expect(
      const ServiceQuery(ServiceKind.largePad, 'Sol').toRequest()['filters'],
      containsPair('has_large_pad', {'value': true}),
    );
    final scoop = const ServiceQuery(ServiceKind.scoopable, 'Sol');
    expect(scoop.dataKind, DataKind.spanshSystems);
    expect(jsonEncode(scoop.toRequest()), contains('is_main_star'));
    expect(
      const ServiceQuery(ServiceKind.nearest, 'Sol').dataKind,
      DataKind.spanshStations,
    );
  });

  test('a recorded station answer is parsed and sorted nearest first', () {
    final q = const ServiceQuery(ServiceKind.materialTraderRaw, 'Sol');
    final data = load('stations_material_trader.json') as Map;
    // Shuffle: the order of the answer is not trusted.
    (data['results'] as List).insert(0, (data['results'] as List).removeLast());
    final results = q.parse(data);
    expect(results.first.name, 'Broglie Terminal');
    expect(results.first.system, '61 Cygni');
    expect(results.first.distanceLy, closeTo(11.4, 0.1));
    expect(results.first.arrivalLs, closeTo(24, 1));
    expect(results.first.largestPad, 3);
    expect(
      results.map((r) => r.distanceLy),
      orderedEquals([...results.map((r) => r.distanceLy)]..sort()),
    );
    expect(q.parse('garbage'), isEmpty);
    expect(
      q.parse({
        'results': [
          {'name': 'x'},
          5,
        ],
      }),
      isEmpty,
    );
  });

  // As Spansh answered on 2026-12-21.
  Map<String, Object?> station(
    final String name, {
    final int large = 0,
    final int medium = 0,
    final int small = 0,
  }) => {
    'name': name,
    'system_name': 'Sol',
    'distance': 1.0,
    'has_large_pad': large > 0,
    'large_pads': large,
    'medium_pads': medium,
    'small_pads': small,
  };

  test('the largest pad of a station is read from its pad counts', () {
    final results = const ServiceQuery(ServiceKind.nearest, 'Sol').parse({
      'results': [
        station('Port', large: 2, medium: 4),
        station('Outpost', medium: 1, small: 2),
        station('Hut', small: 1),
        {'name': 'Old', 'system_name': 'Sol', 'distance': 1.0},
      ],
    });
    expect(
      {for (final r in results) r.name: r.largestPad},
      {'Port': 3, 'Outpost': 2, 'Hut': 1, 'Old': null},
    );
  });

  testWidgets('a station too small for the ship is shown in red', (
    tester,
  ) async {
    final search = ServiceSearch(
      data: RemoteData(
        persist: false,
        direct: (_, _) async => {
          'results': [
            station('Port', large: 1),
            station('Outpost', medium: 1),
            station('Hut', small: 1),
          ],
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServiceSearchSheet(
            reference: 'Sol',
            search: search,
            shipPad: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    TextSpan? pad(final String name) {
      final text = tester.widget<Text>(
        find.byKey(ValueKey('service-detail-Sol-$name')),
      );
      return text.textSpan!.toPlainText().contains('largest pad')
          ? (text.textSpan! as TextSpan).children!
                .whereType<TextSpan>()
                .firstWhere((s) => s.text?.startsWith('largest pad') ?? false)
          : null;
    }

    expect(find.text('Station'), findsOneWidget);
    expect(pad('Port'), isNull);
    expect(pad('Outpost')!.text, 'largest pad: Medium');
    expect(pad('Outpost')!.style!.color, EdnaTheme.orange);
    expect(pad('Hut')!.text, 'largest pad: Small');
    expect(pad('Hut')!.style!.color, EdnaTheme.danger);
  });

  test('a recorded system answer gives the stars', () {
    final results = const ServiceQuery(
      ServiceKind.scoopable,
      'Sol',
    ).parse(load('systems_scoopable.json'));
    expect(results.first.system, 'Sol');
    expect(results.first.star, 'G (White-Yellow) Star');
  });

  test('colonies are asked for by the colonised flag of Spansh', () {
    const query = ServiceQuery(ServiceKind.colony, 'Sol', size: 100);
    final request = query.toRequest();
    expect(request['filters'], {
      'is_colonised': {'value': true},
    });
    expect(request['size'], 100);
    expect(query.dataKind, DataKind.spanshSystems);
  });

  test('colonies can be asked for around a point in space', () {
    final request = const ServiceQuery.around(ServiceKind.colony, (
      x: 10,
      y: -20,
      z: 30,
    )).toRequest();
    expect(request['reference_coords'], {'x': 10, 'y': -20, 'z': 30});
    expect(
      jsonEncode(
        const ServiceQuery.around(ServiceKind.colony, (
          x: 10.4,
          y: -20,
          z: 30,
        )).toRequest()['reference_coords'],
      ),
      '{"x":10,"y":-20,"z":30}',
      reason: 'whole numbers encode alike on the web and the server',
    );
    expect(request.containsKey('reference_system'), isFalse);
  });

  test('the server keeps only what is read of a systems answer', () {
    for (final (kind, file) in [
      (ServiceKind.colony, 'systems_colonised.json'),
      (ServiceKind.scoopable, 'systems_scoopable.json'),
    ]) {
      final raw = load(file);
      final trimmed = trimSpanshSystems(raw);
      expect(jsonEncode(trimmed).length, lessThan(jsonEncode(raw).length));
      String show(List<ServiceResult> list) => [
        for (final r in list)
          [
            r.name,
            r.distanceLy,
            r.star,
            r.population,
            r.faction,
            r.location?.addressKey,
            r.location?.x,
          ].join('|'),
      ].join('\n');
      final query = ServiceQuery(kind, 'Sol');
      expect(show(query.parse(trimmed)), show(query.parse(raw)));
    }
  });

  test('a recorded colony answer gives position, people and faction', () {
    final results = const ServiceQuery(
      ServiceKind.colony,
      'Sol',
    ).parse(load('systems_colonised.json'));
    expect(results.map((r) => r.system), [
      'Lalande 21185',
      'UV Ceti',
      'Yin Sector CL-Y d127',
    ]);
    final first = results.first;
    expect(first.population, 48304003);
    expect(first.faction, 'Earth Defense Fleet');
    expect(first.location!.addressKey, '9467047519657');
    expect(first.location!.y, 7.5625);
  });

  testWidgets('the sheet lists results and sends the player to the map', (
    tester,
  ) async {
    final asked = <DataKind>[];
    final search = ServiceSearch(
      data: RemoteData(
        persist: false,
        direct: (kind, params) async {
          asked.add(kind);
          return load('stations_material_trader.json');
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServiceSearchSheet(reference: 'Sol', search: search),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked, [DataKind.spanshStations]);
    expect(find.text('Broglie Terminal'), findsOneWidget);
    expect(find.text('From Sol'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('service-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record Cleaner').last);
    await tester.pumpAndSettle();
    expect(asked, hasLength(2));
    await tester.tap(
      find.byKey(const ValueKey('service-61 Cygni-Broglie Terminal')),
    );
    expect(galaxyMapFocus.value?.name, '61 Cygni');
    expect(pageRequest.value, 'galaxy_map');
    pageRequest.value = null;
    galaxyMapFocus.value = null;
  });

  testWidgets('without a known position and with an error', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ServiceSearchSheet(reference: null)),
      ),
    );
    expect(find.text('Your position is not known yet.'), findsOneWidget);
    final search = ServiceSearch(
      data: RemoteData(
        persist: false,
        direct: (_, _) async => throw StateError('offline'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServiceSearchSheet(
            reference: 'Sol',
            search: search,
            key: const ValueKey('b'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Spansh could not be reached'), findsOneWidget);
    TrLocale.language = 'de';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServiceSearchSheet(
            reference: 'Sol',
            search: search,
            key: const ValueKey('c'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Spansh nicht erreichbar'), findsOneWidget);
  });
}
