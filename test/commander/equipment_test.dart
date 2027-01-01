import 'package:edna/commander/equipment.dart';
import 'package:edna/commander/equipment_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _ev(
  final String event,
  final Map<String, dynamic> fields,
) => {'timestamp': '2026-12-31T10:00:00Z', 'event': event, ...fields};

const _dominator = {
  'SuitID': 2,
  'SuitName': 'tacticalsuit_class3',
  'SuitName_Localised': r'$TacticalSuit_Class1_Name;',
  'SuitMods': ['suit_nightvision'],
  'LoadoutID': 30,
  'LoadoutName': 'Fight',
  'Modules': [
    {
      'SlotName': 'PrimaryWeapon1',
      'SuitModuleID': 11,
      'ModuleName': 'wpn_m_sniper_plasma_charged',
      'ModuleName_Localised': 'Manticore Executioner',
      'Class': 2,
      'WeaponMods': ['weapon_suppression_pressurised_plasma'],
    },
  ],
};

EquipmentTracker _worn() => EquipmentTracker()
  ..apply(_ev('BuySuit', {'Name': 'UtilitySuit_Class1', 'SuitID': 1}))
  ..apply(_ev('SuitLoadout', _dominator));

void main() {
  test('sets of suits and weapons', () {
    final t = _worn();
    expect(t.state.suits[1]!.grade, 1);
    expect(t.state.suits[2]!.type, 'tacticalsuit');
    expect(t.state.suits[2]!.grade, 3);
    expect(t.state.weapons[11]!.name, 'Manticore Executioner');
    expect(t.state.loadouts[30]!.weapons, {'PrimaryWeapon1': 11});
    expect(t.apply(_ev('SuitLoadout', _dominator)), isFalse);

    // Another one is worn.
    t.apply(
      _ev('SwitchSuitLoadout', {
        'SuitID': 1,
        'SuitName': 'utilitysuit_class1',
        'LoadoutID': 31,
        'LoadoutName': 'Loot',
      }),
    );
    expect(t.state.loadouts[30]!.current, isFalse);
    expect(t.state.loadouts[31]!.current, isTrue);

    t
      ..apply(
        _ev('LoadoutEquipModule', {
          'LoadoutID': 31,
          'SuitID': 1,
          'SlotName': 'SecondaryWeapon',
          'SuitModuleID': 12,
          'ModuleName': 'wpn_s_pistol_kinetic_sauto',
          'Class': 1,
        }),
      )
      ..apply(
        _ev('UpgradeWeapon', {
          'Name': 'wpn_s_pistol_kinetic_sauto',
          'SuitModuleID': 12,
          'Class': 2,
        }),
      )
      ..apply(
        _ev('UpgradeSuit', {
          'Name': 'utilitysuit_class1',
          'SuitID': 1,
          'Class': 2,
        }),
      )
      ..apply(_ev('RenameSuitLoadout', {'LoadoutID': 31, 'LoadoutName': 'X'}));
    expect(t.state.loadouts[31]!.weapons, {'SecondaryWeapon': 12});
    expect(t.state.loadouts[31]!.name, 'X');
    expect(t.state.weapons[12]!.grade, 2);
    expect(t.state.suits[1]!.grade, 2);

    t.apply(_ev('SellWeapon', {'SuitModuleID': 12}));
    expect(t.state.loadouts[31]!.weapons, isEmpty);
    t.apply(_ev('SellSuit', {'SuitID': 1}));
    expect(t.state.loadouts.keys, [30]);
    expect(Equipment.tryFromJson(t.state.toJson()).toJson(), t.state.toJson());
  });

  test('hired pilots', () {
    final t = EquipmentTracker()
      // Hired before the first journal.
      ..apply(
        _ev('NpcCrewPaidWage', {
          'NpcCrewName': 'Ada Byron',
          'NpcCrewId': 5,
          'Amount': 0,
        }),
      )
      ..apply(
        _ev('NpcCrewRank', {
          'NpcCrewName': 'Ada Byron',
          'NpcCrewId': 5,
          'RankCombat': 4,
        }),
      )
      ..apply(
        _ev('CrewAssign', {
          'Name': 'Ada Byron',
          'CrewID': 5,
          'Role': 'OnShoreLeave',
        }),
      );
    expect(t.state.crew[5]!.name, 'Ada Byron');
    expect(t.state.crew[5]!.combatRank, 4);
    expect(t.state.crew[5]!.active, isFalse);
    final known = t.state;
    expect(
      t.apply(
        _ev('NpcCrewPaidWage', {
          'NpcCrewName': 'Ada Byron',
          'NpcCrewId': 5,
          'Amount': 100,
        }),
      ),
      isFalse,
    );
    expect(t.state, same(known));
    t.apply(_ev('CrewFire', {'Name': 'Ada Byron', 'CrewID': 5}));
    expect(t.state.isEmpty, isTrue);
  });

  testWidgets('shown by their names in the game', (tester) async {
    final t = _worn()
      ..apply(
        _ev('CrewHire', {'Name': 'Ada Byron', 'CrewID': 5, 'CombatRank': 3}),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [SuitsView(t.state), CrewView(t.state)]),
        ),
      ),
    );
    expect(find.text('Fight (worn last)'), findsOneWidget);
    expect(find.text('Dominator Suit G3'), findsOneWidget);
    expect(find.text('Night Vision'), findsOneWidget);
    expect(find.text('Manticore Executioner G2'), findsOneWidget);
    expect(find.text('Noise Suppressor'), findsOneWidget);
    expect(find.text('In no loadout'), findsOneWidget);
    expect(find.text('Maverick Suit G1'), findsOneWidget);
    expect(find.text('Competent'), findsOneWidget);
    expect(gearModName('suit_something_new'), 'suit something new');
  });
}
