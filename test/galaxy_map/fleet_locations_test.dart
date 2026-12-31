import 'dart:convert';
import 'dart:io';

import 'package:edna/fleet/fleet_manifest.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/player_state/player_state.dart' show PlayerState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show databaseFactoryFfi;

void main() {
  test('only a confirmed move of this carrier moves its stored ships', () {
    final fleet = FleetManifest()
      ..apply({
        'event': 'CarrierLocation',
        'CarrierID': 34,
        'StarSystem': 'Sol',
        'SystemAddress': 91,
      })
      ..apply({
        'event': 'CarrierStats',
        'CarrierType': 'FleetCarrier',
        'CarrierID': 34,
        'Callsign': 'ABC-123',
        'Name': 'Home',
      })
      ..apply({
        'event': 'StoredShips',
        'MarketID': 34,
        'StarSystem': 'Sol',
        'ShipsHere': [
          {'ShipID': 1, 'ShipType': 'sidewinder'},
        ],
        'ShipsRemote': [
          {
            'ShipID': 2,
            'ShipType': 'krait_mkii',
            'ShipMarketID': 40,
            'StarSystem': 'Lave',
          },
          {'ShipID': 3, 'ShipType': 'python', 'InTransit': true},
        ],
      })
      ..apply({
        'event': 'CarrierJumpRequest',
        'CarrierID': 34,
        'SystemName': 'Pending',
      })
      ..apply({
        'event': 'CarrierLocation',
        'CarrierType': 'SquadronCarrier',
        'CarrierID': 44,
        'StarSystem': 'Squadron',
      })
      ..apply({
        'event': 'CarrierJump',
        'MarketID': 55,
        'StarSystem': 'Visitor',
      });
    final old = fleet.locations();
    expect(old.map((item) => item.address), ['91', '91', null]);
    expect(old.first.label, 'Home · ABC-123');
    expect(old.first.carrier, isTrue);
    expect(old.last.system, 'Lave');
    fleet.apply({
      'event': 'CarrierLocation',
      'CarrierType': 'FleetCarrier',
      'CarrierID': 34,
      'StarSystem': 'Destination',
      'SystemAddress': 92,
    });
    final moved = fleet.locations();
    expect(moved.map((item) => item.system), [
      'Destination',
      'Destination',
      'Lave',
    ]);
    expect(moved[1].station, 'ABC-123');
  });

  test('carrier purchase and legacy event fields identify personal assets', () {
    final fleet = FleetManifest()
      ..apply({
        'event': 'CarrierBuy',
        'Location': 'Sol',
        'SystemAddress': 123,
        'CarrierID': 34,
        'Callsign': 'ABC-123',
      })
      ..apply({
        'event': 'CarrierNameChange',
        '': 'SquadronCarrier',
        'CarrierID': 44,
        'Name': 'Unrelated',
      })
      ..apply({
        'event': 'StoredShips',
        'ShipsRemote': [
          {'ShipID': 2, 'ShipType': 'python', 'StarSystem': 'Lave'},
        ],
      })
      ..apply({'event': 'SellShipOnRebuy', 'SellShipId': 2});
    expect(fleet.locations().single.address, '123');
    expect(fleet.locations().single.label, 'ABC-123');
  });

  test('remote ships travel with their own carrier via ShipMarketID', () {
    final fleet = FleetManifest()
      ..apply({
        'event': 'StoredShips',
        'ShipsRemote': [
          {
            'ShipID': 2,
            'ShipType': 'krait_mkii',
            'ShipMarketID': 40,
            'StarSystem': 'Lave',
          },
        ],
      })
      ..apply({'event': 'CarrierStats', 'CarrierID': 40})
      ..apply({'event': 'CarrierJump', 'MarketID': 40, 'StarSystem': 'Sol'});
    expect(fleet.locations().map((item) => item.system), ['Sol', 'Sol']);
    fleet.apply({'event': 'ShipyardTransfer', 'ShipID': 2});
    expect(fleet.locations().single.carrier, isTrue);
  });

  test(
    'server sections retain exact addresses on clients and clear on disconnect',
    () {
      final session = SessionStorage();
      addTearDown(session.clear);
      session.setFleetLocations(const [
        FleetLocation(
          system: 'Sol',
          address: '9007199254740993',
          label: 'Home',
          carrier: true,
        ),
      ]);
      final sections = StateSections.instance;
      final data =
          jsonDecode(jsonEncode(sections.produceAll())) as Map<String, dynamic>;
      session.clear();
      sections.applyAll(data);
      expect(session.fleetLocations.single.address, '9007199254740993');
      expect(session.fleetLocations.single.carrier, isTrue);
      sections.applyAll(null);
      expect(session.fleetLocations, isEmpty);
    },
  );

  group('galaxy.db', () {
    late Directory dir;
    late File database;
    late File journal;
    late VisitedSystems visited;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('edna_fleet');
      database = File('${dir.path}/galaxy.db');
      journal = File('${dir.path}/Journal.2026-12-01T120000.01.log');
      visited = VisitedSystems(file: () => database);
    });

    tearDown(() async {
      await visited.close();
      dir.deleteSync(recursive: true);
    });

    test(
      'a shipyard swap persists across restarts without sharing the fleet between FIDs',
      () async {
        journal.writeAsStringSync(
          '{"event":"Commander","FID":"F1"}\n'
          '{"event":"LoadGame","ShipID":4,"ShipName":"My ship"}\n'
          '{"event":"Docked","MarketID":6,"StarSystem":"Sol","SystemAddress":77}\n'
          '{"event":"StoredShips","MarketID":6,"StarSystem":"Sol","ShipsHere":'
          '[{"ShipID":3,"ShipType":"python"}]}\n',
        );
        expect(await visited.importJournals(dir), 0);
        await visited.close();
        journal.writeAsStringSync(
          '{"event":"ShipyardSwap","MarketID":6,"ShipID":3,"StoreShipID":4,"StoreOldShip":"sidewinder"}\n'
          '{"event":"Commander","FID":"F2"}\n'
          '{"event":"CarrierLocation","CarrierID":8,"StarSystem":"Lave","SystemAddress":66}\n',
          mode: FileMode.append,
        );
        expect(await visited.importJournals(dir), 0);
        final ship = (await visited.fleetLocations('F1')).single;
        expect(ship.address, '77');
        expect(ship.label, contains('My ship'));
        expect((await visited.fleetLocations('F2')).single.address, '66');
        expect(await visited.fleetLocations('F3'), isEmpty);
        expect(await visited.all(), isEmpty);
        journal.writeAsStringSync(
          '{"event":"Commander","FID":"F1"}\n'
          '{"event":"ShipyardSell","SellShipID":4}\n',
          mode: FileMode.append,
        );
        await visited.importJournals(dir);
        expect(await visited.fleetLocations('F1'), isEmpty);
      },
    );

    test('the fleets older versions saved are kept, or made anew', () async {
      journal.writeAsStringSync(
        '{"event":"Commander","FID":"F1"}\n'
        '{"timestamp":"2026-12-01T12:00:00Z","event":"LoadGame","FID":"F1","Ship":"Asp","ShipID":4}\n'
        '{"timestamp":"2026-12-01T12:01:00Z","event":"StoredShips","MarketID":6,"StarSystem":"Sol","ShipsHere":'
        '[{"ShipID":3,"ShipType":"python"}]}\n',
      );
      await visited.importJournals(dir);
      await visited.close();
      // As version 22 kept it. The journals of the second one are gone.
      final old = await databaseFactoryFfi.openDatabase(database.path);
      await old.insert('commander', {'fid': 'F2', 'name': 'Gone'});
      await old.execute(
        'CREATE TABLE galaxy_fleet (commander_id TEXT PRIMARY KEY, '
        'snapshot TEXT NOT NULL)',
      );
      for (final id in ['F1', 'F2']) {
        await old.insert('galaxy_fleet', {
          'commander_id': id,
          'snapshot':
              '{"version":2,"ships":[{"id":9,"type":"adder","system":"Diso"}],'
              '"active":{"id":4,"type":"asp"},"sold":{"3":"2026-12-01T10:00:00Z"}}',
        });
      }
      for (final table in PlayerState.tables) {
        await old.execute('DELETE FROM ${table.name}');
      }
      await old.execute('DELETE FROM player_state');
      await old.execute('PRAGMA user_version = 22');
      await old.close();
      visited.importerVersion = 1;
      await visited.importJournals(dir);
      final fleet = (await visited.fleetManifest('F1'))!;
      expect(fleet.active!.type, 'Asp');
      expect(fleet.ships.map((s) => s.id), [4, 3]);
      final gone = (await visited.fleetManifest('F2'))!;
      expect(gone.ships.map((s) => s.id), [4, 9]);
      expect(gone.active!.type, 'asp');
      expect(gone.goneSince(3, DateTime.utc(2026, 12)), isTrue);
    });

    test('a name-only report needs one match across both indexes', () async {
      const name = 'Phroea Hype FB-M b37-0';
      journal.writeAsStringSync(
        '{"event":"Commander","FID":"F1"}\n'
        '{"event":"StoredShips","ShipsRemote":['
        '{"ShipID":1,"ShipType":"adder","StarSystem":"PHROEA HYPE FB-M B37-0"}]}\n',
      );
      await visited.importJournals(dir);
      await visited.upsertSystems(const [
        GalaxySystem(
          address: 745039993665,
          name: name,
          x: 5518,
          y: -824,
          z: -6664,
        ),
      ]);
      expect(
        (await visited.fleetLocations('F1')).single.address,
        '745039993665',
      );
      await visited.upsertSystems(const [
        GalaxySystem(address: 42, name: name, x: 1, y: 1, z: 1),
      ]);
      expect((await visited.fleetLocations('F1')).single.address, isNull);
    });

    test('ships get unambiguous addresses, also after a restart', () async {
      journal.writeAsStringSync(
        '{"event":"Commander","FID":"F1"}\n'
        '{"event":"Location","timestamp":"2026-12-01T12:00:00Z","StarPos":[0,0,0],'
        '"StarSystem":"Sol","SystemAddress":101}\n'
        '{"event":"StoredShips","ShipsRemote":['
        '{"ShipID":1,"ShipType":"python","StarSystem":"Lave"},'
        '{"ShipID":2,"ShipType":"adder","StarSystem":"Twins"},'
        '{"ShipID":3,"ShipType":"adder","StarSystem":"Missing"}]}\n',
      );
      expect(await visited.importJournals(dir), 1);
      await visited.upsertSystems(const [
        GalaxySystem(address: 101, name: 'Updated', x: 1, y: 1, z: 1),
        GalaxySystem(address: 102, name: 'Lave', x: 2, y: 2, z: 2),
        GalaxySystem(address: 103, name: 'Twins', x: 3, y: 3, z: 3),
        GalaxySystem(address: 104, name: 'Twins', x: 4, y: 4, z: 4),
      ]);
      await visited.close();
      expect(await visited.importJournals(dir), 0);
      final fleet = await visited.fleetLocations('F1');
      expect(fleet.map((item) => item.address), ['102', null, null]);
      expect((await visited.all()).single.name, 'Updated');
      await visited.close();
      journal.deleteSync();
      expect(await visited.importJournals(dir), 0);
      expect(await visited.fleetLocations('F1'), hasLength(3));
    });
  });
}
