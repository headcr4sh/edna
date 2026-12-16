import 'dart:math' as math;

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_path.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

typedef OrreryHit = ({OrreryNode node, bool orbit});
typedef _Symbol = ({OrreryNode node, OrreryDisc disc, double depth});
typedef _Caption = ({OrreryNode node, Offset start, double depth});

String orreryName(OrreryNode node) => node.isBarycentre
    ? tr('Barycentre {id}', {'id': node.body.id})
    : node.body.name;

/// One perspective projection shared by drawing and pointer picking.
final class OrreryScene extends CustomPainter {
  OrreryScene(
    this.view,
    this.system,
    this.positions,
    this.selected,
    Offset? pointer,
  ) {
    final viewport = Offset.zero & view.size;
    final minimum = <OrreryNode, double>{};
    for (final entry in positions.entries) {
      final node = entry.key;
      final position = entry.value;
      final depth = view.depth(position);
      // Positions are in parent-first order. In the overview a whole moon
      // system can fit inside its parent's enlarged symbol. Resolve it as
      // the camera approaches, without hiding transits at true scale.
      final limit = minimum[node.parent];
      final orbit = node.orbit;
      final unresolved =
          limit != null &&
          orbit != null &&
          orbit.a * (1 + orbit.e) < limit &&
          node != selected;
      for (final child in node.children) {
        final orbit = child.orbit;
        if (orbit == null) continue;
        _paths[child] = OrreryPath(view, position, orbit);
        if (!orbit.timed && child.visible) _pathLabel(child, position, orbit);
      }
      if (node.isBarycentre) {
        if (unresolved) {
          minimum[node] = limit;
          continue;
        }
        final point = _screen(position);
        if (point != null && viewport.inflate(10).contains(point)) {
          _centres[node] = point;
        }
      } else if (node.visible) {
        final disc = OrreryDisc.project(view, position, node.body);
        if (disc == null ||
            !viewport.inflate(2 * disc.outerRadius).contains(disc.center)) {
          continue;
        }
        if (disc.enlarged) {
          minimum[node] = disc.radius * depth / _focalPixels;
          if (unresolved) continue;
        }
        _symbols.add((node: node, disc: disc, depth: depth));
      }
    }
    _symbols.sort((a, b) => b.depth.compareTo(a.depth));
    hovered = pointer == null ? null : pick(pointer);
  }

  final ViewProjection view;
  double get _focalPixels => view.size.height * view.focalLength / 2;
  final String system;
  final Map<OrreryNode, OrbitPoint> positions;
  final OrreryNode? selected;
  late final OrreryHit? hovered;
  final _symbols = <_Symbol>[];
  final _centres = <OrreryNode, Offset>{};
  final _paths = <OrreryNode, OrreryPath>{};
  final _pathLabels = <OrreryNode, Rect>{};
  final _captions = <_Caption>[];

  bool _active(OrreryNode node) => selected == node || hovered?.node == node;

  OrreryHit? pick(Offset pointer) {
    OrreryHit? result;
    var nearest = double.infinity;
    for (final entry in _centres.entries) {
      final d = (entry.value - pointer).distance;
      if (d <= 8 && d < nearest) {
        nearest = d;
        result = (node: entry.key, orbit: false);
      }
    }
    if (result != null) return result;
    // The frontmost solid disc wins. Only use the extra pick margin if
    // there is no actual disc under the pointer.
    for (final s in _symbols.reversed) {
      final d = s.disc.distanceTo(pointer);
      if (d <= s.disc.radius) return (node: s.node, orbit: false);
      if (d < nearest && d < math.max(10, s.disc.radius + 4)) {
        nearest = d;
        result = (node: s.node, orbit: false);
      }
    }
    if (result != null) return result;
    for (final entry in _pathLabels.entries) {
      if (entry.value.contains(pointer)) return (node: entry.key, orbit: true);
    }
    for (final entry in _paths.entries) {
      final distance = entry.value.distanceTo(pointer, 5);
      if (distance < nearest) {
        nearest = distance;
        result = (node: entry.key, orbit: true);
      }
    }
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _grid(canvas);
    for (final entry in _paths.entries) {
      if (!_active(entry.key)) _drawPath(canvas, entry.key, entry.value.path);
    }
    for (final entry in _paths.entries) {
      if (_active(entry.key)) _drawPath(canvas, entry.key, entry.value.path);
    }
    for (final s in _symbols) {
      _drawBody(canvas, s);
    }
    for (final entry in _centres.entries) {
      _drawCentre(canvas, entry.key, entry.value);
    }
    _labels(canvas, size);
    canvas.restore();
  }

  void _drawPath(Canvas canvas, OrreryNode node, Path path) {
    final orbit = node.orbit!;
    final active = _active(node);
    final over = hovered?.node == node && hovered!.orbit;
    final color = over
        ? Colors.white
        : active
        ? EdnaTheme.orange
        : node.body.kind == BodyKind.star
        ? const Color(0xB1E2B889)
        : const Color(0x998AC9E1);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = over
          ? 2.4
          : active
          ? 1.6
          : 1
      ..color = !over && orbit.a > view.distance * 2
          ? color.withValues(alpha: .28)
          : color;
    if (orbit.timed) {
      canvas.drawPath(path, pen);
    } else {
      final dashed = Path();
      for (final segment in path.computeMetrics()) {
        for (double d = 0; d < segment.length; d += 11) {
          dashed.addPath(segment.extractPath(d, d + 6), Offset.zero);
        }
      }
      canvas.drawPath(dashed, pen);
    }
  }

  void _drawBody(Canvas canvas, _Symbol symbol) {
    final (:node, :disc, depth: _) = symbol;
    final body = node.body;
    canvas.save();
    disc.transform(canvas);
    BodyGlyph.paintAt(
      canvas,
      Offset.zero,
      body,
      disc.radius / BodyGlyph.discRadius(body.kind, 1),
    );
    if (_active(node)) {
      final radius = disc.radius + math.min(7, disc.radius * .52) + 3;
      canvas.drawPath(
        BodyGlyph.discPath(Offset.zero, radius),
        Paint()
          ..color = node == selected ? EdnaTheme.orange : Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
    canvas.restore();
  }

  // A quartered centre-of-mass marker stays visible even inside a star.
  void _drawCentre(Canvas canvas, OrreryNode node, Offset point) {
    final ink = Paint()..color = const Color(0xFF04131B);
    canvas.drawCircle(point, 7.5, ink);
    ink.color = node == selected
        ? EdnaTheme.orange
        : _active(node)
        ? Colors.white
        : const Color(0xFF62DBEF);
    final box = Rect.fromCircle(center: point, radius: 6);
    for (final angle in [0.0, math.pi]) {
      canvas.drawArc(box, angle, math.pi / 2, true, ink);
    }
    canvas.drawCircle(
      point,
      6,
      ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  // Undated paths have no disc. Attach their label to the right-hand
  // extremum in the camera's horizontal direction, independent of clipping.
  void _pathLabel(OrreryNode node, OrbitPoint focus, KeplerOrbit orbit) {
    final m = view.matrix;
    final right = (x: m[0], y: m[4], z: m[8]);
    final angle = math.atan2(
      right.dot(orbit.q) * orbit.b,
      right.dot(orbit.p) * orbit.a,
    );
    final edge = focus + orbit.at(angle);
    final point = _screen(edge);
    if (point == null || !view.size.contains(point)) return;
    final start = point + const Offset(5, 0);
    _captions.add((node: node, start: start, depth: view.depth(edge)));
    final text = _text(node, selected == node);
    _pathLabels[node] = (start.translate(0, -text.height / 2) & text.size)
        .inflate(3);
    text.dispose();
  }

  TextPainter _text(OrreryNode node, bool active, [double opacity = 1]) {
    final name = orreryName(node);
    final label = !active && name.startsWith('$system ')
        ? name.substring(system.length + 1)
        : name;
    return TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: EdnaTheme.fontFamily,
          fontSize: active ? EdnaTheme.fontBody : EdnaTheme.fontSmall,
          fontWeight: active ? FontWeight.bold : FontWeight.w500,
          color: node == selected
              ? EdnaTheme.orange
              : const Color(0xFFE0EDF3).withValues(alpha: opacity),
          shadows: const [Shadow(blurRadius: 4, color: Colors.black)],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(1, view.size.width - 12));
  }

  void _labels(Canvas canvas, Size size) {
    final captions =
        [
          ..._captions,
          for (final (:node, :disc, :depth) in _symbols)
            (
              node: node,
              start: disc.center.translate(
                disc.extentX + math.min(7, disc.extentX * .52) + 7,
                0,
              ),
              depth: depth,
            ),
          for (final entry in _centres.entries)
            if (_active(entry.key))
              (
                node: entry.key,
                start: entry.value.translate(12, 0),
                depth: 0.0,
              ),
        ]..sort(
          (a, b) => _active(a.node) == _active(b.node)
              ? a.depth.compareTo(b.depth)
              : _active(a.node)
              ? -1
              : 1,
        );
    // Keep the side and offset fixed. Give the nearest label priority and
    // paint it last, without making other labels jump to another quadrant.
    final labels = <({TextPainter text, Rect box})>[];
    for (final (:node, :start, depth: _) in captions) {
      if (!size.contains(start)) continue;
      final active = _active(node);
      var text = _text(node, active);
      final box = start.translate(0, -text.height / 2) & text.size;
      if (!active) {
        var overlap = 0.0;
        for (final label in labels) {
          final shared = box.intersect(label.box);
          if (!shared.isEmpty) {
            overlap = math.max(
              overlap,
              shared.width * shared.height / (box.width * box.height),
            );
          }
        }
        if (overlap > 0) {
          text.dispose();
          text = _text(node, false, 1 - .72 * math.min(1, overlap * 2));
        }
      }
      labels.add((text: text, box: box));
    }
    for (final label in labels.reversed) {
      label.text.paint(canvas, label.box.topLeft);
      label.text.dispose();
    }
  }

  Offset? _screen(OrbitPoint p) =>
      view.project(p, clipViewport: false, clipDepth: false);

  void _grid(Canvas canvas) {
    final grid = GalaxyGrid(view);
    final radius = grid.radius;
    final major = Path(), minor = Path();
    void line(Path path, OrbitPoint a, OrbitPoint b) {
      final near = view.distance * .08;
      final da = view.depth(a), db = view.depth(b);
      if (da <= near && db <= near) return;
      if (da < near) a = a + (b - a) * ((near - da) / (db - da));
      if (db < near) b = b + (a - b) * ((near - db) / (da - db));
      final start = _screen(a)!, end = _screen(b)!;
      path.moveTo(start.dx, start.dy);
      path.lineTo(end.dx, end.dy);
    }

    final (x: cx, y: cy, z: cz) = grid.center;
    for (var i = -34; i <= 34; i++) {
      final path = i % 5 == 0 ? major : minor;
      final x = cx + grid.step * i, z = cz + grid.step * i;
      line(path, (x: x, y: cy, z: cz - radius), (x: x, y: cy, z: cz + radius));
      line(path, (x: cx - radius, y: cy, z: z), (x: cx + radius, y: cy, z: z));
    }
    final horizon = (view.elevation.abs() / .15).clamp(0, 1);
    for (final path in [major, minor]) {
      final opacity = (path == major ? .4 : .19) * horizon;
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .75
          ..shader = RadialGradient(
            radius: .76 * view.size.aspectRatio.clamp(1, 2),
            colors: [
              const Color(0xFF4596AA).withValues(alpha: opacity),
              const Color(0x004596AA),
            ],
          ).createShader(Offset.zero & view.size),
      );
    }
  }

  @override
  bool shouldRepaint(OrreryScene oldDelegate) => true;
}
