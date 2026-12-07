import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

/// Which part of the galaxy is on screen: the point of the galaxy in the
/// middle of the widget and how many pixels a light year is.
///
/// The map looks down on the galactic plane: `x` of a system goes to the right
/// and `z` - towards the galactic centre - up the screen.
final class GalaxyViewport {
  const GalaxyViewport({
    required this.centerX,
    required this.centerZ,
    required this.pixelsPerLy,
  });

  final double centerX;
  final double centerZ;
  final double pixelsPerLy;

  /// The whole galaxy fits a phone: about 100,000 light years.
  static const double minScale = 0.003;

  /// A system next to the next, a few light years in 100 pixels.
  static const double maxScale = 40;

  Offset toScreen(final double x, final double z, final Size size) => Offset(
    size.width / 2 + (x - centerX) * pixelsPerLy,
    size.height / 2 - (z - centerZ) * pixelsPerLy,
  );

  (double, double) toWorld(final Offset p, final Size size) => (
    centerX + (p.dx - size.width / 2) / pixelsPerLy,
    centerZ - (p.dy - size.height / 2) / pixelsPerLy,
  );

  GalaxyViewport movedByPixels(final Offset delta) => GalaxyViewport(
    centerX: centerX - delta.dx / pixelsPerLy,
    centerZ: centerZ + delta.dy / pixelsPerLy,
    pixelsPerLy: pixelsPerLy,
  );

  /// Zooms by [factor], keeping the point of the galaxy under [focus] under it.
  GalaxyViewport zoomed(
    final double factor,
    final Offset focus,
    final Size size,
  ) {
    final scale = (pixelsPerLy * factor).clamp(minScale, maxScale);
    final (wx, wz) = toWorld(focus, size);
    return GalaxyViewport(
      centerX: wx - (focus.dx - size.width / 2) / scale,
      centerZ: wz + (focus.dy - size.height / 2) / scale,
      pixelsPerLy: scale,
    );
  }

  GalaxyViewport withScale(final double scale) => GalaxyViewport(
    centerX: centerX,
    centerZ: centerZ,
    pixelsPerLy: scale.clamp(minScale, maxScale),
  );
}

/// The galaxy as the player has seen it: the route they flew, the systems they
/// visited and - zoomed in - the systems around them. Drag to move, pinch or
/// scroll to zoom, tap a system to see what is known of it.
///
/// What is shown comes from the player journal, from the systems visited in
/// earlier sessions and from EDSM, see `GalaxyService`.
class GalaxyMapPage extends StatelessWidget {
  const GalaxyMapPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: EdnaTheme.bgBlack,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          return GalaxyMapView(map: session.galaxyMap ?? const GalaxyMap());
        },
      ),
    );
  }
}

class GalaxyMapView extends StatefulWidget {
  const GalaxyMapView({super.key, required this.map});

  final GalaxyMap map;

  @override
  State<GalaxyMapView> createState() => _GalaxyMapViewState();
}

class _GalaxyMapViewState extends State<GalaxyMapView> {
  GalaxyViewport? _view;
  GalaxySystem? _selected;
  String? _centeredOn;

  GalaxyViewport get _viewport =>
      _view ??
      const GalaxyViewport(centerX: 0, centerZ: 12000, pixelsPerLy: 0.006);

  /// Centres the map on the player the first time a system is known, and again
  /// whenever the player left for another one while the map was following.
  @override
  void didUpdateWidget(final GalaxyMapView old) {
    super.didUpdateWidget(old);
    _followIfNeeded();
  }

  @override
  void initState() {
    super.initState();
    _followIfNeeded();
  }

  void _followIfNeeded() {
    final current = widget.map.current;
    if (current == null || _centeredOn == current.name) return;
    // Do not pull the map away from where the player looks: only the first
    // system and a jump while the player has not moved the map.
    if (_view == null || _centeredOn != null && !_userMoved) {
      _view = GalaxyViewport(
        centerX: current.x,
        centerZ: current.z,
        pixelsPerLy: _view?.pixelsPerLy ?? 1.5,
      );
    }
    _centeredOn = current.name;
  }

  bool _userMoved = false;

  void _recenter({final double? scale}) {
    final current = widget.map.current;
    if (current == null) return;
    setState(() {
      _userMoved = false;
      _view = GalaxyViewport(
        centerX: current.x,
        centerZ: current.z,
        pixelsPerLy: scale ?? _viewport.pixelsPerLy,
      );
    });
  }

  void _zoomBy(final double factor, final Size size) => setState(() {
    _userMoved = true;
    _view = _viewport.zoomed(factor, size.center(Offset.zero), size);
  });

  /// The system nearest to [position] within a finger's width, if any.
  GalaxySystem? _hit(final Offset position, final Size size) {
    GalaxySystem? best;
    var bestDistance = 20.0;
    void consider(final Iterable<GalaxySystem> systems) {
      for (final s in systems) {
        final d = (_viewport.toScreen(s.x, s.z, size) - position).distance;
        if (d < bestDistance) {
          bestDistance = d;
          best = s;
        }
      }
    }

    consider(galaxyLandmarks);
    if (_viewport.pixelsPerLy >= _nearbyScale) consider(widget.map.nearby);
    consider(widget.map.visited);
    final current = widget.map.current;
    if (current != null) consider([current]);
    return best;
  }

  /// From this zoom on, the systems around the player are drawn.
  static const double _nearbyScale = 0.8;

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (final context, final constraints) {
      final size = constraints.biggest;
      final view = _viewport;
      Offset? lastFocal;
      double lastScale = 1;
      return Stack(
        children: [
          Positioned.fill(
            child: Listener(
              onPointerSignal: (final event) {
                if (event is PointerScrollEvent) {
                  setState(() {
                    _userMoved = true;
                    _view = view.zoomed(
                      math.exp(-event.scrollDelta.dy / 300),
                      event.localPosition,
                      size,
                    );
                  });
                }
              },
              child: GestureDetector(
                onScaleStart: (final d) {
                  lastFocal = d.localFocalPoint;
                  lastScale = 1;
                },
                onScaleUpdate: (final d) => setState(() {
                  _userMoved = true;
                  var next = _viewport;
                  if (lastFocal != null) {
                    next = next.movedByPixels(d.localFocalPoint - lastFocal!);
                  }
                  lastFocal = d.localFocalPoint;
                  if (d.scale != lastScale && lastScale != 0) {
                    next = next.zoomed(
                      d.scale / lastScale,
                      d.localFocalPoint,
                      size,
                    );
                  }
                  lastScale = d.scale;
                  _view = next;
                }),
                onTapUp: (final d) =>
                    setState(() => _selected = _hit(d.localPosition, size)),
                child: CustomPaint(
                  painter: GalaxyPainter(
                    map: widget.map,
                    view: view,
                    selected: _selected,
                    accent: EdnaTheme.orange,
                    showNearby: view.pixelsPerLy >= _nearbyScale,
                  ),
                  size: size,
                ),
              ),
            ),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: Column(
              children: [
                _MapButton(
                  icon: Icons.add,
                  tooltip: 'Zoom in',
                  onPressed: () => _zoomBy(1.6, size),
                ),
                _MapButton(
                  icon: Icons.remove,
                  tooltip: 'Zoom out',
                  onPressed: () => _zoomBy(1 / 1.6, size),
                ),
                _MapButton(
                  icon: Icons.my_location,
                  tooltip: 'Where I am',
                  onPressed: widget.map.current == null
                      ? null
                      : () => _recenter(scale: 1.5),
                ),
                _MapButton(
                  icon: Icons.blur_circular,
                  tooltip: 'The whole galaxy',
                  onPressed: () => setState(() {
                    _userMoved = true;
                    _view = const GalaxyViewport(
                      centerX: 0,
                      centerZ: 12000,
                      pixelsPerLy: 0.0045,
                    );
                  }),
                ),
              ],
            ),
          ),
          Positioned(left: 12, top: 8, child: _Header(map: widget.map)),
          Positioned(
            left: 12,
            bottom: 12,
            child: _ScaleBar(pixelsPerLy: view.pixelsPerLy),
          ),
          if (_selected != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 40,
              child: _SystemCard(
                system: _selected!,
                from: widget.map.current,
                onClose: () => setState(() => _selected = null),
              ),
            ),
        ],
      );
    },
  );
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: EdnaTheme.panelBg.withValues(alpha: 0.85),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: EdnaTheme.panelBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: IconButton(
        icon: Icon(icon, color: EdnaTheme.orange),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.map});

  final GalaxyMap map;

  @override
  Widget build(final BuildContext context) {
    final current = map.current;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg.withValues(alpha: 0.85),
        border: Border.all(color: EdnaTheme.panelBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            current?.name ?? 'Position unknown',
            style: TextStyle(
              color: EdnaTheme.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            '${map.visited.length} systems visited',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ScaleBar extends StatelessWidget {
  const _ScaleBar({required this.pixelsPerLy});

  final double pixelsPerLy;

  @override
  Widget build(final BuildContext context) {
    final ly = niceDistance(80 / pixelsPerLy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatLightYears(ly),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Container(width: ly * pixelsPerLy, height: 3, color: EdnaTheme.orange),
      ],
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard({
    required this.system,
    required this.from,
    required this.onClose,
  });

  final GalaxySystem system;
  final GalaxySystem? from;
  final VoidCallback onClose;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final here = from != null && from!.name == system.name;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        border: Border.all(color: EdnaTheme.panelBorder, width: 1.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  system.name,
                  style: TextStyle(
                    color: EdnaTheme.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${system.x.toStringAsFixed(1)} / '
                  '${system.y.toStringAsFixed(1)} / '
                  '${system.z.toStringAsFixed(1)} ly',
                  style: theme.bodySmall,
                ),
                if (from != null && !here)
                  Text(
                    '${formatLightYears(system.distanceTo(from!))} '
                    'from ${from!.name}',
                    style: theme.bodySmall,
                  ),
                if (here) Text('You are here', style: theme.bodySmall),
                if (system.visits != null)
                  Text(
                    'Visited ${system.visits}×'
                    '${system.lastVisit == null ? '' : ', last on '
                              '${system.lastVisit!.toLocal().toString().substring(0, 10)}'}',
                    style: theme.bodySmall,
                  ),
              ],
            ),
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }
}

/// [ly] rounded down to 1, 2 or 5 times a power of ten: a length for a scale
/// bar.
double niceDistance(final double ly) {
  if (ly <= 0 || ly.isNaN || ly.isInfinite) return 1;
  final magnitude = math.pow(10, (math.log(ly) / math.ln10).floor()).toDouble();
  final n = ly / magnitude;
  return magnitude * (n >= 5 ? 5 : (n >= 2 ? 2 : 1));
}

String formatLightYears(final double ly) {
  if (ly >= 1000) {
    final k = ly / 1000;
    return '${k.toStringAsFixed(k >= 10 || k == k.roundToDouble() ? 0 : 1)} kly';
  }
  if (ly >= 10) return '${ly.toStringAsFixed(0)} ly';
  if (ly >= 1) return '${ly.toStringAsFixed(1)} ly';
  return '${ly.toStringAsFixed(2)} ly';
}

/// Draws [map] in [view].
class GalaxyPainter extends CustomPainter {
  GalaxyPainter({
    required this.map,
    required this.view,
    required this.selected,
    required this.accent,
    required this.showNearby,
  });

  final GalaxyMap map;
  final GalaxyViewport view;
  final GalaxySystem? selected;
  final Color accent;
  final bool showNearby;

  /// The disc of the galaxy: its centre (Sagittarius A*) and its radius.
  static const double _discX = 25;
  static const double _discZ = 25900;
  static const double _discRadius = 45000;

  @override
  void paint(final Canvas canvas, final Size size) {
    canvas.clipRect(Offset.zero & size);
    _disc(canvas, size);
    _grid(canvas, size);
    _visited(canvas, size);
    if (showNearby) _nearby(canvas, size);
    _trail(canvas, size);
    _landmarks(canvas, size);
    _current(canvas, size);
    final s = selected;
    if (s != null) {
      final p = view.toScreen(s.x, s.z, size);
      canvas.drawCircle(
        p,
        10,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white,
      );
    }
  }

  void _disc(final Canvas canvas, final Size size) {
    final centre = view.toScreen(_discX, _discZ, size);
    final radius = _discRadius * view.pixelsPerLy;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        centre,
        math.max(radius, 1),
        [
          accent.withValues(alpha: 0.22),
          accent.withValues(alpha: 0.07),
          accent.withValues(alpha: 0.0),
        ],
        const [0, 0.55, 1],
      );
    canvas.drawCircle(centre, radius, paint);
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = accent.withValues(alpha: 0.18),
    );
  }

  /// Lines every 1, 2 or 5 × 10ⁿ light years, as far apart as 60 pixels.
  void _grid(final Canvas canvas, final Size size) {
    final step = niceDistance(60 / view.pixelsPerLy);
    final (left, top) = view.toWorld(Offset.zero, size);
    final (right, bottom) = view.toWorld(Offset(size.width, size.height), size);
    final paint = Paint()
      ..color = EdnaTheme.panelBorder.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    final line = Paint()..color = EdnaTheme.panelBorder;
    for (var x = (left / step).floor() * step; x <= right; x += step) {
      final sx = view.toScreen(x, 0, size).dx;
      canvas.drawLine(
        Offset(sx, 0),
        Offset(sx, size.height),
        x == 0 ? line : paint,
      );
    }
    for (var z = (bottom / step).floor() * step; z <= top; z += step) {
      final sy = view.toScreen(0, z, size).dy;
      canvas.drawLine(
        Offset(0, sy),
        Offset(size.width, sy),
        z == 0 ? line : paint,
      );
    }
  }

  void _visited(final Canvas canvas, final Size size) {
    final paint = Paint()..color = accent.withValues(alpha: 0.75);
    final radius = view.pixelsPerLy > 0.5 ? 2.5 : 1.5;
    for (final s in map.visited) {
      final p = view.toScreen(s.x, s.z, size);
      if (_onScreen(p, size)) canvas.drawCircle(p, radius, paint);
    }
  }

  void _nearby(final Canvas canvas, final Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    final labels = view.pixelsPerLy >= 3;
    for (final s in map.nearby) {
      final p = view.toScreen(s.x, s.z, size);
      if (!_onScreen(p, size)) continue;
      canvas.drawCircle(p, 1.6, paint);
      if (labels) _label(canvas, s.name, p + const Offset(5, -5), 10, 0.55);
    }
  }

  void _trail(final Canvas canvas, final Size size) {
    if (map.trail.length < 2) return;
    final n = map.trail.length;
    for (var i = 1; i < n; i++) {
      final a = view.toScreen(map.trail[i - 1].x, map.trail[i - 1].z, size);
      final b = view.toScreen(map.trail[i].x, map.trail[i].z, size);
      // The route fades towards the past.
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 1.5
          ..color = accent.withValues(alpha: 0.2 + 0.7 * i / n),
      );
    }
  }

  void _landmarks(final Canvas canvas, final Size size) {
    for (final s in galaxyLandmarks) {
      final p = view.toScreen(s.x, s.z, size);
      if (!_onScreen(p, size)) continue;
      canvas.drawCircle(
        p,
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: 0.8),
      );
      _label(canvas, s.name, p + const Offset(8, -6), 11, 0.85);
    }
  }

  void _current(final Canvas canvas, final Size size) {
    final c = map.current;
    if (c == null) return;
    final p = view.toScreen(c.x, c.z, size);
    canvas.drawCircle(p, 9, Paint()..color = accent.withValues(alpha: 0.25));
    canvas.drawCircle(p, 4.5, Paint()..color = accent);
    canvas.drawCircle(
      p,
      9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accent,
    );
    if (view.pixelsPerLy >= 0.05) {
      _label(canvas, c.name, p + const Offset(12, 4), 12, 1, color: accent);
    }
  }

  bool _onScreen(final Offset p, final Size size) =>
      p.dx >= -10 &&
      p.dy >= -10 &&
      p.dx <= size.width + 10 &&
      p.dy <= size.height + 10;

  void _label(
    final Canvas canvas,
    final String text,
    final Offset at,
    final double fontSize,
    final double alpha, {
    final Color? color,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: (color ?? Colors.white).withValues(alpha: alpha),
          fontSize: fontSize,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, at);
  }

  @override
  bool shouldRepaint(final GalaxyPainter old) =>
      old.map != map ||
      old.view.centerX != view.centerX ||
      old.view.centerZ != view.centerZ ||
      old.view.pixelsPerLy != view.pixelsPerLy ||
      old.selected != selected ||
      old.accent != accent ||
      old.showNearby != showNearby;
}
