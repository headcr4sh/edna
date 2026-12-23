import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/belt_glyph.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_toolbar.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/gestures.dart'
    show DragStartBehavior, GestureBinding, PointerScrollEvent;
import 'package:material_ui/material_ui.dart';

const _junctionGap = 16.0;
const _bracketLaneWidth = 8.0;
const _bodyPadding = 6.0;
const _glyphScale = 1.5;
const _labelGap = 6.0;
const _bodyLabelStyle = TextStyle(
  fontSize: EdnaTheme.fontSmall,
  shadows: [Shadow(color: EdnaTheme.panelBg, blurRadius: 3)],
);

/// The known orbits and inferred gaps of a system, with optional survey progress.
class SystemOrbits extends StatefulWidget {
  const SystemOrbits({
    super.key,
    required this.system,
    required this.bodies,
    this.markers = const BodyMarkers(),
    this.flightRoute = const [],
    this.address,
    this.bodyCount,
    this.orrery = false,
    this.focusRequest,
    this.onModeChanged,
    this.extraTools = const [],
    this.padding = const EdgeInsets.all(16),
    this.controlsPadding = EdgeInsets.zero,
    this.dimmedAreas = const [],
    this.surveyBodies = const [],
    this.showSurveyProgress = false,
  });

  /// The full system name, stripped from body labels in the diagram.
  final String system;
  final int? address;

  /// Switch between the hierarchy and projected orbits in place.
  final bool orrery;
  final OrreryFocus? focusRequest;
  final ValueChanged<bool>? onModeChanged;
  final List<Widget> extraTools;

  /// Excluded from automatic framing only. The canvas always fills its parent.
  final EdgeInsets padding;
  final EdgeInsets controlsPadding;
  final List<Rect> dimmedAreas;

  /// The bodies and barycentres used to build the orbital hierarchy.
  final Iterable<SystemBody> bodies;
  final BodyMarkers markers;
  final List<SystemBody> flightRoute;

  /// Confirmed system body count, if reported by the discovery scanner or EDSM.
  final int? bodyCount;

  /// Survey observations available in body details.
  final Iterable<SurveyBody> surveyBodies;

  /// Whether to highlight scan and mapping progress in the diagram.
  final bool showSurveyProgress;

  @override
  State<SystemOrbits> createState() => _SystemOrbitsState();
}

class _SystemOrbitsState extends State<SystemOrbits>
    with TickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, value: 1);
  _Pose? _target;
  late _Pose _from;
  late _Pose _fit;
  bool _automatic = true;
  late _Pose _dragStart;
  late Offset _anchor;
  bool _reduceMotion = false;

  _Pose get _pose {
    final t = Curves.easeOutCubic.transform(_motion.value);
    final to = _target!;
    return (
      offset: Offset.lerp(_from.offset, to.offset, t)!,
      scale: lerpDouble(_from.scale, to.scale, t)!,
    );
  }

  void _moveTo(_Pose to, {int milliseconds = 420}) {
    if (_target == to) return;
    _from = _target == null ? to : _pose;
    _target = to;
    _motion.duration = Duration(milliseconds: milliseconds);
    if (_reduceMotion || _from == to || milliseconds == 0) {
      _motion.value = 1;
    } else {
      _motion.forward(from: 0);
    }
  }

  void _zoom(Offset anchor, double factor) {
    final old = _target!;
    final scale = (old.scale * factor).clamp(_fit.scale * .2, 8.0);
    if (scale == old.scale) return;
    _automatic = false;
    _moveTo((
      offset: anchor + (old.offset - anchor) * (scale / old.scale),
      scale: scale,
    ), milliseconds: 140);
  }

  late final _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 660),
    value: widget.orrery ? 1 : 0,
  );

  @override
  void didUpdateWidget(SystemOrbits oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.orrery == oldWidget.orrery) return;
    if (widget.orrery) {
      _transition.forward();
    } else {
      _transition.reverse();
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final bodies = widget.bodies
        .where(
          (final body) =>
              body.kind == BodyKind.barycentre || body.countsForDiscovery,
        )
        .toList();
    final bodyCount = widget.bodyCount;
    final known = bodies.where((body) => body.countsForDiscovery).length;
    final tree = BodyTree.orbital(
      bodies,
      system: widget.system,
      predictMissing: bodyCount == null || known < bodyCount,
    );
    final layout = _OrbitLayout(tree.roots, widget.system, context);
    final marked = {
      if (!widget.markers.isEmpty)
        for (final MapEntry(key: node, value: cell) in layout.cells.entries)
          if (widget.markers.marks(node.body)) node.body: cell,
    };
    final surveyById = {for (final body in widget.surveyBodies) body.id: body};
    final surveyByName = {
      for (final body in widget.surveyBodies) body.name: body,
    };
    SurveyBody? survey(BodyNode node) =>
        surveyById[node.body.id] ?? surveyByName[node.name];

    Widget diagram([
      Set<SystemBody> moving = const {},
      double lineOpacity = 1,
    ]) => SizedBox(
      width: layout.size.width,
      height: layout.size.height,
      child: CustomPaint(
        painter: _OrbitLines(layout.lines, lineOpacity),
        child: Stack(
          // Stellar halos extend past the outer tiles. Only the viewport
          // should clip them, even if a tile overflows by a rounding error.
          clipBehavior: Clip.none,
          children: [
            for (final (:owner, :belt, :cell, :tile) in layout.belts)
              Positioned(
                left: cell.dx - tile.width / 2,
                top: cell.dy - tile.above,
                width: tile.width,
                child: _OrbitBody(
                  key: ValueKey('orbit-belt-${belt.name}'),
                  node: owner,
                  belt: belt,
                  tile: tile,
                  survey: survey(owner),
                  showProgress: widget.showSurveyProgress,
                ),
              ),
            for (final MapEntry(key: node, value: cell) in layout.cells.entries)
              if (!moving.contains(node.body))
                Positioned(
                  left: cell.dx - layout.tiles[node]!.width / 2,
                  top: cell.dy - layout.tiles[node]!.above,
                  width: layout.tiles[node]!.width,
                  child: _OrbitBody(
                    key: ValueKey(
                      'orbit-body-${node.body.kind.name}-'
                      '${node.body.id ?? node.body.name}',
                    ),
                    node: node,
                    tile: layout.tiles[node]!,
                    survey: survey(node),
                    showProgress: widget.showSurveyProgress,
                  ),
                ),
          ],
        ),
      ),
    );
    final map = SystemMap(
      name: widget.system,
      address: widget.address,
      bodyCount: widget.bodyCount,
      bodies: bodies,
    );
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        final area = widget.padding.deflateRect(Offset.zero & size);
        final bounds = layout.bounds;
        final scale = bounds.isEmpty || area.isEmpty
            ? 1.0
            : math.min(
                2.0,
                math.min(
                  area.width / bounds.width,
                  area.height / bounds.height,
                ),
              );
        _fit = (offset: area.center - bounds.center * scale, scale: scale);
        if (_automatic) _moveTo(_fit);
        return AnimatedBuilder(
          animation: Listenable.merge([_transition, _motion]),
          child: diagram(),
          builder: (context, child) {
            final pose = _pose;
            final phase = _reduceMotion
                ? (widget.orrery ? 1.0 : 0.0)
                : _transition.value;
            // Fade lines over an eighth of the time at either end, before
            // the eased motion carries bodies away from their connections.
            const lineFade = Interval(.875, 1);
            final t = Curves.easeInOutCubic.transform(phase);
            Widget layer(Widget content, [Set<SystemBody> moving = const {}]) {
              final diagramBounds = Rect.fromLTWH(
                pose.offset.dx,
                pose.offset.dy,
                layout.size.width * pose.scale,
                layout.size.height * pose.scale,
              );
              final dim = widget.dimmedAreas.any(
                (marked.isEmpty ? diagramBounds : diagramBounds.inflate(64))
                    .overlaps,
              );
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: _DiagramGrid(pose)),
                  if (!layout.size.isEmpty)
                    ClipRect(
                      clipBehavior: dim
                          ? Clip.antiAliasWithSaveLayer
                          : Clip.none,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fromRect(
                            rect: diagramBounds,
                            child: FittedBox(child: content),
                          ),
                          if (marked.isNotEmpty)
                            IgnorePointer(
                              child: CustomPaint(
                                painter: BodyMarkerPainter(widget.markers, {
                                  for (final MapEntry(key: body, value: cell)
                                      in marked.entries)
                                    if (!moving.contains(body))
                                      body: cell * pose.scale + pose.offset,
                                }),
                              ),
                            ),
                          if (dim)
                            IgnorePointer(
                              child: CustomPaint(
                                painter: BodyOverlayMask(widget.dimmedAreas),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            }

            if (known == 0 || (t == 0 && !widget.orrery)) {
              return _interactive(layer(child!), hasBodies: known > 0);
            }
            // Match on the actual SystemBody shared by the two projections.
            // Synthetic gaps and undated bodies stay on the fading diagram.
            return OrreryView(
              map: map,
              markers: widget.markers,
              flightRoute: widget.flightRoute,
              focusRequest: widget.focusRequest,
              padding: widget.padding,
              controlsPadding: widget.controlsPadding,
              dimmedAreas: widget.dimmedAreas,
              orrerySelected: widget.orrery,
              onModeChanged: widget.onModeChanged,
              extraTools: widget.extraTools,
              diagram: {
                for (final MapEntry(key: node, value: cell)
                    in layout.cells.entries)
                  node.body: _origin(
                    node,
                    cell,
                    layout.tiles[node]!,
                    survey(node),
                    pose,
                  ),
              },
              progress: t,
              orbitOpacity: lineFade.transform(phase),
              diagramBuilder: (moving) =>
                  layer(diagram(moving, lineFade.transform(1 - phase)), moving),
            );
          },
        );
      },
    );
  }

  DiagramBody _origin(
    BodyNode node,
    Offset center,
    _OrbitTile tile,
    SurveyBody? survey,
    _Pose pose,
  ) => (
    center: center * pose.scale + pose.offset,
    radius: BodyGlyph.discRadius(node.body.kind, tile.size) * pose.scale,
    brackets: tile.brackets * pose.scale,
    scale: pose.scale,
    labelTop: (tile.radius + _labelGap) * pose.scale,
    label: tile.label,
    labelStyle: tile.labelStyle.copyWith(
      fontSize: tile.labelStyle.fontSize! * pose.scale,
      color: widget.showSurveyProgress && survey?.mapped == true
          ? EdnaTheme.ok
          : null,
    ),
    dimmed: widget.showSurveyProgress && !hasBodyScan(node.body, survey),
  );

  void _fitSystem() {
    _automatic = true;
    _moveTo(_fit);
  }

  Widget _interactive(Widget layer, {required bool hasBodies}) => Stack(
    fit: StackFit.expand,
    children: [
      Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
            GestureBinding.instance.pointerSignalResolver.register(event, (_) {
              _zoom(
                event.localPosition,
                math.exp(-event.scrollDelta.dy * .0016),
              );
            });
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: () => BodyDetailsOverlay.close(context),
          onScaleStart: (details) {
            _dragStart = _pose;
            _anchor = details.localFocalPoint;
          },
          onScaleUpdate: (details) {
            final scale = (_dragStart.scale * details.scale).clamp(
              _fit.scale * .2,
              8.0,
            );
            final position = details.localFocalPoint;
            if (scale == _dragStart.scale && position == _anchor) return;
            _automatic = false;
            _moveTo((
              offset:
                  position +
                  (_dragStart.offset - _anchor) * (scale / _dragStart.scale),
              scale: scale,
            ), milliseconds: 0);
          },
          child: layer,
        ),
      ),
      if (hasBodies || widget.extraTools.isNotEmpty)
        SystemToolbar(
          padding: widget.controlsPadding,
          orrery: false,
          onModeChanged: hasBodies ? widget.onModeChanged : null,
          onFit: hasBodies ? _fitSystem : null,
          extraTools: widget.extraTools,
        ),
    ],
  );
}

typedef _Pose = ({Offset offset, double scale});

/// The 2D reference plane follows panning and scaling, like the Orrery grid.
class _DiagramGrid extends CustomPainter {
  const _DiagramGrid(this.pose);
  final _Pose pose;

  @override
  void paint(Canvas canvas, Size size) {
    var step = 48 * pose.scale;
    while (step < 20) {
      step *= 5;
    }
    while (step > 100) {
      step /= 5;
    }
    final major = Path(), minor = Path();
    for (final vertical in [true, false]) {
      final origin = vertical ? pose.offset.dx : pose.offset.dy;
      final end = vertical ? size.width : size.height;
      for (var i = (-origin / step).ceil(); origin + i * step <= end; i++) {
        final p = origin + i * step;
        final path = i % 5 == 0 ? major : minor;
        path.moveTo(vertical ? p : 0, vertical ? 0 : p);
        path.lineTo(vertical ? p : size.width, vertical ? size.height : p);
      }
    }
    for (final path in [minor, major]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .75
          ..color = const Color(
            0xFF4596AA,
          ).withValues(alpha: path == major ? .36 : .16),
      );
    }
  }

  @override
  bool shouldRepaint(_DiagramGrid oldDelegate) => oldDelegate.pose != pose;
}

typedef _OrbitTile = ({
  String label,
  TextStyle labelStyle,
  Size labelSize,
  double size,
  double radius,
  Size brackets,
  double width,
  double above,
  double below,
});
typedef _Placement = ({Offset anchor, Offset near, Offset far, Offset end});
typedef _Group = ({List<_Placement> items, Offset end});

/// Space on either side of the common axis of a vertical orbit.
class _OrbitColumn {
  const _OrbitColumn(this.left, this.right);

  final double left;
  final double right;
  double get width => left + right;

  _OrbitColumn fit(final _OrbitColumn other) =>
      _OrbitColumn(math.max(left, other.left), math.max(right, other.right));
}

/// Places successive orbits on alternating axes. Barycentres group bodies
/// on the same axis and give perpendicular orbits their own slot.
class _OrbitLayout {
  _OrbitLayout(final List<BodyNode> roots, this.system, this.context) {
    final stars = _placeGroup(
      roots.where(_stellar),
      Offset.zero,
      Axis.vertical,
      0,
    );
    final otherRoots = roots.where((final node) => !_stellar(node));
    final planets = _placeGroup(
      otherRoots,
      Offset(0, stars.end.dy + _horizontalAbove(otherRoots, 0)),
      Axis.horizontal,
      0,
    );
    size = Size(math.max(stars.end.dx, planets.end.dx), planets.end.dy);
  }

  final String system;
  final BuildContext context;
  final Map<BodyNode, Offset> cells = {};
  final Map<BodyNode, _OrbitTile> tiles = {};
  // Belts get their own hit targets, never a body ID or a second star marker.
  final belts =
      <({BodyNode owner, BodyRing belt, Offset cell, _OrbitTile tile})>[];
  final lines = Path();
  late final Size size;

  // Do not count the layout's trailing blank line or the width reserved for
  // a whole column as part of the visible bounds of its last body.
  late final Rect bounds = _contentBounds();

  Rect _contentBounds() {
    Rect? box;
    for (final MapEntry(key: node, value: center) in cells.entries) {
      final tile = tiles[node]!;
      final ringed = node.body.rings.any((r) => !r.isBelt);
      final half = math.max(
        tile.labelSize.width / 2,
        ringed ? math.max(tile.radius, tile.size * .49) : tile.radius,
      );
      final rect = Rect.fromLTRB(
        center.dx - half,
        center.dy - tile.radius,
        center.dx + half,
        center.dy + tile.radius + _labelGap + tile.labelSize.height,
      );
      box = box?.expandToInclude(rect) ?? rect;
    }
    for (final (:cell, :tile, owner: _, belt: _) in belts) {
      final rect = Rect.fromLTWH(
        cell.dx - tile.width / 2 + _bodyPadding,
        cell.dy - tile.above,
        tile.width - 2 * _bodyPadding,
        tile.above + tile.radius + _labelGap + tile.labelSize.height,
      );
      box = box?.expandToInclude(rect) ?? rect;
    }
    if (box == null) return Rect.zero;
    final pathBounds = lines.getBounds();
    if (pathBounds != Rect.zero) box = box.expandToInclude(pathBounds);
    return box;
  }

  static bool _stellar(final BodyNode node) =>
      node.orbitKind == BodyKind.star ||
      (node.body.kind == BodyKind.barycentre && node.children.any(_stellar));

  static bool _hasBody(final BodyNode node) =>
      node.body.kind != BodyKind.barycentre || node.children.any(_hasBody);

  static Axis _perpendicular(final Axis axis) =>
      axis == Axis.horizontal ? Axis.vertical : Axis.horizontal;

  static Offset _bounds(final Offset a, final Offset b) =>
      Offset(math.max(a.dx, b.dx), math.max(a.dy, b.dy));

  static Offset _next(final Offset origin, final Offset end, final Axis axis) =>
      axis == Axis.horizontal
      ? Offset(end.dx, origin.dy)
      : Offset(origin.dx, end.dy);

  _Group _placeGroup(
    final Iterable<BodyNode> nodes,
    final Offset origin,
    final Axis axis,
    final int depth, {
    final _OrbitColumn? column,
    final BodyNode? owner,
  }) {
    final sharedColumn = axis == Axis.vertical
        ? column ?? _verticalColumn(nodes, depth)
        : null;
    final items = <_Placement>[];
    var end = origin;
    // Merge the belts into the ordered satellites without reordering
    // predicted gaps or splitting binary planets into separate slots.
    final bands = owner == null || owner.body.rings.isEmpty
        ? const <BodyRing>[]
        : owner.body.rings.where((r) => r.isBelt).toList();
    double distance(BodyRing belt) =>
        belt.hasDimensions ? belt.innerRadiusKm! : 0;
    if (bands.length > 1) {
      bands.sort((a, b) {
        final byRadius = distance(a).compareTo(distance(b));
        return byRadius != 0 ? byRadius : a.name.compareTo(b.name);
      });
    }
    var next = 0;
    void insertBelts(double through) {
      while (next < bands.length && distance(bands[next]) <= through) {
        final belt = bands[next++];
        final tile = _beltTile(belt);
        final horizontal = axis == Axis.horizontal;
        final cell = horizontal
            ? Offset(end.dx + tile.width / 2, origin.dy)
            : Offset(origin.dx + sharedColumn!.left, end.dy + tile.above);
        belts.add((owner: owner!, belt: belt, cell: cell, tile: tile));
        final gap = horizontal
            ? Offset(BeltGlyph.size.width / 2 + 2, 0)
            : Offset(0, tile.above + 2);
        end = _bounds(end, cell.translate(tile.width / 2, tile.below));
        items.add((anchor: cell, near: cell - gap, far: cell + gap, end: end));
      }
    }

    // Let predicted gaps share the next measured planet's distance. An
    // outer belt must still follow that planet even if its siblings are missing.
    final orbits = bands.isEmpty
        ? const <double>[]
        : [
            for (final node in nodes.where(_hasBody))
              ?node.body.semiMajorAxisKm,
            double.infinity,
          ];
    var orbit = 0;
    for (final node in nodes) {
      if (!_hasBody(node)) continue;
      if (next < bands.length) {
        insertBelts(orbits[orbit]);
        if (node.body.semiMajorAxisKm != null) orbit++;
      }
      final placement = _place(
        node,
        _next(origin, end, axis),
        axis,
        depth,
        sharedColumn ?? _horizontalColumn(node, depth),
      );
      items.add(placement);
      end = _bounds(end, placement.end);
    }
    if (next < bands.length) insertBelts(double.infinity);
    return (items: items, end: end);
  }

  Iterable<BodyNode> _satellites(final BodyNode node) => _stellar(node)
      ? node.children.where((final child) => !_stellar(child))
      : node.children;

  _OrbitColumn _horizontalColumn(final BodyNode node, final int depth) {
    if (node.body.kind == BodyKind.barycentre) return const _OrbitColumn(0, 0);
    final halfWidth = _tile(node, depth).width / 2;
    return _OrbitColumn(
      halfWidth,
      halfWidth,
    ).fit(_verticalColumn(_satellites(node), depth + 1));
  }

  // Keep bodies on one axis and reserve a lane to the left for each bracket.
  _OrbitColumn _verticalColumn(
    final Iterable<BodyNode> nodes,
    final int depth,
  ) {
    var column = const _OrbitColumn(0, 0);
    for (final node in nodes.where(_hasBody)) {
      if (node.body.kind == BodyKind.barycentre) {
        final (:members, :satellites) = _barycentricOrbits(node);
        final inner = _verticalColumn(members, depth);
        column = column.fit(
          members.length == 1 &&
                  satellites.isEmpty &&
                  !node.body.rings.any((r) => r.isBelt)
              ? inner
              : _OrbitColumn(inner.left + _bracketLaneWidth, inner.right),
        );
      } else {
        final halfWidth = _tile(node, depth).width / 2;
        column = column.fit(_OrbitColumn(halfWidth, halfWidth));
        if (node.orbitKind == BodyKind.star) {
          column = column.fit(
            _verticalColumn(node.children.where(_stellar), 0),
          );
        }
      }
    }
    return column;
  }

  // A horizontal orbit shares its centre line, so its tallest glyph or
  // bracket sets the clearance needed above the entire row.
  double _horizontalAbove(final Iterable<BodyNode> nodes, final int depth) =>
      nodes
          .where(_hasBody)
          .map((final node) {
            if (node.body.kind != BodyKind.barycentre) {
              return _tile(node, depth).above;
            }
            final (:members, :satellites) = _barycentricOrbits(node);
            final membersAbove = _horizontalAbove(members, depth);
            if (satellites.isEmpty && members.length == 1) return membersAbove;
            final junctionClearance = satellites.isEmpty
                ? 0.0
                : _junctionGap / 2;
            return _horizontalGutter(membersAbove) + junctionClearance;
          })
          .fold(0.0, math.max);

  _OrbitTile _tile(final BodyNode node, final int depth) =>
      tiles.putIfAbsent(node, () {
        final label = _labelFor(node, system);
        final size = _glyphSize(node.body, moon: depth > 0) * _glyphScale;
        final radius = BodyGlyph.outlineRadius(
          node.body.kind,
          size,
          hasAtmosphere: node.body.hasSurfaceAtmosphere,
          landable: node.body.landable == true,
        );
        final bracketHeight = 2 * (radius + math.min(4.0, radius * .4));
        final bracketWidth = node.body.rings.any((ring) => !ring.isBelt)
            ? math.max(bracketHeight, size)
            : bracketHeight;
        return _measure(
          label,
          size,
          radius,
          above: node.body.kind == BodyKind.star ? size / 2 : radius,
          width: math.max(size, 2 * radius),
          brackets: Size(bracketWidth, bracketHeight),
        );
      });

  _OrbitTile _beltTile(BodyRing belt) {
    final name = belt.name;
    final short = name.startsWith('$system ')
        ? name.substring(system.length + 1)
        : name;
    final label = short.replaceFirst(
      RegExp(r'Belt$', caseSensitive: false),
      tr('Belt'),
    );
    const size = BeltGlyph.size;
    return _measure(
      label,
      size.height,
      size.height / 2,
      above: size.height / 2,
      width: size.width,
      brackets: Size(size.width + 6, size.height + 6),
    );
  }

  _OrbitTile _measure(
    String label,
    double size,
    double radius, {
    required double above,
    required double width,
    required Size brackets,
  }) {
    final base = DefaultTextStyle.of(context).style.merge(_bodyLabelStyle);
    final style = MediaQuery.boldTextOf(context)
        ? base.copyWith(fontWeight: FontWeight.bold)
        : base;
    final textScaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      maxLines: 2,
    )..layout();
    width = math.max(width, painter.width.ceilToDouble());
    // Leave one blank line between this label and the next body.
    final below =
        radius + _labelGap + painter.height + painter.preferredLineHeight;
    final labelSize = painter.size;
    painter.dispose();
    return (
      label: label,
      labelSize: labelSize,
      labelStyle: style.copyWith(fontSize: textScaler.scale(style.fontSize!)),
      size: size,
      radius: radius,
      brackets: brackets,
      width: width + 2 * _bodyPadding,
      above: above,
      below: below,
    );
  }

  _Placement _place(
    final BodyNode node,
    final Offset origin,
    final Axis axis,
    final int depth,
    final _OrbitColumn column,
  ) {
    if (node.body.kind == BodyKind.barycentre) {
      return _placeBarycentre(node, origin, axis, depth, column);
    }
    final tile = _tile(node, depth);
    final isStar = node.orbitKind == BodyKind.star;
    final satelliteDepth = isStar ? 0 : depth + 1;
    final satellites = _satellites(node);
    final orbitAxis = _perpendicular(axis);
    final horizontalOrbit = orbitAxis == Axis.horizontal;
    final rowAbove = horizontalOrbit
        ? math.max(
            tile.above,
            _satelliteAbove(node, satellites, satelliteDepth),
          )
        : 0.0;
    final anchor = origin.translate(column.left, rowAbove);
    cells[node] = anchor;
    final bottom = anchor.dy + tile.below;
    final children = _placeGroup(
      satellites,
      horizontalOrbit
          ? Offset(origin.dx + column.width, anchor.dy)
          : Offset(origin.dx, bottom),
      orbitAxis,
      satelliteDepth,
      column: horizontalOrbit ? null : column,
      owner: node,
    );
    var end = _bounds(Offset(origin.dx + column.width, bottom), children.end);
    _linkOrbit(anchor, children, orbitAxis);
    if (isStar) {
      final companions = _placeGroup(
        node.children.where(_stellar),
        Offset(origin.dx, end.dy),
        Axis.vertical,
        0,
        column: column,
      );
      _linkOrbit(anchor, companions, Axis.vertical);
      end = _bounds(end, companions.end);
    }
    return (anchor: anchor, near: anchor, far: anchor, end: end);
  }

  double _satelliteAbove(
    BodyNode node,
    Iterable<BodyNode> children,
    int depth,
  ) => math.max(
    _horizontalAbove(children, depth),
    node.body.rings.any((r) => r.isBelt) ? BeltGlyph.size.height / 2 : 0,
  );

  // The number of suffixes after the planet number distinguishes bodies
  // such as A 1, A 1 a and A 1 a a when the game uses numbered designations.
  static final _planetNumber = RegExp(r'(?:^| )\d+(?= |$)');

  int? _namedDepth(final BodyNode node) {
    if (node.body.kind == BodyKind.barycentre) {
      return node.children
          .map(_namedDepth)
          .nonNulls
          .fold<int?>(
            null,
            (final low, final n) => low == null ? n : math.min(low, n),
          );
    }
    final name = node.name;
    if (!name.startsWith('$system ')) return null;
    final designation = name.substring(system.length + 1);
    final number = _planetNumber.firstMatch(designation);
    if (number == null) return null;
    final suffix = designation.substring(number.end).trim();
    return suffix.isEmpty ? 0 : suffix.split(' ').length;
  }

  Iterable<BodyNode> _circumbaryOrbits(final List<BodyNode> children) {
    if (children.any(_stellar)) {
      return children.where((final n) => !_stellar(n));
    }
    final depths = {for (final child in children) child: _namedDepth(child)};
    final known = depths.values.nonNulls;
    if (known.isNotEmpty) {
      final inner = known.reduce(math.min);
      final outer = children.where(
        (final child) => (depths[child] ?? inner) > inner,
      );
      if (outer.isNotEmpty) return outer;
    }

    // Named bodies can lack a numbered designation. The binary members
    // share their orbital period and a circumbinary satellite orbits farther out.
    final periods = {
      for (final child in children)
        if (child.body.orbitalPeriodDays case final p? when p.isFinite && p > 0)
          child: p,
    };
    if (periods.length < 3 || periods.length != children.length) {
      return const [];
    }
    final inner = periods.values.reduce(math.min);
    if (periods.values.where((final p) => p == inner).length < 2) {
      return const [];
    }
    return children.where((final child) => periods[child]! > inner);
  }

  ({List<BodyNode> members, Set<BodyNode> satellites}) _barycentricOrbits(
    final BodyNode node,
  ) {
    final children = node.children.where(_hasBody).toList();
    final satellites = _circumbaryOrbits(children).toSet();
    final members = children
        .where((final child) => !satellites.contains(child))
        .toList();
    return (members: members, satellites: satellites);
  }

  static double _horizontalGutter(final double membersAbove) =>
      math.max(22.0, membersAbove + _bracketLaneWidth);

  _Placement _placeBarycentre(
    final BodyNode node,
    final Offset origin,
    final Axis axis,
    final int depth,
    final _OrbitColumn column,
  ) {
    final (:members, :satellites) = _barycentricOrbits(node);
    final hasOrbits =
        satellites.isNotEmpty || node.body.rings.any((r) => r.isBelt);
    final split = !hasOrbits ? members.length : (members.length + 1) ~/ 2;
    final first = _placeGroup(
      members.take(split),
      origin,
      axis,
      depth,
      column: column,
    );
    if (!hasOrbits && first.items.length == 1) {
      return first.items.single;
    }

    final horizontal = axis == Axis.horizontal;
    final gutter = horizontal
        ? _horizontalGutter(_horizontalAbove(members, depth))
        : _verticalColumn(members, depth).left + _bracketLaneWidth / 2;
    Offset onBracket(final Offset p) => horizontal
        ? Offset(p.dx, origin.dy - gutter)
        : Offset(origin.dx + column.left - gutter, p.dy);

    var end = first.end;
    final junctions = [...first.items];
    Offset? junction;
    if (hasOrbits) {
      final gap = _next(origin, end, axis);
      final stellar = _stellar(node);
      final orbitDepth = stellar ? 0 : depth + 1;
      const junctionHalfWidth = _junctionGap / 2 + _bodyPadding;
      final gapColumn = horizontal
          ? const _OrbitColumn(
              junctionHalfWidth,
              junctionHalfWidth,
            ).fit(_verticalColumn(satellites, orbitDepth))
          : column;
      final junctionAbove = horizontal
          ? 0.0
          : math.max(
              _junctionGap / 2,
              _satelliteAbove(node, satellites, orbitDepth),
            );
      final center = gap.translate(gapColumn.left, junctionAbove);
      junction = onBracket(center);
      final orbitAxis = _perpendicular(axis);
      final orbits = _placeGroup(
        satellites,
        horizontal
            ? gap.translate(0, _junctionGap + _labelGap)
            : gap.translate(gapColumn.width, junctionAbove),
        orbitAxis,
        orbitDepth,
        column: horizontal ? gapColumn : null,
        owner: node,
      );
      // Keep the bracket as the attachment point for any enclosing binary.
      // Shared planets start at a separate cross on the stars' own axis.
      if (stellar && members.length > 1) {
        _line(center.translate(-4, -4), center.translate(4, 4));
        _line(center.translate(-4, 4), center.translate(4, -4));
        _linkOrbit(center, orbits, orbitAxis);
      } else {
        _linkOrbit(junction, orbits, orbitAxis);
      }
      final second = _placeGroup(
        members.skip(split),
        _next(origin, orbits.end, axis),
        axis,
        depth,
        column: column,
      );
      junctions.addAll(second.items);
      end = _bounds(end, _bounds(second.end, orbits.end));
    }
    final near = onBracket(junctions.first.anchor);
    final far = onBracket(junctions.last.anchor);
    // A branch between the members already sits on the bracket. Only a
    // trailing branch extends it, for instance when only one member is known.
    final bracketEnd =
        junction != null &&
            (horizontal ? junction.dx > far.dx : junction.dy > far.dy)
        ? junction
        : far;
    final anchor = junction ?? Offset.lerp(near, far, 0.5)!;
    _line(near, bracketEnd);
    for (final member in junctions) {
      _line(onBracket(member.anchor), member.anchor);
    }
    // A group without a junction replaces only the links between its members.
    return (
      anchor: anchor,
      near: junction == null ? junctions.first.near : near,
      far: junction == null ? junctions.last.far : far,
      end: end,
    );
  }

  void _line(final Offset from, final Offset to) {
    lines
      ..moveTo(from.dx, from.dy)
      ..lineTo(to.dx, to.dy);
  }

  void _linkOrbit(final Offset origin, final _Group group, final Axis axis) {
    var from = origin;
    for (final member in group.items) {
      final to = member.near;
      if (from.dx == to.dx || from.dy == to.dy) {
        _line(from, to);
      } else {
        final middle = Offset.lerp(from, to, 0.5)!;
        final horizontal = axis == Axis.horizontal;
        final firstTurn = horizontal
            ? Offset(middle.dx, from.dy)
            : Offset(from.dx, middle.dy);
        final secondTurn = horizontal
            ? Offset(middle.dx, to.dy)
            : Offset(to.dx, middle.dy);
        lines
          ..moveTo(from.dx, from.dy)
          ..lineTo(firstTurn.dx, firstTurn.dy)
          ..lineTo(secondTurn.dx, secondTurn.dy)
          ..lineTo(to.dx, to.dy);
      }
      from = member.far;
    }
  }
}

class _OrbitLines extends CustomPainter {
  const _OrbitLines(this.lines, this.opacity);

  final Path lines;
  final double opacity;

  @override
  void paint(final Canvas canvas, final Size size) {
    if (opacity == 0) return;
    final paint = Paint()
      ..color = EdnaTheme.panelBorder.withValues(alpha: opacity)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    // Draw the network in one stroke so its junctions share the same coverage.
    canvas.drawPath(lines, paint);
  }

  @override
  bool shouldRepaint(final _OrbitLines oldDelegate) =>
      oldDelegate.lines != lines || oldDelegate.opacity != opacity;
}

class _OrbitBody extends StatelessWidget {
  const _OrbitBody({
    super.key,
    required this.node,
    required this.tile,
    required this.showProgress,
    this.belt,
    this.survey,
  });

  final BodyNode node;
  final BodyRing? belt;
  final _OrbitTile tile;
  final bool showProgress;
  final SurveyBody? survey;

  @override
  Widget build(final BuildContext context) {
    final body = node.body;
    final band = belt;
    final unknown =
        node.predicted || node.placeholder && body.kind == BodyKind.planet;
    final mapped = survey?.mapped == true;
    final scanned = hasBodyScan(body, survey);
    final selection = body.rings.isEmpty
        ? null
        : BodyDetailsOverlay.selectionOf(context, body);
    final selectedRing = selection != null && selection.body.sameBody(body)
        ? selection.ring
        : null;
    final glyphAndLabel = Padding(
      padding: const EdgeInsets.symmetric(horizontal: _bodyPadding),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: tile.above - (unknown ? tile.radius : tile.size / 2),
            left: 0,
            right: 0,
            child: Center(
              child: unknown
                  ? SizedBox.square(
                      dimension: tile.radius * 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: EdnaTheme.bgBlack,
                          shape: BoxShape.circle,
                          border: EdnaTheme.frame(
                            color: EdnaTheme.textDisabled,
                          ),
                        ),
                        child: Icon(
                          Icons.question_mark,
                          color: EdnaTheme.textMediumEmphasis,
                          size: tile.radius * 1.15,
                        ),
                      ),
                    )
                  : band != null
                  ? BeltGlyph(band)
                  : BodyGlyph(
                      kind: body.kind,
                      subType: body.subType,
                      hasAtmosphere: body.hasSurfaceAtmosphere,
                      landable: body.landable == true,
                      rings: body.rings,
                      highlightedRing: selectedRing,
                      size: tile.size,
                    ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: tile.above + tile.radius + _labelGap),
              Text(
                tile.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _bodyLabelStyle.copyWith(
                  color: unknown
                      ? EdnaTheme.textDisabled
                      : showProgress && mapped
                      ? EdnaTheme.ok
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final dimmed =
        !unknown &&
        (node.placeholder ||
            showProgress &&
                !scanned &&
                (band == null || band.clusters.isEmpty));
    final cell = dimmed
        ? ColorFiltered(colorFilter: dimBodyColors, child: glyphAndLabel)
        : glyphAndLabel;
    if (node.predicted) {
      return Semantics(
        excludeSemantics: true,
        label: tr('{name} · Predicted from a gap in the body names', {
          'name': node.name,
        }),
        child: cell,
      );
    }
    return BodyDetails(
      body: body,
      name: band?.name ?? (node.name.isEmpty ? tile.label : node.name),
      belt: band,
      survey: survey,
      focusOnDoubleTap:
          !node.placeholder && (band == null || band.hasDimensions),
      ringAt: band != null || body.rings.isEmpty || unknown
          ? null
          : (point) => BodyGlyph.pickRing(
              point - Offset(tile.width / 2, tile.above),
              body,
              tile.size,
            ),
      highlight: (color) => Positioned(
        left: (tile.width - tile.brackets.width) / 2,
        top: tile.above - tile.brackets.height / 2,
        width: tile.brackets.width,
        height: tile.brackets.height,
        child: CustomPaint(
          key: const ValueKey('orbit-body-hover'),
          painter: BodyBrackets(color),
        ),
      ),
      child: cell,
    );
  }
}

// The radius ranges of stars and planets use separate logarithmic scales
// so very small bodies and very large ones are both legible.
double _glyphSize(final SystemBody body, {required final bool moon}) {
  if (body.kind == BodyKind.star) {
    final radius = body.solarRadii;
    return radius != null && radius.isFinite && radius > 0
        ? (54 + 10 * math.log(radius) / math.ln10).clamp(26.0, 64.0)
        : 52;
  }
  final radius = body.radiusKm;
  if (radius != null && radius.isFinite && radius > 0) {
    return (18 + 14 * math.log(radius / 1500) / math.ln10).clamp(14.0, 52.0);
  }
  if (body.subType?.toLowerCase().contains('giant') == true) return 42;
  return moon ? 22 : 30;
}

String _labelFor(final BodyNode node, final String system) {
  final body = node.body;
  final id = body.id;
  final name = node.name;
  return switch (body.kind) {
    BodyKind.star when node.placeholder && name.isEmpty => tr('Star {id}', {
      'id': id,
    }),
    BodyKind.planet when node.placeholder && name.isEmpty => tr('Planet {id}', {
      'id': id,
    }),
    BodyKind.star when name == system => tr('Arrival star'),
    _ => name.startsWith('$system ') ? name.substring(system.length + 1) : name,
  };
}
