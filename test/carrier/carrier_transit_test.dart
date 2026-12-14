import 'package:edna/cargo/cargo_model.dart';
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/frontier/capi_model.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _stats(int tons, {int fuel = 746}) => {
  'event': 'CarrierStats',
  'timestamp': '2026-12-14T13:13:00Z',
  'CarrierID': 34,
  'Name': 'Carrier',
  'Callsign': 'ABC-123',
  'FuelLevel': fuel,
  'SpaceUsage': {
    'Cargo': tons,
    'TotalCapacity': 25000,
    'FreeSpace': 18629 - tons,
  },
};

Map<String, dynamic> _transfer(int tons, {String type = 'tritium'}) => {
  'event': 'CargoTransfer',
  'timestamp': '2026-12-14T13:13:25Z',
  'Transfers': [
    {
      'Type': type,
      'Count': tons.abs(),
      'Direction': tons > 0 ? 'tocarrier' : 'toship',
    },
  ],
};

CapiCarrier _manifest(int fuel, {int id = 34, int other = 48}) => CapiCarrier(
  marketId: id,
  callsign: 'ABC-123',
  fuel: 913,
  cargo: {'tritium': fuel, 'gold': other},
  cargoAt: DateTime.utc(2026, 12, 14, 13, 15, 56),
);

void main() {
  late CarrierTracker tracker;
  late CargoTracker cargo;
  CarrierTransit snapshot([CapiCarrier? api]) =>
      CarrierTransit.atDeparture(tracker, cargo, api);
  setUp(() {
    cargo = CargoTracker();
    tracker = CarrierTracker()
      ..apply({
        'event': 'Docked',
        'StationType': 'FleetCarrier',
        'MarketID': 34,
      });
  });

  test(
    'two transfers and a donation count once even with a lagging manifest',
    () {
      const deposit = {
        'event': 'CarrierDepositFuel',
        'CarrierID': 34,
        'Amount': 254,
        'Total': 1000,
      };
      tracker
        ..apply(_stats(1505))
        ..apply(_transfer(-1302))
        ..apply(deposit)
        ..apply(_transfer(-155))
        ..apply(_stats(48, fuel: 1000))
        ..apply({
          'event': 'CarrierJumpRequest',
          'CarrierID': 34,
          'SystemName': 'Destination',
          'DepartureTime': '2026-12-14T13:33:00Z',
        })
        ..apply({
          'event': 'CarrierLocation',
          'CarrierID': 34,
          'StarSystem': 'Destination',
          'timestamp': '2026-12-14T13:33:00Z',
        });
      cargo.apply(
        {'event': 'Cargo', 'Vessel': 'Ship', 'Count': 1203},
        companion: {
          'Inventory': [
            {'Name': 'tritium', 'Count': 1203},
          ],
        },
      );
      final ride = snapshot(_manifest(1457));
      expect(ride.label, 'Carrier · ABC-123');
      expect(ride.depot, 1000);
      expect(ride.ship, 1203);
      expect(ride.hold, 0);
      expect(ride.usedCapacity, 6419);
      final offline = snapshot();
      expect(offline.hold, isNull);
      expect(
        offline.forecast(500)?.withReserves,
        ride.forecast(500)?.withReserves,
      );
      expect(snapshot(_manifest(500)).hold, isNull);
      expect(snapshot(_manifest(1457, id: 43)).hold, isNull);
      expect(
        CarrierTransit.tryFromJson(ride.toJson())!.toJson(),
        ride.toJson(),
      );
    },
  );

  test(
    'journal alone establishes a lower bound and detects missing movements',
    () {
      tracker
        ..apply(_stats(203))
        ..apply(_transfer(1302))
        ..apply(_stats(1505));
      expect(snapshot().hold, 1302);
      expect(snapshot().minimumHold, isTrue);
      expect(snapshot(_manifest(1457)).hold, 1457);
      expect(snapshot(_manifest(1457)).minimumHold, isFalse);
      expect(snapshot(_manifest(0, other: 1505)).hold, 1302);
      tracker.apply(_transfer(-200));
      expect(snapshot().hold, 1102);
      tracker.apply(_stats(800));
      expect(snapshot().hold, isNull);
      tracker
        ..apply(_stats(0))
        ..apply(_transfer(20));
      expect(snapshot().hold, 20);
      expect(snapshot().minimumHold, isFalse);
    },
  );

  test(
    'unloading before the first CarrierStats still contributes to reserves',
    () {
      tracker
        ..apply(_transfer(1302))
        ..apply(_stats(1505));
      expect(snapshot().hold, 1302);
      expect(snapshot().minimumHold, isTrue);
    },
  );

  test('a same-tonnage swap can make a cached manifest ambiguous', () {
    tracker
      ..apply(_stats(300))
      ..apply(_transfer(-100))
      ..apply(_transfer(100, type: 'gold'));
    expect(snapshot(_manifest(200, other: 100)).hold, isNull);
  });

  test(
    'ship reserve follows the current inventory, including an empty hold',
    () {
      expect(snapshot().ship, isNull);
      cargo.apply({
        'event': 'Cargo',
        'Inventory': [
          {'Name': 'Tritium', 'Count': 80},
          {'Name': 'tritium', 'Count': 9, 'MissionID': 14},
          {'Name': 'hydrogenfuel', 'Count': 10},
        ],
      });
      cargo.apply({'event': 'Cargo', 'Vessel': 'SRV', 'Count': 0});
      expect(snapshot().ship, 80);
      cargo.apply({'event': 'CarrierDepositFuel', 'Amount': 80});
      expect(snapshot().ship, isNull);
      cargo.apply({'event': 'Cargo', 'Vessel': 'Ship', 'Count': 0});
      expect(snapshot().ship, 0);
      cargo.apply({'event': 'Cargo', 'Count': 90});
      expect(snapshot().ship, isNull);
    },
  );

  test(
    'range accounts for the consumed mass and replenishes after arrival',
    () {
      const ride = CarrierTransit(
        label: '',
        depot: 831,
        usedCapacity: 7876,
        hold: 1457,
        ship: 1203,
      );
      final result = ride.forecast(473.58)!;
      expect(result.burn, 85);
      expect(result.remaining, 746);
      expect(result.depotRange.jumps, 8);
      expect(result.depotRange.ly, closeTo(4188.38, 0.01));
      expect(result.withReserves!.jumps, 38);
      expect(result.withReserves!.ly, closeTo(19355.78, 0.01));
      final shipOnly = const CarrierTransit(
        label: '',
        depot: 1000,
        usedCapacity: 6419,
        ship: 1203,
      ).forecast(null)!;
      expect(shipOnly.distance, 500);
      expect(shipOnly.burn, 87);
      expect(shipOnly.depotRange.jumps, 10);
      expect(shipOnly.withReserves!.jumps, 24);
      expect(shipOnly.withReserves!.ly, closeTo(12254.26, 0.01));
    },
  );

  test(
    'low depot bounds the assumed jump and missing readings stay absent',
    () {
      const low = CarrierTransit(
        label: '',
        depot: 20,
        usedCapacity: 100,
        ship: 500,
      );
      final result = low.forecast(null)!;
      expect(result.distance, lessThan(500));
      expect(result.remaining, 0);
      expect(result.depotRange.ly, 0);
      expect(result.withReserves!.jumps, greaterThan(0));
      expect(low.forecast(0)!.burn, 5);
      expect(low.forecast(500), isNull);
      expect(low.forecast(double.nan), isNull);
      expect(const CarrierTransit(label: '', depot: 1000).forecast(50), isNull);
      expect(
        const CarrierTransit(label: '', usedCapacity: 3000).forecast(50),
        isNull,
      );
    },
  );
}
