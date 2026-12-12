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
