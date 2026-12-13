import 'dart:math' as math;

const _edge = 80;
const _originX = -49985;
const _originY = -40985;
const _originZ = -24105;
const _width = 2048;
const _height = 1024;

int _index(final double v, final int origin) => ((v - origin) / _edge).floor();

int _morton(final int x, final int y, final int z) {
  var cell = 0;
  for (var bit = 10; bit >= 0; bit--) {
    final octant =
        ((x >> bit) & 1) | (((z >> bit) & 1) << 1) | (((y >> bit) & 1) << 2);
    cell = cell * 8 + octant;
  }
  return cell;
}

/// Morton ID of the 80-ly cell at this position in the game's grid.
/// Y takes the highest bit of each octant so the result fits in 32 bits.
int? galaxyCell(final double x, final double y, final double z) {
  if (!x.isFinite || !y.isFinite || !z.isFinite) return null;
  final ix = _index(x, _originX);
  final iy = _index(y, _originY);
  final iz = _index(z, _originZ);
  if (ix < 0 ||
      ix >= _width ||
      iy < 0 ||
      iy >= _height ||
      iz < 0 ||
      iz >= _width) {
    return null;
  }
  return _morton(ix, iy, iz);
}

/// Cells touching the bounding box of a sphere with the given centre.
List<int> galaxyCellsAround(
  final double x,
  final double y,
  final double z,
  final double radius,
) {
  if (!x.isFinite ||
      !y.isFinite ||
      !z.isFinite ||
      !radius.isFinite ||
      radius < 0) {
    return const [];
  }
  final minX = math.max(0, _index(x - radius, _originX));
  final minY = math.max(0, _index(y - radius, _originY));
  final minZ = math.max(0, _index(z - radius, _originZ));
  final maxX = math.min(_width - 1, _index(x + radius, _originX));
  final maxY = math.min(_height - 1, _index(y + radius, _originY));
  final maxZ = math.min(_width - 1, _index(z + radius, _originZ));
  return [
    for (var ix = minX; ix <= maxX; ix++)
      for (var iy = minY; iy <= maxY; iy++)
        for (var iz = minZ; iz <= maxZ; iz++) _morton(ix, iy, iz),
  ];
}
