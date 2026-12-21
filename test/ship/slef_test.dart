import 'dart:convert' show jsonEncode;

import 'package:edna/ship/loadout_panel.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:edna/ship/ship_tracker.dart';
import 'package:edna/ship/slef.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _loadout = <String, dynamic>{
  'timestamp': '2026-05-01T12:00:00Z',
  'event': 'Loadout',
  'Ship': 'krait_mkii',
  'ShipID': 7,
  'ShipName': 'Space Dad',
  'ShipIdent': 'SD-01',
  'Modules': [
    {
      'Slot': 'FrameShiftDrive',
      'Item': 'int_hyperdrive_size5_class5',
      'On': true,
      'Priority': 0,
      'Health': 1.0,
      'Engineering': {
        'BlueprintName': 'FSD_LongRange',
        'Level': 5,
        'Quality': 0.83,
        'ExperimentalEffect': 'special_fsd_heavy',
        'Modifiers': <Object?>[],
      },
    },
    {'Slot': 'Armour', 'Item': 'krait_mkii_armour_grade1'},
  ],
};

void main() {
  test('a ship as SLEF, with the engineering Inara requires', () {
    final ship = (ShipTracker()..apply(_loadout)).ship!;
    // As a client gets it.
    final slef = SlefShip.of(ShipLoadout.tryFromJson(ship.toJson())!);
    final json = slef.toJson();
    expect(json['header'], {'appName': 'E.D.N.A.', 'appVersion': isNotEmpty});
    final data = json['data']! as Map;
    expect(data['Ship'], 'krait_mkii');
    expect(data['ShipName'], 'Space Dad');
    expect((data['Modules'] as List).first, {
      'Slot': 'FrameShiftDrive',
      'Item': 'int_hyperdrive_size5_class5',
      'On': true,
      'Priority': 0,
      'Health': 1.0,
      'Engineering': {
        'BlueprintName': 'FSD_LongRange',
        'Level': 5,
        'Quality': 0.83,
        'ExperimentalEffect': 'special_fsd_heavy',
      },
    });
    expect((data['Modules'] as List).last, {
      'Slot': 'Armour',
      'Item': 'krait_mkii_armour_grade1',
    });
  });

  test('SLEF text goes there and back', () {
    final ship = SlefShip.of((ShipTracker()..apply(_loadout)).ship!);
    final back = SlefShip.decode(SlefShip.encode([ship]));
    expect(back, hasLength(1));
    expect(back.single.toJson(), ship.toJson());
  });

  test('reads the example of the format description', () {
    const text = '''
[{"header": {"appName": "Inara", "appVersion": "1.0",
  "appURL": "https:\\/\\/inara.cz\\/cmdr-fleet\\/1\\/32243\\/",
  "appCustomProperties": {"anything": "here"}},
 "data": {"Ship": "Anaconda", "Modules": [
  {"Slot": "HugeHardpoint1", "Item": "Hpt_BeamLaser_Gimbal_Huge",
   "Engineering": {"BlueprintName": "Weapon_LightWeight", "Level": 4,
    "Quality": 0.95, "ExperimentalEffect": "special_corrosive_shell"}},
  {"Slot": "largehardpoint1", "Item": "hpt_multicannon_gimbal_large"}]}},
 {"header": {"appName": "Inara", "appVersion": "1.0"},
  "data": {"Ship": "asp", "Modules": [
   {"Slot": "mediumhardpoint1", "Item": "hpt_multicannon_gimbal_medium"}]}}]
''';
    final ships = SlefShip.decode(text);
    expect(ships.map((s) => s.ship), ['Anaconda', 'asp']);
    expect(ships.first.appUrl, 'https://inara.cz/cmdr-fleet/1/32243/');
    expect(ships.first.appCustomProperties, {'anything': 'here'});
  });

  test('leaves out what is no SLEF', () {
    expect(SlefShip.decode('not json'), isEmpty);
    expect(SlefShip.decode('42'), isEmpty);
    final ok = {
      'header': {'appName': 'x', 'appVersion': '1'},
      'data': {'Ship': 'asp', 'Modules': <Object?>[]},
    };
    expect(SlefShip.tryFromJson(ok), isNotNull);
    // An object of entries instead of a list.
    expect(SlefShip.decode(jsonEncode({'a': ok})), hasLength(1));
    for (final bad in [
      {'data': ok['data']},
      {
        'header': {'appName': 'x'},
        'data': ok['data'],
      },
      {
        'header': ok['header'],
        'data': {'Ship': 'asp'},
      },
      {
        'header': ok['header'],
        'data': {
          'Ship': 'asp',
          'Modules': [
            {'Slot': 'Armour'},
          ],
        },
      },
      {
        'header': ok['header'],
        'data': {
          'Ship': 'asp',
          'Modules': [
            {
              'Slot': 'Armour',
              'Item': 'asp_armour_grade1',
              'Engineering': {'BlueprintName': 'Armour_Heavy', 'Level': 5},
            },
          ],
        },
      },
    ]) {
      expect(SlefShip.tryFromJson(bad), isNull, reason: '$bad');
    }
  });

  testWidgets('the loadout panel copies the ship as SLEF', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final ship = (ShipTracker()..apply(_loadout)).ship;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: LoadoutPanel(ship))),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('copy-slef')));
    await tester.pump();
    expect(SlefShip.decode(copied!).single.ship, 'krait_mkii');
  });
}
