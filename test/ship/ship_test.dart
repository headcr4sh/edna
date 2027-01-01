import 'dart:convert';
import 'dart:io' show gzip;

import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/ship/loadout_panel.dart';
import 'package:edna/ship/module_names.dart';
import 'package:edna/ship/ship_fuel.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:edna/ship/ship_tracker.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ev(final String event, [final Map<String, dynamic>? f]) =>
    {'timestamp': '2026-12-08T12:00:00Z', 'event': event, ...?f};

final loadout = ev('Loadout', {
  'Ship': 'cobramkv',
  'ShipID': 7,
  'ShipName': 'Nimbus',
  'ShipIdent': 'NB-01',
  'HullValue': 1000,
  'ModulesValue': 500,
  'HullHealth': 0.8,
  'Rebuy': 75,
  'MaxJumpRange': 32.5,
  'UnladenMass': 200.0,
  'CargoCapacity': 16,
  'FuelCapacity': {'Main': 16.0, 'Reserve': 0.77},
  'Modules': [
    {
      'Slot': 'FrameShiftDrive',
      'Item': 'int_hyperdrive_size5_class5',
      'On': true,
      'Priority': 0,
      'Health': 0.5,
      'Engineering': {
        'BlueprintName': 'FSD_LongRange',
        'Level': 5,
        'Quality': 1.0,
      },
    },
    {
      'Slot': 'MediumHardpoint1',
      'Item': 'hpt_pulselaser_gimbal_medium',
      'Health': 1.0,
    },
    {'Slot': 'PaintJob', 'Item': 'paintjob_cobramkv_default'},
    {
      'Slot': 'Slot01_Size4',
      'Item': 'int_cargorack_size4_class1',
      'Health': 1.0,
    },
  ],
});

void main() {
  group('ShipTracker', () {
    late ShipTracker tracker;
    setUp(() => tracker = ShipTracker()..apply(loadout));

    test('Loadout, with engineering', () {
      final ship = tracker.ship!;
      expect(ship.ship, 'cobramkv');
      expect(ship.name, 'Nimbus');
      expect(ship.fuelMain, 16.0);
      expect(ship.modules, hasLength(4));
      expect(ship.modules.first.blueprint, 'FSD_LongRange');
      expect(ship.modules.first.grade, 5);
    });

    test('ranges use the main tank only, and the current cargo mass', () {
      // The 5A drive uses five tonnes at maximum range.
      final ranges = estimateJumpRanges(tracker.ship, fuel: 8, cargo: 3);
      expect(ranges.laden, closeTo(32.5 * 205 / 232, 1e-8));
      expect(ranges.unladen, closeTo(32.5 * 205 / 216, 1e-8));
      expect(ranges.maximum, 32.5);
      expect(ranges.current, closeTo(32.5 * 205 / 211, 1e-8));
      expect(estimateJumpRanges(tracker.ship, fuel: 8).current, isNull);
      tracker.apply({
        ...loadout,
        'CargoCapacity': 0,
        'FuelCapacity': {'Main': 16},
      });
      final empty = estimateJumpRanges(tracker.ship, fuel: 16);
      expect(empty.laden, ranges.unladen);
      expect(empty.current, empty.unladen);
      expect(estimateJumpRanges(tracker.ship, fuel: 5).current, 32.5);
      expect(estimateJumpRanges(tracker.ship, fuel: 2).current, lessThan(32.5));
      expect(estimateJumpRanges(tracker.ship, fuel: 0).current, 0);
    });

    test('Caspian Mk II uses 6.8 t and the special fuel exponent', () {
      tracker.apply({
        ...loadout,
        'Ship': 'explorer_nx',
        'UnladenMass': 1241.455811,
        'MaxJumpRange': 89.151932,
        'FuelCapacity': {'Main': 128, 'Reserve': 1.14},
        'CargoCapacity': 112,
        'Modules': [
          {
            'Slot': 'FrameShiftDrive',
            'Item':
                'int_hyperdrive_overcharge_size8_class5_overchargebooster_mkii',
          },
          {'Slot': 'Slot01_Size5', 'Item': 'int_guardianfsdbooster_size5'},
        ],
      });
      final ranges = estimateJumpRanges(tracker.ship, fuel: 64, cargo: 0);
      expect(ranges.laden, closeTo(76.7711, .0001));
      expect(ranges.unladen, closeTo(82.1911, .0001));
      expect(ranges.current, closeTo(85.7057, .0001));
      expect(
        estimateFuelAfterTwoJumps(
          ship: tracker.ship,
          fuel: 114.76401,
          cargo: 0,
          currentDistance: 74.383265,
          nextDistance: 80.074099,
        ),
        closeTo(103.393794, .0001),
      );
    });

    test(
      'the engineered fuel limit and fixed Guardian boost reach clients',
      () {
        tracker.apply({
          ...loadout,
          'Modules': [
            {
              'Slot': 'FrameShiftDrive',
              'Item': 'int_hyperdrive_overcharge_size5_class5',
              'Engineering': {
                'Modifiers': [
                  {'Label': 'MaxFuelPerJump', 'Value': 5.8},
                ],
              },
            },
            {'Slot': 'Slot01_Size5', 'Item': 'int_guardianfsdbooster_size5'},
          ],
        });
        final mirrored = ShipLoadout.tryFromJson(tracker.ship!.toJson())!;
        expect(
          estimateJumpRanges(mirrored).laden,
          closeTo(22 * 205.8 / 232 + 10.5, 1e-8),
        );
      },
    );

    test('incomplete loadouts still allow a fuel forecast when possible', () {
      expect(estimateJumpRanges(null).maximum, isNull);
      tracker.apply({...loadout, 'Modules': []});
      expect(estimateJumpRanges(tracker.ship).maximum, 32.5);
      expect(estimateJumpRanges(tracker.ship).unladen, isNull);
      tracker.apply({...loadout}..remove('CargoCapacity'));
      expect(estimateJumpRanges(tracker.ship).laden, isNull);
      expect(
        estimateFuelAfterTwoJumps(
          ship: tracker.ship,
          fuel: 16,
          currentDistance: 32.5,
          nextDistance: 32.5,
        ),
        6,
      );
    });

    test('swap, rename', () {
      tracker.apply(
        ev('SetUserShipName', {'UserShipName': 'Gale', 'UserShipId': 'GL-02'}),
      );
      expect(tracker.ship!.name, 'Gale');
      expect(tracker.ship!.ident, 'GL-02');
      expect(tracker.ship!.modules, hasLength(4));
      tracker.apply(ev('ShipyardSwap', {'ShipType': 'python', 'ShipID': 9}));
      expect(tracker.ship!.ship, 'python');
      expect(tracker.ship!.modules, isEmpty);
    });

    test('a ship is as it was left until the game tells more', () {
      final swap = {'StoreOldShip': 'cobramkv', 'StoreShipID': 7};
      tracker
        ..apply(ev('HullDamage', {'Health': 0.4, 'PlayerPilot': true}))
        ..apply(
          ev('ShipyardSwap', {'ShipType': 'python', 'ShipID': 9, ...swap}),
        );
      expect(tracker.fitted, {7}, reason: 'nothing told about the Python');
      expect(tracker.loadoutOf(9), isNull);
      final left = tracker.loadoutOf(7)!;
      expect(left.ship.modules, hasLength(4));
      expect(left.ship.hullHealth, 0.4);
      expect(left.at, DateTime.utc(2026, 12, 8, 12));

      final after = ShipTracker()..restore(jsonDecode(jsonEncode(tracker)));
      expect(after.toJson(), tracker.toJson());
      expect(after.ship!.ship, 'python');
      after.apply(ev('ShipyardSwap', {'ShipType': 'CobraMkV', 'ShipID': 7}));
      expect(after.ship!.name, 'Nimbus');
      expect(after.ship!.modules, hasLength(4));

      tracker.apply(ev('ShipyardSell', {'SellShipID': 7}));
      expect(tracker.fitted, isEmpty);
    });

    test('on foot the ship stays the one left behind', () {
      tracker.apply(
        ev('LoadGame', {'Ship': 'TacticalSuit_Class3', 'ShipID': 4293000003}),
      );
      expect(tracker.ship!.shipId, 7);
      expect(tracker.ship!.modules, hasLength(4));
    });

    test('three repair limpets restore an engineered Caspian in stages', () {
      tracker.apply({
        ...loadout,
        'Ship': 'explorer_nx',
        'HullHealth': 0.815401,
        'Modules': [
          {
            'Slot': 'Armour',
            'Item': 'explorer_nx_armour_grade1_default',
            'Engineering': {
              'Modifiers': [
                {
                  'Label': 'DefenceModifierHealthMultiplier',
                  'Value': 137.599991,
                  'OriginalValue': 79.999992,
                },
              ],
            },
          },
        ],
      });
      expect(tracker.apply(ev('LaunchDrone', {'Type': 'Repair'})), isFalse);
      tracker.apply(
        ev('RepairDrone', {
          'HullRepaired': 58.500931,
          'CockpitRepaired': 0.345843,
        }),
      );
      expect(tracker.ship!.hullHealth, closeTo(0.886768, 1e-6));
      tracker.apply(ev('RepairDrone', {'HullRepaired': 60.000946}));
      expect(tracker.ship!.hullHealth, closeTo(0.959965, 1e-6));
      tracker.apply(ev('RepairDrone', {'HullRepaired': 32.817833}));
      expect(tracker.ship!.hullHealth, 1);
      expect(tracker.ship!.hullHealthEstimated, isTrue);
      tracker.apply(ev('HullDamage', {'Health': 0.75}));
      expect(tracker.ship!.hullHealth, 0.75);
      expect(tracker.ship!.hullHealthEstimated, isFalse);
    });

    test('reinforcement points are added after the stock bulkhead boost', () {
      tracker.apply({
        ...loadout,
        'Ship': 'adder',
        'Modules': [
          {'Slot': 'Armour', 'Item': 'adder_armour_grade3'},
          {
            'Slot': 'Slot01_Size1',
            'Item': 'int_hullreinforcement_size1_class2',
          },
          {
            'Slot': 'Slot02_Size1',
            'Item': 'int_hullreinforcement_size1_class2',
            'Engineering': {
              'Modifiers': [
                {'Label': 'DefenceModifierHealthAddition', 'Value': 170},
              ],
            },
          },
        ],
      });
      // 90 * 3.5 + 110 + 170 = 595 points.
      tracker.apply(ev('RepairDrone', {'HullRepaired': 59.5}));
      expect(tracker.ship!.hullHealth, closeTo(0.9, 1e-8));
      tracker.apply(ev('Repair', {'Item': 'PowerPlant'}));
      expect(tracker.ship!.hullHealthEstimated, isTrue);
      tracker.apply(ev('RepairAll'));
      expect(tracker.ship!.hullHealthEstimated, isFalse);
      expect(tracker.ship!.hullHealth, 1);
    });

    test('a new ship uses its own hull or waits for a new reading', () {
      for (final (ship, full) in [
        ('mediumtransport01', 630.0),
        ('anacondamkii', 1341.0),
        ('unknown', null),
      ]) {
        tracker.apply({
          ...loadout,
          'Ship': ship,
          'Modules': [
            {'Slot': 'Armour', 'Item': '${ship}_armour_grade1'},
          ],
        });
        tracker.apply(ev('RepairDrone', {'HullRepaired': 63}));
        expect(
          tracker.ship!.hullHealth,
          full == null ? isNull : closeTo(0.8 + 63 / full, 1e-8),
        );
      }
    });

    test('only actual hull repairs invalidate an unquantifiable reading', () {
      for (final fields in [
        {'CockpitRepaired': 3, 'CorrosionRepaired': 1},
        {'HullRepaired': 0},
        {'HullRepaired': -5},
        {'HullRepaired': '60'},
      ]) {
        expect(tracker.apply(ev('RepairDrone', fields)), isFalse);
      }
      expect(tracker.ship!.hullHealth, 0.8);
      // This incomplete loadout has no armour entry.
      tracker.apply(ev('RepairDrone', {'HullRepaired': 12}));
      expect(tracker.ship!.hullHealth, isNull);
      expect(tracker.apply(ev('RepairDrone', {'HullRepaired': 12})), isFalse);
      tracker.apply(loadout);
      expect(tracker.ship!.hullHealth, 0.8);
    });

    test('damage and repair', () {
      tracker.apply(
        ev('HullDamage', {
          'Health': 0.4,
          'PlayerPilot': true,
          'Fighter': false,
        }),
      );
      expect(tracker.ship!.hullHealth, 0.4);
      tracker.apply(ev('HullDamage', {'Health': 0.1, 'PlayerPilot': false}));
      expect(tracker.ship!.hullHealth, 0.4);
      tracker.apply(
        ev('Repair', {'Item': 'int_hyperdrive_size5_class5', 'Cost': 5}),
      );
      expect(tracker.ship!.modules.first.health, 1);
      expect(tracker.ship!.hullHealth, 0.4);
      tracker.apply(
        ev('Repair', {
          'Items': ['Hull'],
        }),
      );
      expect(tracker.ship!.hullHealth, 1);
      tracker.apply(
        ev('AfmuRepairs', {
          'Module': 'int_cargorack_size4_class1',
          'Health': 0.7,
        }),
      );
      expect(tracker.ship!.modules.last.health, 0.7);
      tracker.apply(ev('RepairAll', {'Cost': 10}));
      expect(tracker.ship!.modules.last.health, 1);
    });

    test('engineering changes the module at once, and the build', () {
      final t = ShipTracker()..apply(loadout);
      final before = t.ship!.modules.firstWhere(
        (m) => m.slot == 'FrameShiftDrive',
      );
      Map<String, dynamic> craft(
        final String blueprint, {
        final String? effect,
      }) => ev('EngineerCraft', {
        'Slot': 'FrameShiftDrive',
        'Module': before.item,
        'Engineer': 'Felicity Farseer',
        'BlueprintName': blueprint,
        'Level': 2,
        'Quality': 0.5,
        'ApplyExperimentalEffect': ?effect,
        'Modifiers': [
          {
            'Label': 'FSDOptimalMass',
            'Value': 1410.0,
            'OriginalValue': 1175.0,
            'LessIsGood': 0,
          },
          {'Label': 'DamageType', 'ValueStr': 'x'},
        ],
      });
      ShipModule fsd(final ShipLoadout ship) => ship.frameShiftDrive!;
      Map<String, dynamic> built() {
        final json =
            jsonDecode(
                  utf8.decode(
                    gzip.decode(
                      base64Url.decode(
                        t.ship!.buildCode!.replaceAll('%3D', '='),
                      ),
                    ),
                  ),
                )
                as Map<String, dynamic>;
        return ((json['Modules'] as List).cast<Map<String, dynamic>>())
                .firstWhere(
                  (m) => m['Slot'] == 'FrameShiftDrive',
                )['Engineering']
            as Map<String, dynamic>;
      }

      expect(
        t.apply(craft('FSD_LongRange', effect: 'special_fsd_heavy')),
        isTrue,
      );
      expect(fsd(t.ship!).grade, 2);
      expect(fsd(t.ship!).health, before.health);
      expect(fsd(t.ship!).experimental, 'special_fsd_heavy');
      expect(built(), containsPair('ExperimentalEffect', 'special_fsd_heavy'));
      expect(built(), containsPair('Quality', 0.5));
      // The next roll keeps the effect, and all survives a restart.
      t.apply(craft('FSD_LongRange'));
      final again = ShipTracker()..restore(t.toJson());
      expect(fsd(again.ship!).toJson(), fsd(t.ship!).toJson());
      expect(fsd(again.ship!).experimental, 'special_fsd_heavy');
      expect(fsd(again.ship!).modifiers.first.original, 1175);
      expect(fsd(again.ship!).modifiers.last.text, 'x');
      // Another blueprint takes it away.
      t.apply(craft('FSD_FastBoot'));
      expect(fsd(t.ship!).experimental, isNull);
      expect(built().containsKey('ExperimentalEffect'), isFalse);
      // A module which is not fitted changes nothing.
      expect(t.apply({...craft('FSD_LongRange'), 'Slot': 'Nowhere'}), isFalse);
    });

    test('ModulesInfo adds power draw', () {
      expect(
        tracker.apply(
          ev('ModuleInfo'),
          companion: {
            'Modules': [
              {
                'Slot': 'FrameShiftDrive',
                'Item': 'x',
                'Power': 0.6,
                'Priority': 2,
              },
            ],
          },
        ),
        isTrue,
      );
      expect(tracker.ship!.modules.first.power, 0.6);
      expect(tracker.ship!.modules.first.priority, 2);
    });

    test('FSD reports stay exact across jet-cone events and repairs', () {
      const fsd = r'$Int_Hyperdrive_Size5_Class5_name;';
      tracker.apply(ev('JetConeDamage', {'Module': 'PowerPlant'}));
      expect(tracker.ship!.fsdHealthStale, isFalse);
      tracker.apply(ev('JetConeDamage', {'Module': fsd}));
      expect(tracker.ship!.fsdHealthStale, isTrue);
      tracker.apply(ev('JetConeBoost', {'BoostValue': 4}));
      tracker.apply(ev('FSDJump', {'BoostUsed': 4}));
      final mirrored = ShipLoadout.tryFromJson(tracker.ship!.toJson())!;
      expect(mirrored.frameShiftDrive!.health, 0.5);
      expect(mirrored.fsdHealthStale, isTrue);
      expect(mirrored.fsdSuperchargesSinceReport, 1);

      tracker.apply(ev('AfmuRepairs', {'Module': fsd, 'Health': 0.85}));
      expect(tracker.ship!.frameShiftDrive!.health, 0.85);
      expect(tracker.ship!.fsdHealthStale, isFalse);
      expect(tracker.ship!.fsdSuperchargesSinceReport, 0);
      tracker.apply(
        ev('RebootRepair', {
          'Modules': ['FrameShiftDrive'],
        }),
      );
      expect(tracker.ship!.frameShiftDrive!.health, 0.85);
      expect(tracker.ship!.fsdHealthStale, isTrue);
      tracker.apply(
        ev('Repair', {
          'Items': [fsd],
        }),
      );
      expect(tracker.ship!.frameShiftDrive!.health, 1);
      expect(tracker.ship!.fsdHealthStale, isFalse);

      tracker.apply(ev('JetConeBoost'));
      tracker.apply(loadout);
      expect(tracker.ship!.frameShiftDrive!.health, 0.5);
      expect(tracker.ship!.fsdSuperchargesSinceReport, 0);
      expect(tracker.ship!.fsdHealthStale, isFalse);
    });
  });

  test('module names', () {
    expect(moduleName('int_hyperdrive_size5_class5'), '5A Frame Shift Drive');
    expect(moduleName('int_cargorack_size4_class1'), '4E Cargo Rack');
    expect(
      moduleName('hpt_pulselaser_gimbal_medium'),
      'Pulse Laser (Gimballed, Medium)',
    );
    expect(
      moduleName('int_unknownthing_size2_class2'),
      'int_unknownthing_size2_class2',
    );
    // From EDCD's table: ratings the class does not tell, variant names.
    expect(
      moduleName('Int_BuggyBay_Size2_Class1'),
      '2H Planetary Vehicle Hangar',
    );
    expect(
      moduleName('int_shieldgenerator_size3_class3_fast'),
      '3C Bi-Weave Shield Generator',
    );
    expect(
      moduleName('int_passengercabin_size4_class2'),
      '4D Business Class Passenger Cabin',
    );
    expect(moduleName('sidewinder_armour_grade1'), 'Lightweight Alloy');
    expect(
      moduleName('hpt_chafflauncher_tiny'),
      'Chaff Launcher',
      reason: 'utilities have no size class',
    );
    expect(slotClassOf('MediumHardpoint2'), SlotClass.hardpoint);
    expect(slotClassOf('TinyHardpoint1'), SlotClass.utility);
    expect(slotClassOf('Slot03_Size4'), SlotClass.optional);
    expect(slotClassOf('PowerPlant'), SlotClass.core);
  });

  test('ship section round trip, old messages decode', () {
    final ship = (ShipTracker()..apply(loadout)).ship!;
    expect(
      ShipLoadout.tryFromJson(
        jsonDecode(jsonEncode(ship.toJson())),
      )!.modules.first.blueprint,
      'FSD_LongRange',
    );
    final storage = SessionStorage()..player.ship.clear();
    final section = StateSections.instance.produceAll();
    storage.player.ship.apply(loadout);
    storage.ship = null;
    StateSections.instance.applyAll({'ship': ship.toJson()});
    final decoded = GameStateMessage.tryDecode(
      GameStateMessage(
        loading: false,
        running: true,
        status: Status.fromServer(
          online: true,
          flags: 0,
          flags2: 0,
          guiFocus: 0,
        ),
        journal: const {},
        sections: {'ship': ship.toJson()},
      ).encode(),
    )!;
    StateSections.instance.applyAll(decoded.sections);
    expect(storage.ship!.name, 'Nimbus');
    expect(section, isA<Map<String, Object?>>());
    StateSections.instance.applyAll(null);
    expect(storage.ship, isNull);
  });

  testWidgets('loadout panel groups modules with health bars', (tester) async {
    final ship = (ShipTracker()..apply(loadout)).ship!;
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: LoadoutPanel(ship))),
      ),
    );
    expect(find.text('Cobra Mk V'), findsOneWidget);
    expect(find.text('Nimbus [NB-01]'), findsOneWidget);
    expect(find.text('5A Frame Shift Drive'), findsOneWidget);
    expect(find.text('HARDPOINTS'), findsOneWidget);
    expect(find.text('CORE INTERNALS'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('module-health-FrameShiftDrive')),
      findsOneWidget,
    );
    expect(find.textContaining('paintjob'), findsNothing);
    TrLocale.language = 'de';
    addTearDown(() => TrLocale.language = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: LoadoutPanel(ship))),
      ),
    );
    expect(find.text('5A Frameshift-Antrieb'), findsOneWidget);
    expect(find.text('WAFFENSTÄNDE'), findsOneWidget);
  });
}
