import 'dart:convert';

import 'package:edna/l10n/tr.dart';
import 'package:edna/materials/material_catalogue.dart';
import 'package:edna/materials/material_tracker.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/materials_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(final String event, final Map<String, dynamic> f) => {
  'timestamp': '2026-12-08T12:00:00Z',
  'event': event,
  ...f,
};

MaterialTracker started() => MaterialTracker()
  ..apply(
    ev('Materials', {
      'Raw': [
        {'Name': 'iron', 'Count': 290},
        {'Name': 'carbon', 'Count': 50},
        {'Name': 'polonium', 'Count': 3},
      ],
      'Manufactured': [
        {
          'Name': 'basicconductors',
          'Name_Localised': 'Basic Conductors',
          'Count': 12,
        },
      ],
      'Encoded': [
        {
          'Name': 'bulkscandata',
          'Name_Localised': 'Anomalous Bulk Scan Data',
          'Count': 7,
        },
      ],
    }),
  );

void main() {
  tearDown(() => TrLocale.language = null);

  group('MaterialTracker', () {
    test('Materials at login, grades and caps', () {
      final t = started();
      expect(t.of(MaterialCategory.raw).map((s) => s.name), [
        'polonium',
        'carbon',
        'iron',
      ]);
      expect(t.count('iron'), 290);
      final iron = t.of(MaterialCategory.raw)[2];
      expect(iron.grade, 1);
      expect(iron.cap, 300);
      final mfg = t.of(MaterialCategory.manufactured).single;
      expect(mfg.grade, 1);
      expect(mfg.cap, 300);
      expect(mfg.title, 'Basic Conductors');
      final enc = t.of(MaterialCategory.encoded).single;
      expect(enc.grade, 1);
      expect(enc.cap, 300);
    });

    test('collect, discard, clamping at zero', () {
      final t = started();
      expect(
        t.apply(
          ev('MaterialCollected', {
            'Category': 'Raw',
            'Name': 'iron',
            'Count': 5,
          }),
        ),
        isTrue,
      );
      expect(t.count('iron'), 295);
      t.apply(
        ev('MaterialDiscarded', {
          'Category': 'Raw',
          'Name': 'iron',
          'Count': 500,
        }),
      );
      expect(t.count('iron'), 0);
      expect(
        t.apply(
          ev('MaterialCollected', {
            'Category': 'Encoded',
            'Name': 'newthing',
            'Name_Localised': 'New Thing',
            'Count': 2,
          }),
        ),
        isTrue,
      );
      expect(
        t.of(MaterialCategory.encoded).map((s) => s.title),
        contains('New Thing'),
      );
    });

    test('trade, craft, synthesis, broker, reward, research, contribution', () {
      final t = started();
      t.apply(
        ev('MaterialTrade', {
          'Paid': {'Material': 'iron', 'Category': 'Raw', 'Quantity': 6},
          'Received': {'Material': 'nickel', 'Category': 'Raw', 'Quantity': 2},
        }),
      );
      expect(t.count('iron'), 284);
      expect(t.count('nickel'), 2);
      t.apply(
        ev('EngineerCraft', {
          'Ingredients': [
            {'Name': 'iron', 'Count': 4},
            {'Name': 'basicconductors', 'Count': 2},
          ],
        }),
      );
      expect(t.count('iron'), 280);
      expect(t.count('basicconductors'), 10);
      t.apply(
        ev('Synthesis', {
          'Materials': [
            {'Name': 'carbon', 'Count': 10},
          ],
        }),
      );
      expect(t.count('carbon'), 40);
      t.apply(
        ev('TechnologyBroker', {
          'Materials': [
            {'Name': 'bulkscandata', 'Count': 7, 'Category': 'Encoded'},
          ],
        }),
      );
      expect(t.count('bulkscandata'), 0);
      t.apply(
        ev('MissionCompleted', {
          'MaterialsReward': [
            {
              'Name': 'iron',
              'Category': r'$MICRORESOURCE_CATEGORY_Raw;',
              'Count': 10,
            },
          ],
        }),
      );
      expect(t.count('iron'), 290);
      t.apply(
        ev('ScientificResearch', {
          'Name': 'carbon',
          'Category': 'Raw',
          'Count': 5,
        }),
      );
      expect(t.count('carbon'), 35);
      t.apply(
        ev('EngineerContribution', {
          'Type': 'Material',
          'Material': 'iron',
          'Quantity': 90,
        }),
      );
      expect(t.count('iron'), 200);
    });

    test(
      'a new Materials event replaces everything; unrelated events change nothing',
      () {
        final t = started();
        expect(t.apply(ev('FSDJump', {})), isFalse);
        t.apply(
          ev('Materials', {
            'Raw': [
              {'Name': 'tin', 'Count': 1},
            ],
          }),
        );
        expect(t.stacks.map((s) => s.name), ['tin']);
      },
    );
  });

  test('materials section round trip; old servers send none', () {
    final stacks = started().stacks;
    expect(
      MaterialTracker.listFromJson(
        jsonDecode(jsonEncode(started().toJson())),
      ).length,
      stacks.length,
    );
    final storage = SessionStorage();
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      sections: {'shipMaterials': started().toJson()},
    );
    StateSections.instance.applyAll(
      GameStateMessage.tryDecode(message.encode())!.sections,
    );
    expect(storage.shipMaterials.length, stacks.length);
    StateSections.instance.applyAll(null);
    expect(storage.shipMaterials, isEmpty);
  });

  testWidgets('tabs, cap bar and search', (tester) async {
    final stacks = started().stacks;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MaterialsView(stacks: stacks)),
      ),
    );
    expect(find.text('Iron'), findsOneWidget);
    expect(find.text('290 / 300'), findsOneWidget);
    expect(find.text('G4'), findsOneWidget); // polonium
    expect(find.byKey(const ValueKey('material-bar-iron')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('materials-search')),
      'carb',
    );
    await tester.pump();
    expect(find.text('Iron'), findsNothing);
    expect(find.text('Carbon'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('materials-tab-encoded')));
    await tester.pumpAndSettle();
    expect(find.text('No materials.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('materials-search')), '');
    await tester.pump();
    expect(find.text('Anomalous Bulk Scan Data'), findsOneWidget);
    TrLocale.language = 'de';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MaterialsView(stacks: stacks)),
      ),
    );
    expect(find.text('Eisen'), findsOneWidget);
    expect(find.text('Rohstoffe'), findsOneWidget);
  });

  test('the catalogue has every grade of every category', () {
    int count(final MaterialCategory c, final int g) => materialCatalogue.values
        .where((i) => i.category == c && i.grade == g)
        .length;
    // As EDCD's FDevIDs list them: raw materials have four grades of seven,
    // encoded six families of five grades plus Guardian and Thargoid data,
    // manufactured ten families plus Guardian and Thargoid parts.
    for (var g = 1; g <= 4; g++) {
      expect(count(MaterialCategory.raw, g), 7, reason: 'raw G$g');
    }
    expect(count(MaterialCategory.raw, 5), 0);
    for (var g = 1; g <= 5; g++) {
      expect(count(MaterialCategory.encoded, g), greaterThanOrEqualTo(6));
      expect(count(MaterialCategory.manufactured, g), greaterThanOrEqualTo(10));
    }
    expect(materialCatalogue.length, 137);
    for (final e in materialCatalogue.entries) {
      expect(e.key, e.key.toLowerCase(), reason: 'journal names, lower case');
    }
  });

  group('sorting', () {
    MaterialStack stack(
      final String name,
      final int count, [
      final MaterialCategory c = MaterialCategory.manufactured,
    ]) => MaterialStack(name: name, category: c, count: count);
    final stacks = [
      stack('basicconductors', 150), // G1, 50 %
      stack('biotechconductors', 90), // G5, 90 %
      stack('heatexchangers', 20), // G3, 10 %
      stack('mysterygoo', 999, MaterialCategory.manufactured), // unknown
    ];
    List<String> names(final MaterialSort sort) => [
      for (final s in sortMaterials(stacks, sort)) s.name,
    ];

    test('by grade, highest first; unknown last', () {
      expect(names(MaterialSort.grade), [
        'biotechconductors',
        'heatexchangers',
        'basicconductors',
        'mysterygoo',
      ]);
    });

    test('by name', () {
      expect(names(MaterialSort.name), [
        'basicconductors',
        'biotechconductors',
        'heatexchangers',
        'mysterygoo',
      ]);
    });

    test('by fill level, fullest first; without a cap last', () {
      expect(names(MaterialSort.fill), [
        'biotechconductors',
        'basicconductors',
        'heatexchangers',
        'mysterygoo',
      ]);
    });

    test('an unknown stored order is the default', () {
      expect(MaterialSort.byName(null), MaterialSort.grade);
      expect(MaterialSort.byName('nonsense'), MaterialSort.grade);
      expect(MaterialSort.byName('fill'), MaterialSort.fill);
    });
  });

  testWidgets('manufactured and encoded show grade, cap and bar too', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MaterialsView(stacks: started().stacks)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('materials-tab-manufactured')));
    await tester.pumpAndSettle();
    expect(find.text('12 / 300'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('material-bar-basicconductors')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('materials-tab-encoded')));
    await tester.pumpAndSettle();
    expect(find.text('7 / 300'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('material-bar-bulkscandata')),
      findsOneWidget,
    );
  });

  testWidgets('the order is picked from a menu and kept', (tester) async {
    MaterialSort? kept;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MaterialsView(
            stacks: started().stacks,
            onSort: (s) => kept = s,
          ),
        ),
      ),
    );
    double top(final String name) =>
        tester.getTopLeft(find.byKey(ValueKey('material-$name'))).dy;
    // By grade: polonium (G4) before carbon and iron (G1).
    expect(top('polonium'), lessThan(top('carbon')));
    await tester.tap(find.byKey(const ValueKey('materials-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('materials-sort-fill')));
    await tester.pumpAndSettle();
    expect(kept, MaterialSort.fill);
    // By fill level: iron (290 of 300) first, polonium (3 of 150) last.
    expect(top('iron'), lessThan(top('carbon')));
    expect(top('carbon'), lessThan(top('polonium')));
  });

  testWidgets('in German, names the catalogue has no German for come from '
      'the journal', (tester) async {
    TrLocale.language = 'de';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MaterialsView(
            stacks: const [
              MaterialStack(
                name: 'basicconductors',
                category: MaterialCategory.manufactured,
                count: 1,
                localised: 'Einfache Leiter',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('materials-tab-manufactured')));
    await tester.pumpAndSettle();
    expect(find.text('Einfache Leiter'), findsOneWidget);
    expect(find.text('Grad'), findsOneWidget);
  });
}
