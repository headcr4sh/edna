import 'dart:convert';
import 'dart:io';

import 'package:edna/l10n/tr.dart';
import 'package:edna/materials/locker_tracker.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/locker_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(final String event, [final Map<String, dynamic>? f]) =>
    {'timestamp': '2026-12-08T12:00:00Z', 'event': event, ...?f};

final sample =
    jsonDecode(
          File(
            'test/player_journal/testdata/companion/ShipLocker.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;

LockerTracker started() =>
    LockerTracker()..apply(ev('ShipLocker'), companion: sample);

int count(final List<LockerStack> l, final String name) =>
    l.where((s) => s.name == name).fold(0, (a, s) => a + s.count);

void main() {
  tearDown(() => TrLocale.language = null);

  group('LockerTracker', () {
    test('ShipLocker.json is parsed', () {
      final s = started().state;
      expect(s.shipLocker, hasLength(5));
      expect(count(s.shipLocker, 'healthpack'), 4);
      expect(
        s.shipLocker.firstWhere((x) => x.name == 'healthpack').title,
        'Medkit',
      );
      expect(
        s.shipLocker.firstWhere((x) => x.name == 'amm_grenade_emp').title,
        'Amm grenade emp',
      );
      expect(s.backpack, isEmpty);
    });

    test('only a change of category, name or count changes the inventory', () {
      final t = LockerTracker();
      bool replace(String category, String name, int count) => t.apply(
        ev('ShipLocker', {
          category: [
            {'Name': name, 'Count': count},
          ],
        }),
      );
      expect(replace('Items', 'sample', 2), isTrue);
      expect(replace('Items', 'Sample', 2), isFalse);
      expect(replace('Items', 'sample', 1), isTrue);
      expect(replace('Data', 'sample', 1), isTrue);
      expect(replace('Data', 'other', 1), isTrue);
    });

    test('Backpack and BackpackChange sequences', () {
      final t = started();
      expect(
        t.apply(
          ev('Backpack'),
          companion: {
            'Items': [
              {'Name': 'healthpack', 'Count': 2},
            ],
            'Components': [],
            'Consumables': [],
            'Data': [],
          },
        ),
        isTrue,
      );
      expect(count(t.state.backpack, 'healthpack'), 2);
      t.apply(
        ev('BackpackChange', {
          'Added': [
            {'Name': 'healthpack', 'Count': 1, 'Type': 'Item'},
            {'Name': 'bypass', 'Count': 1, 'Type': 'Consumable'},
          ],
        }),
      );
      expect(count(t.state.backpack, 'healthpack'), 3);
      t.apply(
        ev('BackpackChange', {
          'Removed': [
            {'Name': 'healthpack', 'Count': 3, 'Type': 'Item'},
          ],
        }),
      );
      expect(count(t.state.backpack, 'healthpack'), 0);
      expect(count(t.state.backpack, 'bypass'), 1);
    });

    test('collect, drop, use', () {
      final t = LockerTracker();
      t.apply(
        ev('CollectItems', {
          'Name': 'bypass',
          'Type': 'Consumable',
          'Count': 2,
        }),
      );
      t.apply(ev('UseConsumable', {'Name': 'bypass', 'Type': 'Consumable'}));
      expect(count(t.state.backpack, 'bypass'), 1);
      t.apply(
        ev('DropItems', {'Name': 'bypass', 'Type': 'Consumable', 'Count': 1}),
      );
      expect(t.state.backpack, isEmpty);
      expect(t.apply(ev('FSDJump')), isFalse);
    });

    test('transfer, buy, sell, trade', () {
      final t = started();
      t.apply(
        ev('TransferMicroResources', {
          'Transfers': [
            {
              'Name': 'healthpack',
              'Category': 'Item',
              'Count': 3,
              'Direction': 'ToBackpack',
            },
          ],
        }),
      );
      expect(count(t.state.shipLocker, 'healthpack'), 1);
      expect(count(t.state.backpack, 'healthpack'), 3);
      t.apply(
        ev('TransferMicroResources', {
          'Transfers': [
            {
              'Name': 'healthpack',
              'Category': 'Item',
              'Count': 2,
              'Direction': 'ToShipLocker',
            },
          ],
        }),
      );
      expect(count(t.state.shipLocker, 'healthpack'), 3);
      t.apply(
        ev('BuyMicroResources', {
          'Name': 'bypass',
          'Category': 'Consumable',
          'Count': 5,
          'Price': 100,
        }),
      );
      expect(count(t.state.shipLocker, 'bypass'), 7);
      t.apply(
        ev('SellMicroResources', {
          'MicroResources': [
            {'Name': 'bypass', 'Category': 'Consumable', 'Count': 7},
          ],
        }),
      );
      expect(count(t.state.shipLocker, 'bypass'), 0);
      t.apply(
        ev('TradeMicroResources', {
          'Offered': [
            {'Name': 'circuitboard', 'Category': 'Component', 'Count': 4},
          ],
          'Received': 'bypass',
          'Count': 1,
          'Category': 'Consumable',
        }),
      );
      expect(count(t.state.shipLocker, 'circuitboard'), 6);
      expect(count(t.state.shipLocker, 'bypass'), 1);
    });
  });

  test('locker section round trip; old servers send none', () {
    final storage = SessionStorage();
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      sections: {'locker': started().state.toJson()},
    );
    StateSections.instance.applyAll(
      GameStateMessage.tryDecode(message.encode())!.sections,
    );
    expect(storage.locker.shipLocker, hasLength(5));
    StateSections.instance.applyAll(null);
    expect(storage.locker.isEmpty, isTrue);
  });

  testWidgets('tabs, groups and search', (tester) async {
    final state = LockerState(
      shipLocker: started().state.shipLocker,
      backpack: [
        const LockerStack(
          category: LockerCategory.items,
          name: 'healthpack',
          count: 2,
          localised: 'Medkit',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LockerView(state: state)),
      ),
    );
    expect(find.text('ITEMS'), findsOneWidget);
    expect(find.text('COMPONENTS'), findsOneWidget);
    expect(find.text('Circuit Board'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('locker-search')), 'circ');
    await tester.pump();
    expect(find.text('Medkit'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('locker-search')), '');
    await tester.tap(find.byKey(const ValueKey('locker-tab-backpack')));
    await tester.pumpAndSettle();
    expect(find.text('Medkit'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    TrLocale.language = 'de';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LockerView(state: state)),
      ),
    );
    expect(find.text('Schiffsspind'), findsOneWidget);
    expect(find.text('GEGENSTÄNDE'), findsOneWidget);
  });
}
