import 'dart:math' as math;

import 'package:edna/ship/module_catalogue.dart' show fdevModules;
import 'package:edna/ship/ship_model.dart' show ShipLoadout;

/// The share of the ship's main tank which is filled, if both values are known.
double? fuelTankShare(final double? fuel, final double? capacity) {
  if (fuel == null ||
      !fuel.isFinite ||
      capacity == null ||
      !capacity.isFinite ||
      capacity <= 0) {
    return null;
  }
  return (fuel / capacity).clamp(0, 1).toDouble();
}

/// E.D.N.A.'s refuelling reminder at a quarter tank or on the game's warning.
bool needsRefuelling({
  required final bool lowFuel,
  required final double? tankShare,
}) => lowFuel || (tankShare != null && tankShare < 0.25);

/// Estimates main-tank fuel left after the current and following jumps.
///
/// The journal gives the maximum range with an empty hold and one jump's
/// fuel. Scale its FSD range to the loaded mass and use the drive's fuel
/// exponent to estimate each burn. See `doc/fandom-wiki.md` for the data.
double? estimateFuelAfterTwoJumps({
  required final ShipLoadout? ship,
  required final double? fuel,
  required final double? currentDistance,
  required final double? nextDistance,
  final double? cargo,
  final double? reservoir,
}) {
  final capacity = ship?.fuelMain;
  final dryMass = ship?.unladenMass;
  final maximumRange = ship?.maxJumpRange;
  if (ship == null ||
      fuel == null ||
      !fuel.isFinite ||
      fuel < 0 ||
      capacity == null ||
      !capacity.isFinite ||
      capacity <= 0 ||
      dryMass == null ||
      !dryMass.isFinite ||
      dryMass <= 0 ||
      maximumRange == null ||
      !maximumRange.isFinite ||
      maximumRange <= 0 ||
      currentDistance == null ||
      !currentDistance.isFinite ||
      currentDistance <= 0 ||
      nextDistance == null ||
      !nextDistance.isFinite ||
      nextDistance <= 0) {
    return null;
  }

  final fsd = ship.modules
      .where((m) => m.slot.toLowerCase() == 'frameshiftdrive')
      .firstOrNull;
  final symbol = fsd?.item.toLowerCase();
  final info = fdevModules[symbol];
  if (info == null) return null;
  final (size, rating, _, _) = info;
  final ratedFuel = fsd?.maxFuelPerJump ?? _stockFuel(symbol!, size, rating);
  if (ratedFuel == null || !ratedFuel.isFinite || ratedFuel <= 0) return null;
  final jumpFuel = math.min(capacity, ratedFuel);
  final booster = ship.modules
      .where(
        (m) =>
            m.on != false &&
            (m.health ?? 1) > 0 &&
            m.item.toLowerCase().startsWith('int_guardianfsdbooster_'),
      )
      .firstOrNull;
  final boosterSize = fdevModules[booster?.item.toLowerCase()]?.$1;
  const boostBySize = {1: 4.0, 2: 6.0, 3: 7.75, 4: 9.25, 5: 10.5};
  final boost = boostBySize[boosterSize] ?? 0;
  if (maximumRange <= boost) return null;

  final referenceMass = dryMass + jumpFuel;
  final extraMass = _knownMass(cargo) + _knownMass(reservoir);
  final power = 2 + 0.15 * (size - 2);
  double remaining(final double level, final double distance) {
    final loadedRange =
        (maximumRange - boost) * referenceMass / (dryMass + extraMass + level) +
        boost;
    final burn =
        jumpFuel * math.pow(math.min(1, distance / loadedRange), power);
    return math.max(0, level - burn);
  }

  return remaining(
    remaining(math.min(fuel, capacity), currentDistance),
    nextDistance,
  );
}

double _knownMass(final double? mass) =>
    mass != null && mass.isFinite && mass > 0 ? mass : 0;

// Stock fuel limits, in rating order E, D, C, B, A.
const _fsdFuel = {
  2: [0.6, 0.6, 0.6, 0.8, 0.9],
  3: [1.2, 1.2, 1.2, 1.5, 1.8],
  4: [2.0, 2.0, 2.0, 2.5, 3.0],
  5: [3.3, 3.3, 3.3, 4.1, 5.0],
  6: [5.3, 5.3, 5.3, 6.6, 8.0],
  7: [8.5, 8.5, 8.5, 10.6, 12.8],
};
const _scoFuel = {
  2: [0.6, 0.9, 0.9, 0.9, 1.0],
  3: [1.2, 1.8, 1.8, 1.8, 1.9],
  4: [2.0, 3.0, 3.0, 3.0, 3.2],
  5: [3.3, 5.0, 5.0, 5.0, 5.2],
  6: [5.3, 8.0, 8.0, 8.0, 8.3],
  7: [8.5, 12.8, 12.8, 12.8, 13.1],
  8: [13.6, 20.4, 20.4, 20.4, 20.7],
};

double? _stockFuel(final String symbol, final int size, final String rating) {
  if (symbol ==
      'int_hyperdrive_overcharge_size8_class5_overchargebooster_mkii') {
    return 6.8;
  }
  final grade = 'EDCBA'.indexOf(rating);
  if (grade < 0) return null;
  final table = symbol.startsWith('int_hyperdrive_overcharge_')
      ? _scoFuel
      : _fsdFuel;
  return table[size]?[grade];
}
