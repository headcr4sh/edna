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
      expect(mfg.grade, isNull);
      expect(mfg.title, 'Basic Conductors');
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
    expect(find.text('G5'), findsOneWidget);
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
}
