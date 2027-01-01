import 'dart:convert';
import 'dart:io' show GZipCodec;

import 'package:edna/ship/loadout_panel.dart';
import 'package:edna/ship/ship_model.dart';
import 'package:edna/ship/ship_tracker.dart';
import 'package:edna/ship/shipyard_links.dart';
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
    },
  ],
};

void main() {
  test('the code is the Loadout event, gzipped and base64url', () {
    final code = encodeShipBuild(_loadout);
    expect(code, matches(RegExp(r'^[A-Za-z0-9_-]+(%3D)*$')));
    final back = jsonDecode(
      utf8.decode(
        GZipCodec().decode(base64Url.decode(code.replaceAll('%3D', '='))),
      ),
    );
    expect(back, _loadout);
  });

  test('a deferred build keeps the original modules through a ship swap', () {
    final snapshot = jsonDecode(jsonEncode(_loadout)) as Map<String, dynamic>;
    final tracker = ShipTracker()..apply(snapshot);
    (snapshot['Modules'] as List<Object?>).clear();
    tracker.apply({'event': 'SetUserShipName', 'UserShipName': 'Renamed'});
    tracker.apply({..._loadout, 'ShipID': 8, 'ShipName': 'Other'});
    final restored = ShipTracker()..restore(tracker.toJson());
    final first = restored.loadoutOf(7)!.ship;
    expect(first.name, 'Renamed');
    expect(first.buildCode, encodeShipBuild(_loadout));
    expect(first.copyWith(clearModules: true).buildCode, isNull);
    expect(restored.ship!.buildCode, isNot(first.buildCode));
  });

  test('links go to the shipyards and nowhere else', () {
    const code = 'H4sIAAAA_-x%3D';
    expect(
      Shipyard.edsy.url(code).toString(),
      'https://edsy.org/#/I=H4sIAAAA_-x%3D',
    );
    expect(
      Shipyard.coriolis.url(code).toString(),
      'https://coriolis.io/import?data=H4sIAAAA_-x%3D',
    );
    for (final bad in [
      null,
      '',
      'abc&x=1',
      'abc#x',
      'abc/../x',
      '@evil.example',
      'javascript:alert(1)',
      'abc%3Dx',
      '<script>',
    ]) {
      expect(Shipyard.edsy.url(bad), isNull, reason: bad);
      expect(Shipyard.coriolis.url(bad), isNull, reason: bad);
    }
  });

  test('the code comes with the ship, and goes with a swap', () {
    final t = ShipTracker()..apply(_loadout);
    final code = t.ship!.buildCode;
    expect(code, encodeShipBuild(_loadout));
    // To a client and back.
    expect(ShipLoadout.tryFromJson(t.ship!.toJson())!.buildCode, code);
    t.apply({'event': 'SetUserShipName', 'UserShipName': 'Space Mum'});
    expect(t.ship!.buildCode, code);
    t.apply({'event': 'ShipyardSwap', 'ShipType': 'python', 'ShipID': 8});
    expect(t.ship!.buildCode, isNull);
  });

  testWidgets('the loadout opens in EDSY and Coriolis', (tester) async {
    final ship = (ShipTracker()..apply(_loadout)).ship;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: LoadoutPanel(ship))),
      ),
    );
    expect(find.text('Open in EDSY'), findsOneWidget);
    expect(find.text('Open in Coriolis'), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LoadoutPanel(ShipLoadout(ship: 'python')),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('shipyard-edsy')), findsNothing);
  });
}
