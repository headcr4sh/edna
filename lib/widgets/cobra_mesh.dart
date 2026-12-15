import 'dart:ui' show Offset;

/// Cobra Mk III in model space, with the nose along positive Z.
const vertices = <(int, int, int)>[
  (32, 0, 76),
  (-32, 0, 76),
  (0, 26, 24),
  (-120, -3, -8),
  (120, -3, -8),
  (-88, 16, -40),
  (88, 16, -40),
  (128, -8, -40),
  (-128, -8, -40),
  (0, 26, -40),
  (-32, -24, -40),
  (32, -24, -40),
  (-36, 8, -40),
  (-8, 12, -40),
  (8, 12, -40),
  (36, 8, -40),
  (36, -12, -40),
  (8, -16, -40),
  (-8, -16, -40),
  (-36, -12, -40),
  (0, 0, 76),
  (0, 0, 90),
  (-80, -6, -40),
  (-80, 6, -40),
  (-88, 0, -40),
  (80, 6, -40),
  (88, 0, -40),
  (80, -6, -40),
];

/// Pairs of vertex indices.
const edges = <(int, int)>[
  (0, 1),
  (0, 4),
  (1, 3),
  (3, 8),
  (4, 7),
  (6, 7),
  (6, 9),
  (5, 9),
  (5, 8),
  (2, 5),
  (2, 6),
  (3, 5),
  (4, 6),
  (1, 2),
  (0, 2),
  (8, 10),
  (10, 11),
  (7, 11),
  (1, 10),
  (0, 11),
  (1, 5),
  (0, 6),
  (20, 21),
  (12, 13),
  (18, 19),
  (14, 15),
  (16, 17),
  (15, 16),
  (14, 17),
  (13, 18),
  (12, 19),
  (2, 9),
  (22, 24),
  (23, 24),
  (22, 23),
  (25, 26),
  (26, 27),
  (25, 27),
];

/// Boundary edge indices, counterclockwise as seen from outside.
const polygons = <List<int>>[
  [14, 13, 0],
  [9, 20, 13],
  [14, 21, 10],
  [20, 11, 2],
  [1, 12, 21],
  [9, 31, 7],
  [6, 31, 10],
  [11, 8, 3],
  [4, 5, 12],
  [5, 17, 16, 15, 8, 7, 6], // Rear panel
  [2, 3, 15, 18], // Non-planar
  [0, 18, 16, 19],
  [19, 17, 4, 1], // Non-planar
];

/// The nose detail belongs to both front faces. The outlets and triangles
/// belong to the rear panel. These lines never form part of a face boundary.
const detailEdgesByPolygon = <int, List<int>>{
  0: [22],
  9: [23, 24, 25, 26, 27, 28, 29, 30, 32, 33, 34, 35, 36, 37],
  11: [22],
};

/// Resolve the winding once. Consecutive edges meet at a polygon vertex.
final _corners = [
  for (final face in polygons)
    [
      for (final (i, edge) in face.indexed)
        _sharedVertex(edge, face[(i + 1) % face.length]),
    ],
];

int _sharedVertex(final int first, final int second) {
  final (a, b) = edges[first];
  final (c, d) = edges[second];
  return a == c || a == d ? a : b;
}

enum EdgeStyle { hidden, outline, detail }

/// Classify each edge once, even when two visible faces share it.
List<EdgeStyle> visibleEdges(final List<Offset> points) {
  final styles = List.filled(edges.length, EdgeStyle.hidden);
  for (final (index, corners) in _corners.indexed) {
    // Use the entire projected boundary for the two non-planar quads too.
    // Screen Y increases downwards, so front faces have negative signed area.
    var area = 0.0;
    var a = points[corners.last];
    for (final corner in corners) {
      final b = points[corner];
      area += a.dx * b.dy - a.dy * b.dx;
      a = b;
    }
    if (area >= 0) continue;
    for (final edge in polygons[index]) {
      styles[edge] = styles[edge] == EdgeStyle.hidden
          ? EdgeStyle.outline
          : EdgeStyle.detail;
    }
    for (final edge in detailEdgesByPolygon[index] ?? const <int>[]) {
      styles[edge] = EdgeStyle.detail;
    }
  }
  return styles;
}
