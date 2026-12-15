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

/// The contiguous Morton interval containing a SystemAddress boxel. A
/// through D fit in a single cell. Every step above D spans eight times as
/// many cells. System numbers above the coordinate fields are ignored.
(int, int) boxelCells(final int address) {
  final code = address & 7;
  final x = (address >> (30 - 2 * code)) & (16383 >> code);
  final y = (address >> (17 - code)) & (8191 >> code);
  final z = (address >> 3) & (16383 >> code);
  int cellIndex(int axis) => code < 3 ? axis >> (3 - code) : axis << (code - 3);
  final first = _morton(cellIndex(x), cellIndex(y), cellIndex(z));
  final count = code <= 3 ? 1 : 1 << (3 * (code - 3));
  return (first, first + count - 1);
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
  return galaxyCellsInBox(
    x - radius,
    y - radius,
    z - radius,
    x + radius,
    y + radius,
    z + radius,
  );
}

/// Morton IDs covering an axis-aligned box, including its upper boundary.
/// [include] can clip each cell by its lower corner and edge length in ly.
List<int> galaxyCellsInBox(
  final double x0,
  final double y0,
  final double z0,
  final double x1,
  final double y1,
  final double z1, {
  final bool Function(double x, double y, double z, double edge)? include,
}) {
  final minX = math.max(0, _index(x0, _originX));
  final minY = math.max(0, _index(y0, _originY));
  final minZ = math.max(0, _index(z0, _originZ));
  final maxX = math.min(_width - 1, _index(x1, _originX));
  final maxY = math.min(_height - 1, _index(y1, _originY));
  final maxZ = math.min(_width - 1, _index(z1, _originZ));
  return [
    for (var ix = minX; ix <= maxX; ix++)
      for (var iy = minY; iy <= maxY; iy++)
        for (var iz = minZ; iz <= maxZ; iz++)
          if (include == null ||
              include(
                (_originX + ix * _edge).toDouble(),
                (_originY + iy * _edge).toDouble(),
                (_originZ + iz * _edge).toDouble(),
                _edge.toDouble(),
              ))
            _morton(ix, iy, iz),
  ];
}

/// Search occupied Morton ranges nearest first. Once a leaf gives a distance,
/// skip every cube whose closest point is already farther than that system.
void searchGalaxyCells(
  final double x,
  final double y,
  final double z, {
  required final bool Function(int first, int last) occupied,
  required final double Function(int cell) nearestSquared,
}) {
  _bestGalaxyCell(
    occupied: occupied,
    bound: (lowX, lowY, lowZ, edge) {
      final dx = x - x.clamp(lowX, lowX + edge);
      final dy = y - y.clamp(lowY, lowY + edge);
      final dz = z - z.clamp(lowZ, lowZ + edge);
      return dx * dx + dy * dy + dz * dz;
    },
    score: nearestSquared,
  );
}

double _bestGalaxyCell({
  required final bool Function(int first, int last) occupied,
  required final double Function(int x, int y, int z, int edge) bound,
  required final double Function(int cell) score,
}) {
  var best = double.infinity;
  void visit(
    final int first,
    final int width,
    final int x0,
    final int y0,
    final int z0,
  ) {
    if (width == 1) {
      best = math.min(best, score(first));
      return;
    }
    final half = width ~/ 2;
    final edge = half * _edge;
    final span = half * half * half;
    final children = <({int start, int x, int y, int z, double distance})>[];
    // The highest Y bit is always zero in the 2048 x 1024 x 2048 grid.
    final count = width == _width ? 4 : 8;
    for (var octant = 0; octant < count; octant++) {
      final lowX = x0 + (octant & 1) * edge;
      final lowY = y0 + ((octant >> 2) & 1) * edge;
      final lowZ = z0 + ((octant >> 1) & 1) * edge;
      final d = bound(lowX, lowY, lowZ, edge);
      if (d <= best) {
        children.add((
          start: first + octant * span,
          x: lowX,
          y: lowY,
          z: lowZ,
          distance: d,
        ));
      }
    }
    children.sort((a, b) => a.distance.compareTo(b.distance));
    for (final child in children) {
      if (child.distance > best) break;
      if (occupied(child.start, child.start + span - 1)) {
        visit(child.start, half, child.x, child.y, child.z);
      }
    }
  }

  visit(0, _width, _originX, _originY, _originZ);
  return best;
}
