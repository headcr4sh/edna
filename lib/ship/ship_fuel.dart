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

/// Single-jump ranges in light years, without a temporary FSD boost.
/// Only the maximum comes directly from the journal. Both standard loads
/// use a full main tank. The auxiliary reservoir never enters the equation.
({double? laden, double? unladen, double? maximum, double? current})
estimateJumpRanges(
  final ShipLoadout? ship, {
  final double? fuel,
  final double? cargo,
}) {
  final drive = _jumpProfile(ship);
  final hold = ship?.cargoCapacity;
  final load = cargo ?? (hold == 0 ? 0.0 : null);
  final maximum = ship?.maxJumpRange;
  return (
    laden: hold == null || hold < 0
        ? null
        : drive?.range(drive.capacity, hold.toDouble()),
    unladen: drive?.range(drive.capacity, 0),
    maximum: maximum != null && maximum.isFinite && maximum > 0
        ? maximum
        : null,
    current:
        fuel != null &&
            fuel.isFinite &&
            fuel >= 0 &&
            load != null &&
            load.isFinite &&
            load >= 0
        ? drive?.range(math.min(fuel, drive.capacity), load)
        : null,
  );
}

/// Estimates main-tank fuel left after the current and following jumps.
double? estimateFuelAfterTwoJumps({
  required final ShipLoadout? ship,
  required final double? fuel,
  required final double? currentDistance,
  required final double? nextDistance,
  final double? cargo,
}) {
  if (fuel == null ||
      !fuel.isFinite ||
      fuel < 0 ||
      currentDistance == null ||
      !currentDistance.isFinite ||
      currentDistance <= 0 ||
      nextDistance == null ||
      !nextDistance.isFinite ||
      nextDistance <= 0) {
    return null;
  }
  final drive = _jumpProfile(ship);
  if (drive == null) return null;
  final load = cargo != null && cargo.isFinite && cargo > 0 ? cargo : 0.0;
  double remaining(final double level, final double distance) {
    if (level <= 0) return 0;
    final loadedRange = drive.range(level, load);
    final burn =
        math.min(level, drive.jumpFuel) *
        math.pow(math.min(1, distance / loadedRange), drive.power);
    return math.max(0, level - burn);
  }

  return remaining(
    remaining(math.min(fuel, drive.capacity), currentDistance),
    nextDistance,
  );
}

// The journal gives the maximum range with an empty hold and one jump's
// fuel. Only the FSD contribution scales with mass. A Guardian booster adds
// a fixed distance. See doc/fandom-wiki.md for fuel limits and exponents.
({
  double capacity,
  double jumpFuel,
  double power,
  double Function(double level, double cargo) range,
})?
_jumpProfile(final ShipLoadout? ship) {
  final capacity = ship?.fuelMain;
  final dryMass = ship?.unladenMass;
  final maximumRange = ship?.maxJumpRange;
  if (ship == null ||
      capacity == null ||
      !capacity.isFinite ||
      capacity <= 0 ||
      dryMass == null ||
      !dryMass.isFinite ||
      dryMass <= 0 ||
      maximumRange == null ||
      !maximumRange.isFinite ||
      maximumRange <= 0) {
    return null;
  }

  final fsd = ship.frameShiftDrive;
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
  final power = symbol == _caspianDrive ? 2.5025 : 2 + 0.15 * (size - 2);
  return (
    capacity: capacity,
    jumpFuel: jumpFuel,
    power: power,
    range: (level, cargo) {
      if (level <= 0) return 0;
      final range =
          (maximumRange - boost) * referenceMass / (dryMass + cargo + level);
      // Below one full jump's fuel, reduced mass no longer means more range.
      final scale = level < jumpFuel
          ? math.pow(level / jumpFuel, 1 / power)
          : 1;
      return range * scale + boost;
    },
  );
}

// The Caspian's 8A Mk II has its own fuel limit and exponent (see doc/edsm.md).
const _caspianDrive =
    'int_hyperdrive_overcharge_size8_class5_overchargebooster_mkii';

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
  if (symbol == _caspianDrive) return 6.8;
  final grade = 'EDCBA'.indexOf(rating);
  if (grade < 0) return null;
  final table = symbol.startsWith('int_hyperdrive_overcharge_')
      ? _scoFuel
      : _fsdFuel;
  return table[size]?[grade];
}
