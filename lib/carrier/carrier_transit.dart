import 'dart:math' as math;

import 'package:edna/cargo/cargo_model.dart' show CargoTracker;
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/frontier/capi_model.dart' show CapiCarrier;

/// Snapshot at departure. Ship cargo and carrier cargo are separate reserves.
/// Neither is in the depot until the commander actually transfers it.
final class CarrierTransit {
  const CarrierTransit({
    required this.label,
    this.depot,
    this.hold,
    this.minimumHold = false,
    this.ship,
    this.usedCapacity,
    this.jumpLimit = 500,
  });

  factory CarrierTransit.atDeparture(
    CarrierTracker tracker,
    CargoTracker cargo,
    CapiCarrier? api, {
    FleetCarrierSnapshot? inventory,
  }) {
    final carrier = tracker.state;
    final id = carrier.id;
    final stored = inventory != null && id != null && inventory.carrier.id == id
        ? inventory
        : null;
    final total = carrier.spaceTotal ?? stored?.carrier.spaceTotal;
    final free = carrier.spaceFree ?? stored?.carrier.spaceFree;
    final limit = carrier.jumpRangeMax;
    final known = api?.marketId == id && id != null ? api : null;
    final name = carrier.name ?? stored?.carrier.name;
    final callsign = carrier.callsign ?? stored?.carrier.callsign;
    final minimum = tracker.knownTritium;
    final hold = stored == null
        ? _tritium(carrier, tracker.cargoTons, known)
        : stored.cargoHasBaseline &&
              !stored.cargoDisagrees &&
              (tracker.cargoTons == null ||
                  tracker.cargoTons == stored.listedCargo)
        ? stored.cargo['tritium'] ?? 0
        : null;
    final confirmed = hold != null && hold >= minimum;
    return CarrierTransit(
      label: [?name, ?callsign].join(' · '),
      depot: tracker.departureFuel ?? stored?.carrier.tritium,
      hold: confirmed
          ? hold
          : minimum > 0
          ? minimum
          : null,
      minimumHold: !confirmed && minimum > 0 && minimum != tracker.cargoTons,
      ship: cargo.hasInventory
          ? cargo.items
                .where((item) => item.symbol == 'tritium' && item.forSale)
                .fold<int>(0, (tons, item) => tons + item.count)
          : null,
      usedCapacity: total != null && free != null && free >= 0 && free <= total
          ? total - free
          : null,
      jumpLimit: limit != null && limit > 0 && limit.isFinite ? limit : 500,
    );
  }

  final String label;
  final int? depot, hold, ship, usedCapacity;
  final bool minimumHold;
  final double jumpLimit;

  // A freshly fetched CAPI manifest can predate several transfers. Match
  // its total to the journal by applying recent movements at this carrier.
  // If different commodities changed hands in equal amounts, several
  // cutoffs may fit. Only use the manifest when they agree on Tritium.
  static int? _tritium(CarrierState carrier, int? expected, CapiCarrier? api) {
    if (expected == 0) return 0;
    final at = api?.cargoAt;
    if (api == null || at == null || expected == null) return null;
    var total = api.cargo.values.fold<int>(0, (sum, n) => sum + n);
    var fuel = api.cargo['tritium'] ?? 0;
    int? matched;
    for (final move in carrier.cargoMoves.reversed) {
      if (move.marketId != carrier.id) continue;
      if (!move.at.isAfter(at) &&
          total == expected &&
          fuel >= 0 &&
          fuel <= total) {
        if (matched != null && matched != fuel) return null;
        matched = fuel;
      }
      total += move.tons;
      if (move.symbol == 'tritium') fuel += move.tons;
    }
    if (total != expected || fuel < 0 || fuel > total) return matched;
    return matched == null || matched == fuel ? fuel : null;
  }

  Map<String, Object?> toJson() => {
    'label': label,
    'depot': ?depot,
    'hold': ?hold,
    if (minimumHold) 'minimumHold': true,
    'ship': ?ship,
    'usedCapacity': ?usedCapacity,
    'jumpLimit': jumpLimit,
  };

  static CarrierTransit? tryFromJson(Object? json) {
    if (json is! Map || json['label'] is! String) return null;
    return CarrierTransit(
      label: json['label'] as String,
      depot: json['depot'] as int?,
      hold: json['hold'] as int?,
      minimumHold: json['minimumHold'] == true,
      ship: json['ship'] as int?,
      usedCapacity: json['usedCapacity'] as int?,
      jumpLimit: (json['jumpLimit'] as num?)?.toDouble() ?? 500,
    );
  }

  /// Conservative NEWP estimate. When a destination has no coordinates,
  /// the view explicitly labels the full-distance assumption.
  CarrierForecast? forecast(double? distance) {
    final tank = depot;
    final load = usedCapacity;
    if (tank == null ||
        tank < 5 ||
        tank > 1000 ||
        load == null ||
        load < 0 ||
        load > 25000 ||
        (hold ?? 0) < 0 ||
        (hold ?? 0) > load ||
        (ship ?? 0) < 0 ||
        (ship ?? 0) > 25000 ||
        !jumpLimit.isFinite ||
        jumpLimit <= 0) {
      return null;
    }
    final mass = 25000 + load + tank;
    final assumed = distance ?? math.min(jumpLimit, _reach(tank, mass));
    if (!assumed.isFinite || assumed < 0 || assumed > jumpLimit) return null;
    // At the exact limit, rounding the inverse calculation back up can
    // otherwise add one extra ton for a partially fuelled jump.
    final burn = distance == null && assumed < jumpLimit
        ? tank
        : _cost(assumed, mass);
    if (burn > tank) return null;
    final remaining = tank - burn;
    return CarrierForecast(
      distance: assumed,
      burn: burn,
      remaining: remaining,
      depotRange: _range(remaining, load, 0, 0),
      withReserves: (hold ?? 0) + (ship ?? 0) > 0
          ? _range(remaining, load, ship ?? 0, hold ?? 0)
          : null,
    );
  }

  static int _cost(double distance, int mass) =>
      5 + (distance * mass / 200000).ceil();

  static double _reach(int fuel, int mass) =>
      math.max(0, fuel - 5) * 200000 / mass;

  CarrierRange _range(int tank, int load, int shipFuel, int holdFuel) {
    var jumps = 0;
    while (true) {
      // Refill after each jump. Ship fuel adds mass only when donated.
      // Moving carrier cargo into the depot leaves total mass unchanged.
      final donated = math.min(1000 - tank, shipFuel);
      tank += donated;
      shipFuel -= donated;
      final transferred = math.min(1000 - tank, holdFuel);
      tank += transferred;
      load -= transferred;
      holdFuel -= transferred;
      final mass = 25000 + load + tank;
      final cost = _cost(jumpLimit, mass);
      if (tank < cost) {
        return (jumps: jumps, ly: jumps * jumpLimit + _reach(tank, mass));
      }
      jumps++;
      tank -= cost;
    }
  }
}

typedef CarrierRange = ({int jumps, double ly});

final class CarrierForecast {
  const CarrierForecast({
    required this.distance,
    required this.burn,
    required this.remaining,
    required this.depotRange,
    required this.withReserves,
  });

  final double distance;
  final int burn, remaining;
  final CarrierRange depotRange;
  final CarrierRange? withReserves;
}
