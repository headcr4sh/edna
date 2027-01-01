import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/mining/edtools_res.dart';
import 'package:edna/mining/mining_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Entries of `res.json` as bundled.
final _file = {
  'Kuang': {
    'x': '55.0625',
    'y': '-93.625',
    'z': '90.5',
    'beac': 0,
    'haz': '',
    'high': '3,4',
    'reg': '',
    'low': '4',
    'notes': 'station in system, Emp',
    'id': 11125,
    'dist_ls': {'3': 95, '4': 174, '5': 291},
  },
  'Macat': {
    'x': '19.03125',
    'y': '-145.125',
    'z': '-24.53125',
    'beac': 0,
    'haz': '',
    'high': 'vis',
    'reg': '',
    'low': '',
    'id': 13017,
    'dist_ls': {'1': 317},
  },
  'Pera': {
    'x': '30.59375',
    'y': '-84.15625',
    'z': '63.03125',
    'beac': 0,
    'haz': '3',
    'high': '',
    'reg': '3',
    'low': '3',
    'id': 15467,
    'dist_ls': {'1': 1623, '3': 2997},
  },
  // A Compromised Nav Beacon and no RES: not a place to mine.
  'Ngaduni': {
    'x': '46.65625',
    'y': '-93.40625',
    'z': '91.53125',
    'beac': 1,
    'haz': '',
    'high': '',
    'reg': '',
    'low': '',
    'notes': 'Outpost 6K ls, no rearm, Emp',
    'id': 14346,
  },
};

const _kuang = GalaxySystem(name: 'Kuang', x: 55.0625, y: -93.625, z: 90.5);

void main() {
  test('the bundled file is read whole', () async {
    final list = await loadResList();
    // 550 systems, 97 of them with a Compromised Nav Beacon only.
    expect(list.systems, hasLength(453));
    expect(list.updated, edtoolsResDate);
    final kuang = list.systems.firstWhere((s) => s.name == 'Kuang');
    expect(kuang.sites[ResKind.high], [('3', 95), ('4', 174)]);
  });

  test('the list is read as entered, nearest first', () {
    final list = ResList.tryFromJson(_file, updated: edtoolsResDate);
    expect(list.updated, edtoolsResDate);
    expect([for (final s in list.systems) s.name], ['Kuang', 'Macat', 'Pera']);
    final kuang = list.systems.first;
    expect(kuang.sites[ResKind.high], [('3', 95), ('4', 174)]);
    expect(kuang.sites[ResKind.low], [('4', 174)]);
    expect(list.systems[1].sites[ResKind.high], [('vis', null)]);

    final near = list.nearest(_kuang);
    expect([for (final (s, _) in near) s.name], ['Kuang', 'Pera', 'Macat']);
    expect(near.first.$2, 0);
    expect(
      [
        for (final (s, _) in list.nearest(_kuang, kinds: {ResKind.hazardous}))
          s.name,
      ],
      ['Pera'],
    );
    expect(ResList.tryFromJson(null).systems, isEmpty);
  });

  testWidgets('mining shows the nearest RES and credits the list', (
    tester,
  ) async {
    Future<void> show(
      final GalaxySystem? here,
      final Future<ResList> Function() ask,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: ResNearbyList(key: UniqueKey(), here: here, ask: ask),
                ),
                const ResFilterButton(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final list = ResList.tryFromJson(_file, updated: edtoolsResDate);
    await show(_kuang, () async => list);
    expect(find.byKey(const ValueKey('mining-res-Kuang')), findsOneWidget);
    expect(find.text('Kuang  ·  This system'), findsOneWidget);
    expect(find.text('High RES: 3 (95 ls), 4 (174 ls)'), findsOneWidget);
    expect(find.text('station in system, Emp'), findsOneWidget);
    expect(find.textContaining('CMDR VicTic'), findsOneWidget);
    expect(find.textContaining('2023-09-05'), findsOneWidget);

    // Only hazardous sites: Pera alone.
    await tester.tap(find.byKey(const ValueKey('mining-filters')));
    await tester.pumpAndSettle();
    for (final kind in ['high', 'medium', 'low']) {
      await tester.tap(find.byKey(ValueKey('mining-kind-$kind')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('mining-res-Kuang')), findsNothing);
    expect(find.byKey(const ValueKey('mining-res-Pera')), findsOneWidget);

    await show(null, () async => list);
    expect(find.text('Your position is not known yet.'), findsOneWidget);
  });
}
