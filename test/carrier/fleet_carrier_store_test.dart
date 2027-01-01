import 'dart:convert';
import 'dart:io';

import 'package:edna/carrier/carrier_orders.dart';
import 'package:edna/carrier/carrier_history.dart';
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  test(
    'stock corrections preserve reported capacity and subsequent moves',
    () async {
      final directory = await Directory.systemTemp.createTemp('edna-stock-');
      final store = VisitedSystems(
        file: () => File('${directory.path}/galaxy.db'),
      );
      addTearDown(() async {
        await store.close();
        await directory.delete(recursive: true);
      });
      final log = File('${directory.path}/Journal.2026-01-01T120000.01.log');
      var second = 0;
      void append(String event, Map<String, Object?> fields) {
        log.writeAsStringSync(
          '${jsonEncode({'timestamp': DateTime.utc(2026, 1, 1, 12, 0, second++).toIso8601String(), 'event': event, ...fields})}\n',
          mode: FileMode.append,
        );
      }

      append('Commander', {'FID': 'F01', 'Name': 'One'});
      append('CarrierBuy', {
        'CarrierID': 42,
        'Callsign': 'XZJ-4XZ',
        'Location': 'Sol',
      });
      append('CarrierStats', {
        'CarrierID': 42,
        'SpaceUsage': {'Cargo': 12, 'FreeSpace': 900},
      });
      await store.importJournals(directory);
      final revision = await store.fleetCarrierRevision('F01');
      Future<bool> edit(int old, int next) =>
          store.correctCarrierCargo('F01', 42, 'steel', old, next);
      expect(await edit(0, 10), isTrue);
      expect(await store.fleetCarrierRevision('F01'), isNot(revision));
      expect(await edit(0, 12), isFalse);
      expect(await edit(10, -1), isFalse);
      expect(await edit(10, 12), isTrue);
      final corrected = (await store.fleetCarrier('F01'))!;
      expect(corrected.cargo, {'steel': 12});
      expect(corrected.cargoTotal, 12);
      expect(corrected.cargoDisagrees, isFalse);
      expect(corrected.carrier.spaceFree, 900);
      append('MarketBuy', {'MarketID': 42, 'Type': 'Steel', 'Count': 2});
      await store.importJournals(directory);
      expect((await store.fleetCarrier('F01'))!.cargo, {'steel': 10});
      expect(await edit(10, 0), isTrue);
      expect((await store.fleetCarrier('F01'))!.cargo, isEmpty);
    },
  );

  test(
    'carrier history is paged, filtered and removed at decommissioning',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'edna-carrier-history-',
      );
      final store = VisitedSystems(
        file: () => File('${directory.path}/galaxy.db'),
      );
      addTearDown(() async {
        await store.close();
        await directory.delete(recursive: true);
      });
      final log = File('${directory.path}/Journal.2026-01-01T120000.01.log');
      final start = DateTime.utc(2026, 1, 1, 12);
      var second = 0;
      const market = 42;
      void append(String event, Map<String, Object?> fields) {
        log.writeAsStringSync(
          '${jsonEncode({'timestamp': start.add(Duration(seconds: second++)).toIso8601String(), 'event': event, ...fields})}\n',
          mode: FileMode.append,
        );
      }

      append('Commander', {'FID': 'F01', 'Name': 'One'});
      append('CarrierBuy', {
        'CarrierID': market,
        'Callsign': 'XZJ-4XZ',
        'Location': 'Sol',
      });
      for (var i = 0; i < 52; i++) {
        append('CarrierCrewServices', {
          'CarrierID': market,
          'CrewRole': 'Bartender',
          'Operation': ['Activate', 'Pause', 'Resume', 'Deactivate'][i % 4],
        });
      }
      append('CarrierStats', {'CarrierID': market, 'FuelLevel': 300});
      append('CarrierJumpRequest', {
        'CarrierID': market,
        'SystemName': 'Achenar',
      });
      append('CarrierJump', {'MarketID': market, 'StarSystem': 'Achenar'});
      await store.importJournals(directory);
      final first = (await store.carrierHistory('F01', market, {}))!;
      expect(first['events'] as List, hasLength(50));
      expect(first['page'], 1);
      expect(first['pages'], 2);
      final next = {'page': 2, 'through': first['through']};
      append('CarrierNameChange', {'CarrierID': market, 'Name': 'Asuna'});
      await store.importJournals(directory);
      final secondPage = (await store.carrierHistory('F01', market, next))!;
      final rest = (secondPage['events'] as List)
          .map(CarrierHistoryEvent.tryFromJson)
          .toList();
      expect(rest.last!.kind, CarrierHistoryKind.purchase);
      expect(rest, hasLength(5));
      expect(secondPage['page'], 2);
      expect(secondPage['pages'], 2);
      final firstIds = (first['events'] as List)
          .map((row) => row['id'])
          .toSet();
      final secondIds = (secondPage['events'] as List).map((row) => row['id']);
      expect(firstIds.intersection(secondIds.toSet()), isEmpty);
      final filtered = (await store.carrierHistory('F01', market, {
        'kind': CarrierHistoryKind.service.name,
        'start': start.add(const Duration(seconds: 3)).millisecondsSinceEpoch,
        'end': start.add(const Duration(seconds: 5)).millisecondsSinceEpoch,
      }))!;
      expect(filtered['pages'], 1);
      expect(
        (filtered['events'] as List).map(
          (row) => CarrierHistoryEvent.tryFromJson(row)!.action,
        ),
        ['resume', 'pause'],
      );
      expect(
        (await store.carrierHistory('F02', market, {}))!['events'],
        isEmpty,
      );

      append('CarrierStats', {
        'CarrierID': market,
        'Finance': {'TaxRate': 25},
        'SpaceUsage': {'Cargo': 0},
      });
      append('MarketSell', {'MarketID': market, 'Type': 'Steel', 'Count': 3});
      append('CarrierTradeOrder', {
        'CarrierID': market,
        'Commodity': 'steel',
        'SaleOrder': 1,
      });
      append('CarrierDepositFuel', {'CarrierID': market, 'Total': 400});
      append('CarrierFinance', {'CarrierID': market, 'ReserveBalance': 100});
      append('CarrierFinance', {'CarrierID': market, 'TaxRate_refuel': 0});
      append('CarrierStats', {
        'CarrierID': market,
        'Finance': {'TaxRate_refuel': 0, 'TaxRate_repair': 10},
      });
      append('CarrierBankTransfer', {'CarrierID': market, 'Deposit': 200});
      append('CarrierBankTransfer', {'CarrierID': market, 'Withdraw': 42});
      await store.importJournals(directory);
      final carrier = (await store.fleetCarrier('F01'))!;
      expect(carrier.cargo, {'steel': 3});
      expect(carrier.carrier.tritium, 400);
      expect(carrier.carrier.reserve, 100);
      expect(carrier.orders[CarrierMarket.commodity]!.single.quantity, 1);
      final latest = (await store.carrierHistory('F01', market, {}))!;
      final events = (latest['events'] as List).cast<Map<String, Object?>>();
      expect(events.take(5).map((row) => row['action']), [
        'withdraw',
        'deposit',
        'tariff',
        'tariff',
        'name',
      ]);
      expect(events[2], containsPair('subject', 'repair'));
      expect(events[2], containsPair('detail', '25'));
      expect(events[2], containsPair('amount', 10));
      expect(events[3], containsPair('subject', 'refuel'));
      expect(events[3], containsPair('amount', 0));

      final expired =
          DateTime.now()
              .subtract(const Duration(days: 1))
              .millisecondsSinceEpoch ~/
          1000;
      append('CarrierDecommission', {
        'CarrierID': market,
        'ScrapTime': expired,
      });
      append('CarrierCancelDecommission', {'CarrierID': market});
      await store.importJournals(directory);
      expect(await store.fleetCarrier('F01'), isNotNull);
      append('CarrierDecommission', {
        'CarrierID': market,
        'ScrapTime': expired,
      });
      await store.importJournals(directory);
      expect(await store.fleetCarrier('F01'), isNull);
      expect(
        (await store.carrierHistory('F01', market, {}))!['events'],
        isEmpty,
      );
      expect(
        (await store.fleetLocations('F01')).any((location) => location.carrier),
        isFalse,
      );
      await store.readJournalsAgain(directory, onBytes: (_) {});
      expect(await store.fleetCarrier('F01'), isNull);
    },
  );

  test(
    'a Frontier snapshot with the black market off keeps journal orders',
    () {
      final openedAt = DateTime.utc(2026, 12, 19, 20);
      final refreshedAt = DateTime.utc(2026, 12, 19, 21);
      final journal = CarrierOrderChange.fromEvent({
        'event': 'CarrierTradeOrder',
        'CarrierID': 1,
        'BlackMarket': true,
        'Commodity': 'medbstarlube',
        'PurchaseOrder': 1,
        'Price': 8272,
      }, 1)!;
      Map<String, Object?> frontier(List<Object?> purchases) => {
        'commodities': {'purchases': purchases, 'sales': []},
      };
      final inactive = CarrierOrderBook()
        ..loadFrontier(frontier([]), refreshedAt)
        ..apply(journal, openedAt);
      expect(
        inactive.orders[CarrierMarket.blackMarket]!.values.single.quantity,
        1,
      );

      final active = CarrierOrderBook()
        ..loadFrontier(frontier([]), refreshedAt, blackMarketOpen: true)
        ..apply(journal, openedAt);
      expect(active.orders[CarrierMarket.blackMarket], isEmpty);

      final explicit = CarrierOrderBook()
        ..loadFrontier(
          frontier([
            {'name': 'medbstarlube', 'outstanding': 2, 'blackmarket': true},
          ]),
          refreshedAt,
        )
        ..apply(journal, openedAt);
      expect(
        explicit.orders[CarrierMarket.blackMarket]!.values.single.quantity,
        2,
      );
      expect(explicit.orders[CarrierMarket.commodity], isEmpty);
    },
  );

  test(
    'market and bartender replay respect carrier, snapshot and purchase',
    () async {
      final directory = await Directory.systemTemp.createTemp('edna-orders-');
      final db = File('${directory.path}/galaxy.db');
      final journal = File(
        '${directory.path}/Journal.2026-12-19T220000.01.log',
      );
      final store = VisitedSystems(file: () => db)..importerVersion = 2;
      addTearDown(() async {
        await store.close();
        await directory.delete(recursive: true);
      });

      Map<String, Object?> append(
        String event,
        Map<String, Object?> values,
        int second,
      ) {
        final record = {
          'timestamp': DateTime.utc(
            2026,
            12,
            19,
            22,
            0,
            second,
          ).toIso8601String(),
          'event': event,
          ...values,
        };
        journal.writeAsStringSync(
          '${jsonEncode(record)}\n',
          mode: FileMode.append,
        );
        return record;
      }

      const asuna = 3704616192;
      const other = 3704616193;
      append('Commander', {'FID': 'F01', 'Name': 'One'}, 0);
      append('CarrierBuy', {'CarrierID': asuna}, 1);
      append('Location', {
        'Docked': true,
        'StationType': 'FleetCarrier',
        'MarketID': asuna,
      }, 2);
      append('CarrierTradeOrder', {
        'CarrierID': asuna,
        'Commodity': 'steel',
        'SaleOrder': 100,
        'Price': 1234,
      }, 3);
      append('CarrierTradeOrder', {
        'CarrierID': asuna,
        'Commodity': 'gold',
        'PurchaseOrder': 12,
        'Price': 250,
        'BlackMarket': true,
      }, 4);
      final market = append('Market', {'MarketID': asuna}, 5);
      File('${directory.path}/Market.json').writeAsStringSync(
        jsonEncode({
          ...market,
          'Items': [
            {'Name': r'$steel_name;', 'Stock': 64, 'BuyPrice': 1234},
            {'Name': r'$drones_name;', 'Demand': 20, 'SellPrice': 50},
          ],
        }),
      );
      append('MarketBuy', {'MarketID': asuna, 'Type': 'Steel', 'Count': 4}, 5);
      append('MarketBuy', {'MarketID': other, 'Type': 'Steel', 'Count': 10}, 6);
      append('MarketSell', {
        'MarketID': asuna,
        'Type': 'drones',
        'Count': 3,
      }, 7);
      append('CarrierTradeOrder', {
        'CarrierID': asuna,
        'Commodity': 'gold',
        'BlackMarket': true,
        'CancelTrade': true,
      }, 8);
      final bartender = append('FCMaterials', {'MarketID': asuna}, 9);
      final bartenderFile = File('${directory.path}/FCMaterials.json');
      bartenderFile.writeAsStringSync(
        jsonEncode({
          ...bartender,
          'Items': [
            {
              'Name': r'$aerogel_name;',
              'Name_Localised': 'Aerogel',
              'Price': 500,
              'Stock': 10,
            },
            {
              'Name': r'$rdx_name;',
              'Name_Localised': 'RDX',
              'Price': 400,
              'Demand': 5,
            },
          ],
        }),
      );
      append('BuyMicroResources', {
        'MarketID': asuna,
        'MicroResources': [
          {'Name': 'aerogel', 'Count': 2},
        ],
      }, 10);
      append('SellMicroResources', {
        'MarketID': asuna,
        'MicroResources': [
          {'Name': 'rdx', 'Count': 1},
        ],
      }, 11);
      append('FCMaterials', {'MarketID': asuna}, 12);
      append('Commander', {'FID': 'F02', 'Name': 'Two'}, 13);
      append('CarrierBuy', {'CarrierID': other}, 14);
      append('CarrierTradeOrder', {
        'CarrierID': other,
        'Commodity': 'steel',
        'PurchaseOrder': 15,
        'Price': 250,
      }, 15);

      await store.importJournals(directory);
      Map<(String, bool), int> quantities(
        FleetCarrierSnapshot info,
        CarrierMarket board,
      ) => {
        for (final order in info.orders[board] ?? const <CarrierOrder>[])
          (order.symbol, order.buy): order.quantity,
      };
      Future<void> checkOrders() async {
        final info = FleetCarrierSnapshot.tryFromJson(
          (await store.fleetCarrier('F01'))!.toJson(),
        )!;
        expect(quantities(info, CarrierMarket.commodity), {
          ('steel', false): 60,
          ('drones', true): 17,
        });
        expect(
          info.orders[CarrierMarket.commodity]!
              .firstWhere((order) => order.buy)
              .price,
          50,
        );
        expect(quantities(info, CarrierMarket.blackMarket), isEmpty);
        expect(quantities(info, CarrierMarket.bartender), {
          ('aerogel', false): 8,
          ('rdx', true): 4,
        });
        expect(
          quantities(
            (await store.fleetCarrier('F02'))!,
            CarrierMarket.commodity,
          ),
          {('steel', true): 15},
        );
      }

      await checkOrders();
      await bartenderFile.delete();
      await File('${directory.path}/Market.json').delete();
      await store.readJournalsAgain(directory, onBytes: (_) {});
      await checkOrders();

      final beforePurchase = (await store.fleetCarrierRevision('F01'))!;
      final baseline = DateTime.utc(2026, 12, 19, 22, 0, 16);
      expect(
        await store.storeFrontierCarrier(
          'F01',
          beforePurchase,
          CapiCarrier(marketId: asuna, cargo: {'steel': 70}, cargoAt: baseline),
          {},
          baseline,
        ),
        isTrue,
      );
      append('Commander', {'FID': 'F01', 'Name': 'One'}, 17);
      append('CarrierBuy', {'CarrierID': asuna}, 18);
      append('CarrierTradeOrder', {
        'CarrierID': asuna,
        'Commodity': 'tritium',
        'PurchaseOrder': 3,
        'Price': 50000,
      }, 19);
      await store.importJournals(directory);
      Future<void> checkPurchase() async {
        final info = (await store.fleetCarrier('F01'))!;
        expect(info.cargo, isEmpty);
        expect(info.frontierAt, isNull);
        expect(quantities(info, CarrierMarket.commodity), {
          ('tritium', true): 3,
        });
        expect(quantities(info, CarrierMarket.bartender), isEmpty);
        expect(
          quantities(
            (await store.fleetCarrier('F02'))!,
            CarrierMarket.commodity,
          ),
          {('steel', true): 15},
        );
      }

      await checkPurchase();
      await store.readJournalsAgain(directory, onBytes: (_) {});
      await checkPurchase();
      // The orders of a change go with it.
      final rows = sqlite3.open('${directory.path}/galaxy.db');
      addTearDown(rows.close);
      expect(
        rows.select(
          'SELECT 1 FROM fleet_carrier_order_item WHERE order_id NOT IN '
          '(SELECT id FROM fleet_carrier_order) UNION ALL '
          'SELECT 1 FROM fleet_carrier_observation_item i WHERE NOT EXISTS '
          '(SELECT 1 FROM fleet_carrier_observation o WHERE o.market = i.market '
          'AND o.at = i.at AND o.board = i.board)',
        ),
        isEmpty,
      );
      expect(rows.select('SELECT 1 FROM fleet_carrier_order_item'), isNotEmpty);
    },
  );

  test(
    'replay, live journal, and a Frontier refresh share a durable ledger',
    () async {
      final directory = await Directory.systemTemp.createTemp('edna-carrier-');
      final previousPath = visitedSystemsFile;
      final db = File('${directory.path}/galaxy.db');
      visitedSystemsFile = () => db;
      addTearDown(() async {
        visitedSystemsFile = previousPath;
        await directory.delete(recursive: true);
      });

      final log = File('${directory.path}/Journal.2026-12-19T220000.01.log');
      var second = 0;
      void append(String event, Map<String, Object?> fields) {
        final time = DateTime.utc(2026, 12, 19, 22, 0, second++);
        log.writeAsStringSync(
          '${jsonEncode({'timestamp': time.toIso8601String(), 'event': event, ...fields})}\n',
          mode: FileMode.append,
        );
      }

      const asuna = 3704616192;
      const steel = 'Steel';
      append('Commander', {'FID': 'F01', 'Name': 'One'});
      append('CarrierTradeOrder', {
        'CarrierID': asuna,
        'Commodity': 'gold',
        'BlackMarket': true,
        'PurchaseOrder': 3,
      });
      append('CarrierStats', {
        'CarrierID': asuna,
        'CarrierType': 'FleetCarrier',
        'Name': 'Asuna',
        'Callsign': 'XZJ-4XZ',
        'FuelLevel': 100,
        'SpaceUsage': {
          'Cargo': 0,
          'FreeSpace': 20000,
          'TotalCapacity': 25000,
          'Crew': 4670,
          'CargoSpaceReserved': 30,
          'ModulePacks': 200,
          'ShipPacks': 100,
        },
      });
      append('Location', {
        'Docked': true,
        'StationType': 'FleetCarrier',
        'MarketID': asuna,
      });
      append('MarketSell', {'MarketID': asuna, 'Type': steel, 'Count': 20});
      append('MarketBuy', {'MarketID': asuna, 'Type': 'Aluminium', 'Count': 5});
      append('MarketSell', {'MarketID': 444, 'Type': steel, 'Count': 500});
      append('CarrierDepositFuel', {'CarrierID': asuna, 'Total': 175});
      append('RefuelAll', {'Amount': 25});
      append('CarrierStats', {
        'CarrierID': asuna,
        'FuelLevel': 175,
        'SpaceUsage': {'Cargo': 15},
      });

      await VisitedSystems.importAtStartup(
        directory,
        onBytes: (_) {},
        importerVersion: 2,
      );
      final store = VisitedSystems(file: () => db)..importerVersion = 2;
      addTearDown(store.close);
      var snapshot = (await store.fleetCarrier('F01'))!;
      expect(snapshot.carrier.name, 'Asuna');
      expect(snapshot.carrier.tritium, 175);
      expect(snapshot.carrier.spaceFree, 20005);
      expect(snapshot.cargo, {'steel': 20, 'aluminium': -5});
      expect(snapshot.cargoTotal, 15);
      expect(snapshot.listedCargo, 15);
      expect(snapshot.cargoDisagrees, isTrue);
      expect(await store.fleetCarrier('F02'), isNull);

      final beforeRefresh = (await store.fleetCarrierRevision('F01'))!;
      final requestedAt = DateTime.utc(2026, 12, 19, 22, 0, second);
      final refreshed = CapiCarrier(
        marketId: asuna,
        cargo: {'steel': 15},
        cargoAt: requestedAt,
        fuel: 175,
        freeSpace: -1302,
      );
      expect(
        await store.storeFrontierCarrier(
          'F01',
          beforeRefresh,
          refreshed,
          const {
            'finance': {
              'taxation': 25,
              'service_taxation': {'refuel': 10},
              'bankReservedBalance': 1000,
              'maintenance': 5000000,
            },
            'servicesCrew': {
              'blackmarket': {'status': 'ok'},
            },
            'orders': {
              'commodities': {'purchases': [], 'sales': []},
            },
          },
          requestedAt,
        ),
        isTrue,
      );
      snapshot = (await store.fleetCarrier('F01'))!;
      expect(snapshot.cargo, {'steel': 15});
      expect(snapshot.cargoDisagrees, isFalse);
      expect(snapshot.carrier.spaceFree, 20005);
      expect(snapshot.carrier.serviceTariffs, isEmpty);
      expect(snapshot.carrier.reserve, isNull);
      expect(snapshot.carrier.services, isEmpty);
      expect(snapshot.details['finance'], {'maintenance': 5000000});
      expect(snapshot.details.containsKey('servicesCrew'), isFalse);
      expect(snapshot.orders[CarrierMarket.blackMarket]!.single.quantity, 3);

      final beforeMove = (await store.fleetCarrierRevision('F01'))!;
      second++;
      append('CargoTransfer', {
        'Transfers': [
          {'Direction': 'tocarrier', 'Type': steel, 'Count': 3},
          {'Direction': 'tocarrier', 'Type': steel, 'Count': 3},
        ],
      });
      await store.importJournals(directory);
      expect(
        await store.storeFrontierCarrier(
          'F01',
          beforeMove,
          refreshed,
          const {},
          requestedAt.add(const Duration(seconds: 10)),
        ),
        isFalse,
      );
      await store.importJournals(directory);
      snapshot = (await store.fleetCarrier('F01'))!;
      expect(snapshot.cargo, {'steel': 21});
      expect(snapshot.cargoTotal, 21);
      expect(snapshot.carrier.spaceFree, 19999);

      append('CarrierCrewServices', {
        'CarrierID': asuna,
        'CrewRole': 'BlackMarket',
        'Operation': 'Activate',
      });
      await store.importJournals(directory);
      snapshot = (await store.fleetCarrier('F01'))!;
      expect(snapshot.carrier.blackMarketOpen, isTrue);
      expect(snapshot.orders[CarrierMarket.blackMarket]!.single.quantity, 3);
      expect(snapshot.carrier.spaceFree, 19749);

      append('MarketBuy', {'MarketID': asuna, 'Type': steel, 'Count': 5});
      await store.importJournals(directory);
      expect((await store.fleetCarrier('F01'))!.carrier.spaceFree, 19754);
      append('MarketSell', {'MarketID': asuna, 'Type': steel, 'Count': 2});
      await store.importJournals(directory);
      snapshot = (await store.fleetCarrier('F01'))!;
      expect(snapshot.carrier.spaceFree, 19754);
      expect(snapshot.cargo, {'steel': 18});
      expect(snapshot.cargoTotal, 18);

      append('CarrierStats', {
        'CarrierID': asuna,
        'SpaceUsage': {'Cargo': 18, 'FreeSpace': 19000},
      });
      await store.importJournals(directory);
      expect((await store.fleetCarrier('F01'))!.carrier.spaceFree, 19000);

      await store.close();
      await VisitedSystems.importAtStartup(
        directory,
        onBytes: (_) {},
        importerVersion: 2,
      );
      final roundTrip = (await store.fleetCarrier('F01'))!;
      final decoded = FleetCarrierSnapshot.tryFromJson(roundTrip.toJson())!;
      expect(decoded.cargo, {'steel': 18});
      expect(decoded.carrier.spaceFree, 19000);
      expect(decoded.carrier.spaceServices, 4920);
      expect(decoded.carrier.spacePacks, 300);
      expect(decoded.modulePackSpace, 200);
      expect(decoded.shipPackSpace, 100);
      expect(decoded.carrier.spaceReserved, 8);
      await store.readJournalsAgain(directory, onBytes: (_) {});
      snapshot = (await store.fleetCarrier('F01'))!;
      expect(snapshot.cargo, {'steel': 18});
      expect(snapshot.carrier.spaceFree, 19000);
    },
  );
}
