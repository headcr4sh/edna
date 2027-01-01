import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;
import 'dart:ui' show lerpDouble;

import 'package:edna/app_settings.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/facility_editor.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/belt_glyph.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_toolbar.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerScrollEvent,
        ScaleGestureRecognizer,
        TapGestureRecognizer,
        kPrimaryButton;
import 'package:material_ui/material_ui.dart';

part 'trade_links.dart';

const _facilityScale = .5;
const _junctionGap = 16.0;
const _bracketLaneWidth = 8.0;
const _bodyPadding = 6.0;
const _diagramUnit = 20.0;
const _bodyLabelStyle = TextStyle(
  fontFamily: EdnaTheme.bodyFontFamily,
  fontSize: EdnaTheme.fontBody,
);

/// The known orbits and inferred gaps of a system, with optional survey progress.
class SystemOrbits extends StatefulWidget {
  static const background = systemMapBackground;

  const SystemOrbits({
    super.key,
    required this.system,
    required this.bodies,
    this.markers = const BodyMarkers(),
    this.facilities = const {},
    this.tradeLinks = const [],
    this.linkFocus = const {},
    this.draggingFacility = false,
    this.surfaceFacilities = const {},
    this.surfaceHighlights = const {},
    this.flightRoute = const [],
    this.address,
    this.bodyCount,
    this.orrery = false,
    this.focusRequest,
    this.onModeChanged,
    this.extraTools = const [],
    this.colonyTools = const [],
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
  final List<Widget> colonyTools;

  /// Excluded from automatic framing only. The canvas always fills its parent.
  final EdgeInsets padding;
  final EdgeInsets controlsPadding;
  final List<Rect> dimmedAreas;

  /// The bodies and barycentres used to build the orbital hierarchy.
  final Iterable<SystemBody> bodies;
  final Map<int, List<FacilityMarker>> facilities;
  final List<EconomyConnection> tradeLinks;
  final Set<int> linkFocus;
  final bool draggingFacility;
  final Map<int, List<FacilityMarker>> surfaceFacilities;
  final Map<int, Color> surfaceHighlights;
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
  OrreryRenderer? _renderer;
  bool _rendererReady = false;
  TradeLinkMode _tradeMode = EdnaAppSettings().tradeLinkMode;

  void _prepareMarkers() {
    _rendererReady =
        _renderer?.prepare([
          for (final group in widget.facilities.values) ...group,
          for (final group in widget.surfaceFacilities.values) ...group,
        ]) ??
        false;
  }

  OrreryAA? _mode;
  void _settingsChanged() {
    final mode = EdnaAppSettings().orreryAA;
    if (_mode == mode) return;
    _mode = mode;
    _initializeRenderer(mode);
  }

  Future<void> _initializeRenderer(OrreryAA mode) async {
    try {
      final renderer = await OrreryRenderer.create(() {
        if (mounted) setState(() => _rendererReady = true);
      }, aa: mode);
      if (!mounted || _mode != mode) {
        renderer.dispose();
        return;
      }
      _renderer?.dispose();
      _renderer = renderer;
      setState(_prepareMarkers);
    } catch (error) {
      debugPrint('Orrery renderer unavailable: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    EdnaAppSettings().addListener(_settingsChanged);
    _settingsChanged();
  }

  late final _motion = AnimationController(vsync: this, value: 1);
  _Pose? _target;
  late _Pose _from;

  // One timer for the diagram, paced by its visible bodies.
  final _clocks = <SystemBody, SurfaceClock>{};
  Timer? _timer;
  final _visible = <ValueNotifier<DateTime>, int>{};

  DateTime? _deadline;

  void _scheduleNextTick(DateTime now) {
    int? delay;
    for (final entry in _visible.entries) {
      final elapsed = now.difference(entry.key.value).inMilliseconds;
      final remaining = elapsed < 0 ? 0 : entry.value - elapsed;
      if (delay == null || remaining < delay) delay = remaining;
    }
    if (delay == null) {
      _timer?.cancel();
      _deadline = null;
      return;
    }
    final wait = Duration(milliseconds: math.max(16, delay));
    final deadline = now.add(wait);
    if (_deadline != null && !deadline.isBefore(_deadline!)) return;
    _timer?.cancel();
    _deadline = deadline;
    _timer = Timer(wait, _tick);
  }

  void _tick() {
    _deadline = null;
    final now = DateTime.now();
    for (final entry in _visible.entries) {
      final clock = entry.key;
      final elapsed = now.difference(clock.value).inMilliseconds;
      if (elapsed < 0 || elapsed >= entry.value - 1) clock.value = now;
    }
    _scheduleNextTick(now);
  }

  void _scheduleSurfaces(_OrbitLayout layout, _Pose pose, Size size) {
    _visible.clear();
    if (widget.orrery || !TickerMode.valuesOf(context).enabled) {
      _timer?.cancel();
      _deadline = null;
      return;
    }
    for (final entry in layout.cells.entries) {
      final body = entry.key.body;
      final clock = _clocks[body];
      if (clock == null) continue;
      final center = entry.value * pose.scale + pose.offset;
      final radius =
          BodyGlyph.discRadius(body.kind, layout.tiles[entry.key]!.size) *
          pose.scale;
      final extent = body.isBlackHole
          ? radius * diagramShadowScale * accretionExtent
          : radius * (StellarJets.of(body)?.diagramReach ?? 1);
      if (!(Offset.zero & size).inflate(extent).contains(center)) continue;
      clock.radius = radius;
      _visible[clock] = surfaceIntervalMs(body, radius);
    }
    _scheduleNextTick(DateTime.now());
  }

  late _Pose _fit;
  bool _automatic = true;
  late _Pose _dragStart;
  late Offset _anchor;
  bool _reduceMotion = false;
  ({FacilityDrag drag, int parent, Offset pointer, Offset grab})? _preview;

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

  void _panZoom(
    _DiagramPlan plan,
    Offset position,
    double factor, {
    bool drag = false,
  }) {
    final old = drag ? _dragStart : _target!;
    final anchor = drag ? _anchor : position;
    final scale = (old.scale * factor).clamp(_fit.scale * .2, 8.0);
    if (scale == old.scale && position == anchor) return;
    _automatic = false;
    _moveTo((
      offset:
          position -
          plan.reflow((anchor - old.offset) / old.scale, old.scale, scale) *
              scale,
      scale: scale,
    ), milliseconds: drag ? 0 : 140);
  }

  late final _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 660),
    value: widget.orrery ? 1 : 0,
  );

  @override
  void didUpdateWidget(SystemOrbits oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.facilities != oldWidget.facilities ||
        widget.surfaceFacilities != oldWidget.surfaceFacilities) {
      _prepareMarkers();
    }

    if (!widget.draggingFacility) _preview = null;
    if (widget.orrery == oldWidget.orrery) return;
    if (widget.orrery) {
      _preview = null;
      _transition.forward();
    } else {
      _transition.reverse();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final clock in _clocks.values) {
      clock.dispose();
    }
    EdnaAppSettings().removeListener(_settingsChanged);
    _renderer?.dispose();
    _transition.dispose();
    _motion.dispose();
    super.dispose();
  }

  Widget _parentTarget(BodyNode node, _OrbitTile tile, Widget content) {
    final body = node.body;
    final child = AbsorbPointer(
      absorbing: widget.draggingFacility,
      child: content,
    );
    if (widget.orrery ||
        node.predicted ||
        node.placeholder ||
        !canParentFacility(body)) {
      return child;
    }
    final parent = body.id!;
    bool accepts(FacilityDrag drag) =>
        drag.system == widget.key &&
        drag.parentId != parent &&
        (!drag.surface ||
            body.kind == BodyKind.planet && body.landable == true);
    return Builder(
      builder: (target) => DragTarget<FacilityDrag>(
        onWillAcceptWithDetails: (details) {
          final drag = details.data;
          if (!accepts(drag)) return false;
          // Measure the exact point on the glyph (or label) before reflow.
          final box = target.findRenderObject()! as RenderBox;
          final viewport = context.findRenderObject()! as RenderBox;
          setState(
            () => _preview = (
              drag: drag,
              parent: parent,
              pointer: viewport.globalToLocal(details.offset),
              grab:
                  box.globalToLocal(details.offset) -
                  Offset(tile.left, tile.above),
            ),
          );
          return true;
        },
        onLeave: (_) {
          if (_preview?.parent == parent) setState(() => _preview = null);
        },
        onAcceptWithDetails: (details) {
          final drag = details.data;
          setState(() => _preview = null);
          if (!accepts(drag)) return;
          saveFacility(
            context,
            marketId: drag.marketId,
            site: drag.site != null,
            fields:
                drag.site?.plan.withParent(parent).toJson() ??
                {'parentId': parent},
          );
        },
        builder: (_, _, _) => child,
      ),
    );
  }

  @override
  Widget build(final BuildContext context) {
    final links = widget.draggingFacility
        ? const <EconomyConnection>[]
        : _tradeMode.visible(widget.tradeLinks, widget.linkFocus);
    final bodies = widget.bodies
        .where(
          (final body) =>
              body.kind == BodyKind.barycentre || body.countsForDiscovery,
        )
        .toList();
    final animated = bodies
        .where(
          (b) =>
              hasStellarActivity(b) ||
              (b.rotationPeriodDays?.isFinite == true &&
                  b.rotationPeriodDays != 0),
        )
        .toSet();
    for (final body in _clocks.keys.toSet().difference(animated)) {
      _clocks.remove(body)!.dispose();
    }
    for (final body in animated) {
      _clocks.putIfAbsent(body, SurfaceClock.new);
    }
    final bodyCount = widget.bodyCount;
    final known = bodies.where((body) => body.countsForDiscovery).length;
    final tree = BodyTree.orbital(
      bodies,
      system: widget.system,
      predictMissing: bodyCount == null || known < bodyCount,
    );
    // A bookmark alone does not add settlement bars to the landing arc.
    final surfaceBodies = {
      for (final entry in widget.surfaceFacilities.entries)
        if (entry.value.isEmpty || entry.value.any((m) => m.pin == null))
          entry.key,
    };
    final metrics = <String, ({Size size, double leading})>{};
    final preview = _preview;
    final drag = preview?.drag;
    final facilities = preview != null && !preview.drag.surface
        ? preview.drag.previewOrbits(widget.facilities, preview.parent)
        : widget.facilities;
    final surfacePreview = <int, FacilityMarker>{};
    if (preview != null && drag != null && drag.surface) {
      if (drag.parentId case final old?) {
        surfacePreview[old] = FacilityMarker.preview(drag, EdnaTheme.danger);
      }
      surfacePreview[preview.parent] = FacilityMarker.preview(
        drag,
        EdnaTheme.ok,
      );
    }
    final planner = ColonyPlanner.of(context);
    final original = _DiagramPlan(
      tree.roots,
      widget.system,
      context,
      widget.facilities,
      surfaceBodies,
      planner?.projection,
      metrics,
    );
    final plan = identical(facilities, widget.facilities)
        ? original
        : _DiagramPlan(
            tree.roots,
            widget.system,
            context,
            facilities,
            surfaceBodies,
            planner?.projection,
            metrics,
          );
    final surveyById = {for (final body in widget.surveyBodies) body.id: body};
    final surveyByName = {
      for (final body in widget.surveyBodies) body.name: body,
    };
    SurveyBody? survey(BodyNode node) =>
        surveyById[node.body.id] ?? surveyByName[node.name];

    final gpu = _rendererReady ? _renderer : null;
    Widget diagram(
      _OrbitLayout layout, [
      Set<SystemBody> moving = const {},
      double lineOpacity = 1,
      bool useMeshes = false,
      Set<int> movingStations = const {},
    ]) => SizedBox(
      width: layout.size.width,
      height: layout.size.height,
      child: CustomPaint(
        painter: !useMeshes
            ? _OrbitLines(layout, lineOpacity, widget.showSurveyProgress)
            : null,
        child: Stack(
          // Stellar halos extend past the outer tiles. Only the viewport
          // should clip them, even if a tile overflows by a rounding error.
          clipBehavior: Clip.none,
          children: [
            if (lineOpacity > 0)
              for (final (:rect, :marker) in layout.markers)
                if (!movingStations.contains(marker.marketId))
                  Positioned.fromRect(
                    rect: rect,
                    child: IgnorePointer(
                      ignoring: widget.draggingFacility,
                      child: Opacity(
                        opacity: lineOpacity,
                        child: FittedBox(
                          child: SizedBox.square(
                            dimension: FacilityMarker.extent,
                            child: marker,
                          ),
                        ),
                      ),
                    ),
                  ),
            for (final (:owner, :belt, :cell, :tile) in layout.belts)
              Positioned(
                left: cell.dx - tile.width / 2,
                top: cell.dy - tile.above,
                width: tile.width,
                child: IgnorePointer(
                  ignoring: widget.draggingFacility,
                  child: _OrbitBody(
                    key: ValueKey('orbit-belt-${belt.name}'),
                    node: owner,
                    belt: belt,
                    tile: tile,
                    survey: survey(owner),
                    showProgress: widget.showSurveyProgress,
                  ),
                ),
              ),
            for (final MapEntry(key: node, value: cell) in layout.cells.entries)
              if (!moving.contains(node.body))
                Positioned(
                  key: node.body.id == null
                      ? ObjectKey(node.body)
                      : ValueKey((node.body.kind, node.body.id)),
                  left: cell.dx - layout.tiles[node]!.left,
                  top: cell.dy - layout.tiles[node]!.above,
                  width: layout.tiles[node]!.width,
                  child: _parentTarget(
                    node,
                    layout.tiles[node]!,
                    _OrbitBody(
                      mesh: useMeshes,
                      clock: _clocks[node.body],
                      surfaceHighlight: widget.surfaceHighlights[node.body.id],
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
                ),
            if (planner != null && lineOpacity > 0)
              for (final (:rect, :body, :surface) in layout.slots)
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    ignoring: widget.draggingFacility,
                    child: Opacity(
                      opacity: lineOpacity,
                      child: _BuildSlot(planner, body, surface),
                    ),
                  ),
                ),
            if (surfacePreview.isNotEmpty)
              for (final MapEntry(key: node, value: cell)
                  in layout.cells.entries)
                if (surfacePreview[node.body.id] case final marker?)
                  Positioned.fromRect(
                    rect: Rect.fromCircle(
                      center: cell,
                      radius: math.min(
                        BodyGlyph.discRadius(
                              node.body.kind,
                              layout.tiles[node]!.size,
                            ) *
                            .9,
                        (FacilityMarker.iconSize + 4) * _facilityScale / 2,
                      ),
                    ),
                    child: IgnorePointer(
                      child: FittedBox(
                        child: SizedBox.square(
                          dimension: FacilityMarker.iconSize + 4,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: EdnaTheme.bgBlack,
                              shape: BoxShape.circle,
                            ),
                            child: marker,
                          ),
                        ),
                      ),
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
        final fitted = original.fit(area.size);
        _fit = (
          offset: area.center - fitted.bounds.center * fitted.zoom,
          scale: fitted.zoom,
        );
        if (_automatic) _moveTo(_fit);
        return AnimatedBuilder(
          animation: Listenable.merge([_transition, _motion]),
          builder: (context, child) {
            final camera = _pose;
            var pose = camera;
            var layout = plan.at(camera.scale);
            if (preview != null) {
              for (final entry in layout.cells.entries) {
                if (entry.key.body.id != preview.parent) continue;
                pose = _previewPose(
                  camera.scale,
                  preview.pointer,
                  entry.value + preview.grab,
                  layout.bounds,
                  area,
                );
                if (pose.scale != camera.scale) {
                  layout = plan.at(pose.scale);
                  pose = (
                    scale: pose.scale,
                    offset:
                        preview.pointer -
                        (layout.cells[entry.key]! + preview.grab) * pose.scale,
                  );
                }
                break;
              }
            }
            final targetId = widget.markers.facilityId;
            final targetCell = targetId == null
                ? null
                : layout.markers
                      .where((m) => m.marker.marketId == targetId)
                      .firstOrNull
                      ?.rect
                      .center;
            final marked = {
              if (!widget.markers.isEmpty)
                for (final MapEntry(key: node, value: cell)
                    in layout.cells.entries)
                  if (widget.markers.marks(node.body)) node.body: cell,
            };
            _scheduleSurfaces(layout, pose, size);
            final phase = _reduceMotion
                ? (widget.orrery ? 1.0 : 0.0)
                : _transition.value;
            // Fade lines over an eighth of the time at either end, before
            // the eased motion carries bodies away from their connections.
            const lineFade = Interval(.875, 1);
            final t = Curves.easeInOutCubic.transform(phase);
            Widget layer(Widget content, [Set<SystemBody> moving = const {}]) {
              final facilityCenter = targetCell != null && t == 0
                  ? targetCell * pose.scale + pose.offset
                  : null;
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
                  CustomPaint(painter: _DiagramGrid(camera)),
                  if (!layout.size.isEmpty)
                    ClipRect(
                      clipBehavior: dim
                          ? Clip.antiAliasWithSaveLayer
                          : Clip.none,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (links.isNotEmpty && t == 0)
                            _tradeLayer(
                              links,
                              layout,
                              pose,
                              size,
                              _reduceMotion,
                            ),
                          if (gpu != null &&
                              known > 0 &&
                              !widget.orrery &&
                              t == 0)
                            IgnorePointer(
                              // Surface clocks must not repaint the grid,
                              // labels, station widgets or selection markers.
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  key: const ValueKey('orbit-meshes'),
                                  painter: _DiagramMeshes(
                                    gpu,
                                    layout,
                                    pose,
                                    MediaQuery.devicePixelRatioOf(context),
                                    Map.of(_clocks),
                                    widget.showSurveyProgress,
                                  ),
                                ),
                              ),
                            ),
                          Positioned.fromRect(
                            rect: diagramBounds,
                            child: FittedBox(child: content),
                          ),
                          if (marked.isNotEmpty || facilityCenter != null)
                            IgnorePointer(
                              child: CustomPaint(
                                painter: BodyMarkerPainter(widget.markers, {
                                  for (final MapEntry(key: body, value: cell)
                                      in marked.entries)
                                    if (!moving.contains(body))
                                      body: cell * pose.scale + pose.offset,
                                }, facilityCenter: facilityCenter),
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
              return _interactive(
                layer(diagram(layout, const {}, 1, gpu != null && known > 0)),
                plan,
                hasBodies: known > 0,
              );
            }
            // Match on the actual SystemBody shared by the two projections.
            // Synthetic gaps and undated bodies stay on the fading diagram.
            return OrreryView(
              map: map,
              showSurveyProgress: widget.showSurveyProgress,
              renderer: gpu,
              facilities: widget.facilities,
              surfaceFacilities: widget.surfaceFacilities,
              markers: widget.markers,
              flightRoute: widget.flightRoute,
              surfaceHighlights: widget.surfaceHighlights,
              focusRequest: widget.focusRequest,
              padding: widget.padding,
              controlsPadding: widget.controlsPadding,
              dimmedAreas: widget.dimmedAreas,
              orrerySelected: widget.orrery,
              onModeChanged: widget.onModeChanged,
              extraTools: _tools,
              colonyTools: _colonyTools,
              tradeLinks: links,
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
              diagramStations: {
                if (t < 1)
                  for (final (:rect, :marker) in layout.markers)
                    marker.marketId: Rect.fromCenter(
                      center: rect.center * pose.scale + pose.offset,
                      width: rect.width * pose.scale,
                      height: rect.height * pose.scale,
                    ),
              },
              diagramBuilder: (moving, stations) => layer(
                diagram(
                  layout,
                  moving,
                  lineFade.transform(1 - phase),
                  false,
                  stations,
                ),
                moving,
              ),
            );
          },
        );
      },
    );
  }

  // Fit the extra slot around the pointer, without changing the saved camera.
  _Pose _previewPose(
    double scale,
    Offset pointer,
    Offset anchor,
    Rect bounds,
    Rect area,
  ) {
    if (_automatic && area.contains(pointer) && bounds.contains(anchor)) {
      final fit = [
        (pointer.dx - area.left) / (anchor.dx - bounds.left),
        (area.right - pointer.dx) / (bounds.right - anchor.dx),
        (pointer.dy - area.top) / (anchor.dy - bounds.top),
        (area.bottom - pointer.dy) / (bounds.bottom - anchor.dy),
      ].reduce(math.min);
      // Avoid collapsing the diagram if the pointer grazes the viewport edge.
      scale = fit.clamp(scale * .5, scale);
    }
    return (offset: pointer - anchor * scale, scale: scale);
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
    labelOffset: tile.caption.center * pose.scale,
    label: tile.label,
    labelStyle: tile.labelStyle.copyWith(
      shadows: const [Shadow(color: EdnaTheme.panelBg, blurRadius: 3)],
      color: widget.showSurveyProgress && survey?.mapped == true
          ? EdnaTheme.ok
          : null,
    ),
    dimmed: node.placeholder,
  );

  void _fitSystem() {
    _automatic = true;
    _moveTo(_fit);
  }

  List<Widget> get _tools => [
    MapCopyButton(widget.system),
    ...widget.extraTools,
  ];

  List<Widget> get _colonyTools => [
    ...widget.colonyTools.take(1), // Claim or unclaim the system.
    if (widget.tradeLinks.isNotEmpty)
      IconButton(
        tooltip: "${tr('Trade links')} · ${_tradeMode.label}",
        icon: CustomPaint(
          size: const Size.square(24),
          painter: _TradeArrows(_tradeMode),
        ),
        onPressed: () {
          setState(() => _tradeMode = _tradeMode.next);
          EdnaAppSettings().tradeLinkMode = _tradeMode;
        },
      ),
    ...widget.colonyTools.skip(1),
  ];

  Widget _interactive(
    Widget layer,
    _DiagramPlan plan, {
    required bool hasBodies,
  }) => Stack(
    fit: StackFit.expand,
    children: [
      Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
            GestureBinding.instance.pointerSignalResolver.register(event, (_) {
              _panZoom(
                plan,
                event.localPosition,
                math.exp(-event.scrollDelta.dy * .0016),
              );
            });
          }
        },
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new,
                  (tap) => tap.onTap = () => BodyDetailsOverlay.close(context),
                ),
            ScaleGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<ScaleGestureRecognizer>(
                  () => ScaleGestureRecognizer(
                    allowedButtonsFilter: (buttons) =>
                        buttons == kPrimaryButton,
                  ),
                  (gesture) {
                    gesture.onStart = (details) {
                      _dragStart = _pose;
                      _anchor = details.localFocalPoint;
                    };
                    gesture.onUpdate = (details) => _panZoom(
                      plan,
                      details.localFocalPoint,
                      details.scale,
                      drag: true,
                    );
                  },
                ),
          },
          child: layer,
        ),
      ),
      if (hasBodies ||
          widget.extraTools.isNotEmpty ||
          widget.colonyTools.isNotEmpty)
        SystemToolbar(
          padding: widget.controlsPadding,
          orrery: false,
          onModeChanged: hasBodies ? widget.onModeChanged : null,
          onFit: hasBodies ? _fitSystem : null,
          extraTools: _tools,
          colonyTools: _colonyTools,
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
    var step = _diagramUnit * pose.scale;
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
  Rect caption,
  double left,
  double size,
  double radius,
  Size brackets,
  double stroke,
  bool hasSurfaceFacilities,
  Rect? badge,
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

/// Measure each name once, then reuse it for fit, manual zoom and previews.
class _DiagramPlan {
  _DiagramPlan(
    this.roots,
    this.system,
    this.context,
    this.facilities,
    this.surfaceBodies,
    this.projection,
    this.metrics,
  );
  final List<BodyNode> roots;
  final String system;
  final BuildContext context;
  final Map<int, List<FacilityMarker>> facilities;
  final Set<int> surfaceBodies;
  final ColonyProjection? projection;
  final Map<String, ({Size size, double leading})> metrics;
  late final _sides = _OrbitLayout(
    roots,
    system,
    context,
    facilities,
    surfaceBodies,
    projection,
    1,
    metrics,
  ).labelSides();
  _OrbitLayout? _last;

  _OrbitLayout at(double zoom) {
    if (_last?.zoom == zoom) return _last!;
    return _last = _OrbitLayout(
      roots,
      system,
      context,
      facilities,
      surfaceBodies,
      projection,
      zoom,
      metrics,
      _sides,
    );
  }

  // Fixed-size labels mean the whole diagram no longer scales linearly.
  // Each caption grows with its body until it reaches the normal font size.
  _OrbitLayout fit(Size area) {
    if (area.isEmpty) return at(1);
    double overflow(_OrbitLayout l) => math.max(
      l.bounds.width * l.zoom - area.width,
      l.bounds.height * l.zoom - area.height,
    );
    var high = at(2);
    var over = overflow(high);
    if (over <= 0) return high;
    var low = at(.1);
    var under = overflow(low);
    if (under > 0) return at(.5);
    // Between changes of the widest tile, extents are linear in zoom.
    for (var i = 0; i < 10 && under < -.005; i++) {
      final zoom =
          low.zoom +
          (high.zoom - low.zoom) * (i < 3 ? -under / (over - under) : .5);
      final trial = at(zoom);
      final error = overflow(trial);
      if (error.abs() < .005) return trial;
      if (error > 0) {
        high = trial;
        over = error;
      } else {
        low = trial;
        under = error;
      }
    }
    return _last = low;
  }

  // Keep the body nearest the pointer anchored as columns change width.
  Offset reflow(Offset point, double before, double after) {
    if (before == after) return point;
    final cells = at(before).cells;
    BodyNode? nearest;
    var best = double.infinity;
    for (final entry in cells.entries) {
      final distance = (entry.value - point).distanceSquared;
      if (distance < best) {
        best = distance;
        nearest = entry.key;
      }
    }
    if (nearest == null) return point;
    return point + (at(after).cells[nearest]! - cells[nearest]!);
  }
}

/// Places successive orbits on alternating axes. Barycentres group bodies
/// on the same axis and give perpendicular orbits their own slot.
class _OrbitLayout {
  final Map<int, List<FacilityMarker>> facilities;
  final Set<int> surfaceBodies;
  final ColonyProjection? projection;
  final markers = <({Rect rect, FacilityMarker marker})>[];
  final slots = <({Rect rect, SystemBody body, bool surface})>[];
  static const _extent = FacilityMarker.extent * _facilityScale;
  List<FacilityMarker> _facilities(BodyNode node) =>
      node.body.countsForDiscovery
      ? facilities[node.body.id] ?? const []
      : const [];
  int _openOrbits(BodyNode node) =>
      node.placeholder || !node.body.countsForDiscovery
      ? 0
      : projection?.free[node.body.id]?.orbit ?? 0;
  bool _hasMarkers(BodyNode node) =>
      _facilities(node).isNotEmpty || _openOrbits(node) > 0;
  _OrbitLayout(
    final List<BodyNode> roots,
    this.system,
    this.context,
    this.facilities,
    this.surfaceBodies,
    this.projection,
    this.zoom,
    this.metrics, [
    this.sides,
  ]) {
    final stars = _placeGroup(
      roots.where(BodyNode.isStellar),
      Offset.zero,
      Axis.vertical,
      0,
    );
    final otherRoots = roots.where((final node) => !BodyNode.isStellar(node));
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
  final double zoom;
  final Map<String, ({Size size, double leading})> metrics;
  final Map<BodyNode, AxisDirection>? sides;
  final _occupied = <Offset, Set<AxisDirection>>{};

  // Use the actual connector endpoints, including the elbows and brackets
  // of binary orbits. Their directions do not depend on the column widths.
  Map<BodyNode, AxisDirection> labelSides() => {
    for (final entry in cells.entries)
      entry.key:
          const [
            AxisDirection.down,
            AxisDirection.up,
            AxisDirection.left,
            AxisDirection.right,
          ].firstWhere(
            (side) => _occupied[entry.value]?.contains(side) != true,
            orElse: () => AxisDirection.right,
          ),
  };

  void _edge(Offset from, Offset to) {
    if (sides != null || from == to) return;
    final side = from.dx == to.dx
        ? (from.dy < to.dy ? AxisDirection.down : AxisDirection.up)
        : (from.dx < to.dx ? AxisDirection.right : AxisDirection.left);
    (_occupied[from] ??= {}).add(side);
    (_occupied[to] ??= {}).add(flipAxisDirection(side));
  }

  final Map<BodyNode, Offset> cells = {};
  final Map<BodyNode, _OrbitTile> tiles = {};
  // Belts get their own hit targets, never a body ID or a second star marker.
  final belts =
      <({BodyNode owner, BodyRing belt, Offset cell, _OrbitTile tile})>[];
  final lines = Path();
  late final Size size;
  late final Path lineClip = _lineClip();

  Path _lineClip() {
    final clip = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(OrreryScene.orbitWidth / zoom));
    // Only translucent discs need a cutout.
    cells.forEach((node, center) {
      if (node.body.edsmOnly) {
        final radius = BodyGlyph.discRadius(node.body.kind, tiles[node]!.size);
        clip.addOval(Rect.fromCircle(center: center, radius: radius));
      }
    });
    return clip;
  }

  // Do not count the layout's trailing blank line or the width reserved for
  // a whole column as part of the visible bounds of its last body.
  late final Rect bounds = _contentBounds();

  Rect _contentBounds() {
    Rect? box;
    for (final MapEntry(key: node, value: center) in cells.entries) {
      final tile = tiles[node]!;
      final half = math.max(
        tile.radius,
        BodyGlyph.discRadius(node.body.kind, tile.size) *
            BodyGlyph.ringScale(node.body.rings),
      );
      final rect = Rect.fromCenter(
        center: center,
        width: 2 * half,
        height: 2 * tile.radius,
      ).expandToInclude(tile.caption.shift(center));
      box = box?.expandToInclude(rect) ?? rect;
    }
    for (final (:cell, :tile, owner: _, belt: _) in belts) {
      final rect = Rect.fromCenter(
        center: cell,
        width: BeltGlyph.size.width,
        height: BeltGlyph.size.height,
      ).expandToInclude(tile.caption.shift(cell));
      box = box?.expandToInclude(rect) ?? rect;
    }
    for (final item in markers) {
      box = box?.expandToInclude(item.rect) ?? item.rect;
    }
    for (final item in slots) {
      box = box?.expandToInclude(item.rect) ?? item.rect;
    }
    if (box == null) return Rect.zero;
    final pathBounds = lines.getBounds();
    if (pathBounds != Rect.zero) box = box.expandToInclude(pathBounds);
    return box;
  }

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
    // Infrastructure occupies the innermost slots on the same axis as
    // this body's planets or moons, independent of their orbital distances.
    if (owner != null) {
      final horizontal = axis == Axis.horizontal;
      const half = _extent / 2;
      const margin = 4.0;
      final ordered = FacilityMarker.orbitOrder(
        _facilities(owner),
        owner.body.id,
      );
      final count = ordered.length + _openOrbits(owner);
      for (var i = 0; i < count; i++) {
        final marker = i < ordered.length ? ordered[i] : null;
        final radius =
            (marker?.connectorRadius ?? FacilityMarker.iconSize / 2 + 2) *
            _facilityScale;
        final gap = horizontal ? Offset(radius, 0) : Offset(0, radius);
        final cell = horizontal
            ? Offset(end.dx + margin + half, origin.dy)
            : Offset(
                origin.dx + sharedColumn!.left,
                end.dy + (items.isEmpty ? 0 : margin) + half,
              );
        final rect = Rect.fromCenter(
          center: cell,
          width: _extent,
          height: _extent,
        );
        if (marker == null) {
          slots.add((rect: rect, body: owner.body, surface: false));
        } else {
          markers.add((rect: rect, marker: marker));
        }
        end = _bounds(end, rect.inflate(margin).bottomRight);
        items.add((anchor: cell, near: cell - gap, far: cell + gap, end: end));
      }
    }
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

  Iterable<BodyNode> _satellites(final BodyNode node) =>
      BodyNode.isStellar(node)
      ? node.children.where((final child) => !BodyNode.isStellar(child))
      : node.children;

  _OrbitColumn _horizontalColumn(final BodyNode node, final int depth) {
    if (node.body.kind == BodyKind.barycentre) return const _OrbitColumn(0, 0);
    final tile = _tile(node, depth);
    final half = _hasMarkers(node) ? _extent / 2 + 4 : 0.0;
    return _OrbitColumn(
      math.max(tile.left, half),
      math.max(tile.width - tile.left, half),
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
        final tile = _tile(node, depth);
        column = column.fit(_OrbitColumn(tile.left, tile.width - tile.left));
        if (node.orbitKind == BodyKind.star) {
          column = column.fit(
            _verticalColumn(node.children.where(BodyNode.isStellar), 0),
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
        final size = _glyphSize(node, moon: depth > 0);
        final hasSurfaceFacilities =
            node.body.kind == BodyKind.planet &&
            surfaceBodies.contains(node.body.id);
        final radii = BodyGlyph.diagramRadii(
          node.body.kind,
          size,
          hasAtmosphere: node.body.hasSurfaceAtmosphere,
          landable: node.body.landable == true,
          hasSurfaceFacilities: hasSurfaceFacilities,
        );
        final radius = radii.outline;
        final ringed = node.body.rings.any((ring) => !ring.isBelt);
        final free = projection?.free[node.body.id];
        Rect? badge;
        if (free != null && node.body.landable == true) {
          final used = projection?.occupied[node.body.id]?.surface ?? 0;
          final total = used + free.surface;
          if (total > 0) {
            const width = 1.2 * FacilityMarker.iconSize * _facilityScale;
            const height = width * .4;
            badge = Rect.fromCenter(
              center: Offset(0, -radii.top - height / 2 + .4),
              width: total < 10 ? width : width * 1.35,
              height: height,
            );
          }
        }
        return _measure(
          label,
          size,
          radius,
          diameter: 2 * BodyGlyph.discRadius(node.body.kind, size),
          hasSurfaceFacilities: hasSurfaceFacilities,
          badge: badge,
          above: node.body.kind == BodyKind.star ? size / 2 : radii.top,
          // A star's paint box includes its glow. Only the disc and any
          // physical rings need to push the next orbital slot to the right.
          width: node.body.kind == BodyKind.star && !ringed
              ? 2 * radius
              : math.max(
                  BodyGlyph.diagramWidth(node.body.kind, size, node.body.rings),
                  2 * radius,
                ),
          glyphBounds: Size.square(2 * radius),
          clearance: node.body.kind == BodyKind.planet,
          side: sides?[node] ?? AxisDirection.down,
          ringed: ringed,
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
      diameter: size.shortestSide,
      above: size.height / 2,
      width: size.width,
      glyphBounds: size,
    );
  }

  _OrbitTile _measure(
    String label,
    double size,
    double radius, {
    required double diameter,
    required double above,
    required double width,
    required Size glyphBounds,
    AxisDirection side = AxisDirection.down,
    bool ringed = false,
    bool clearance = false,
    bool hasSurfaceFacilities = false,
    Rect? badge,
  }) {
    if (badge != null) {
      above = -badge.top;
      width = math.max(width, badge.width);
    }
    // Keep both the frame and the space to the caption in screen pixels.
    final gap = BodyBrackets.diagramStroke / zoom;
    final padding = clearance ? 2 * gap : gap;
    final brackets = Size(
      glyphBounds.width + 2 * padding,
      glyphBounds.height + 2 * padding,
    );
    final base = DefaultTextStyle.of(context).style.merge(_bodyLabelStyle);
    final style = MediaQuery.boldTextOf(context)
        ? base.copyWith(fontWeight: FontWeight.bold)
        : base;
    // Text is measured once in screen pixels. Reserve its inverse-scaled
    // rectangle in diagram space, only on the side where it will be drawn.
    final labelScale = BodyGlyph.labelScale(diameter * zoom) / zoom;
    final measurement = metrics.putIfAbsent(label, () {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final measured = painter.size;
      // Sintony capitals rise 730 units per em above the baseline.
      final leading =
          painter.computeDistanceToActualBaseline(TextBaseline.alphabetic) -
          style.fontSize! * .73;
      painter.dispose();
      return (size: measured, leading: leading);
    });
    final text = measurement.size * labelScale;
    final y = brackets.height / 2 + gap;
    final x = math.max(brackets.width / 2, ringed ? width / 2 : 0.0) + gap;
    final position = switch (side) {
      AxisDirection.down => Offset(
        0,
        y + text.height / 2 - measurement.leading * labelScale,
      ),
      AxisDirection.up => Offset(
        0,
        -(hasSurfaceFacilities || badge != null
                ? math.max(y, above + gap)
                : y) -
            text.height / 2,
      ),
      AxisDirection.left => Offset(-x - text.width / 2, 0),
      AxisDirection.right => Offset(x + text.width / 2, 0),
    };
    final caption = Rect.fromCenter(
      center: position,
      width: text.width,
      height: text.height,
    );
    final left = math.max(width / 2, -caption.left) + _bodyPadding;
    final right = math.max(width / 2, caption.right) + _bodyPadding;
    return (
      label: label,
      caption: caption,
      left: left,
      labelStyle: style,
      size: size,
      radius: radius,
      brackets: brackets,
      stroke: gap,
      hasSurfaceFacilities: hasSurfaceFacilities,
      badge: badge,
      width: left + right,
      above: math.max(above, -caption.top),
      below: math.max(y, caption.bottom) + _bodyPadding,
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
    if (tile.badge case final badge?) {
      slots.add((rect: badge.shift(anchor), body: node.body, surface: true));
    }
    final bottom = anchor.dy + tile.below;
    // A moon's satellites start beside the moon, even when a wider
    // planet or a sibling's label determines the shared column width.
    final children = _placeGroup(
      satellites,
      horizontalOrbit
          ? anchor.translate(tile.width - tile.left, 0)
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
        node.children.where(BodyNode.isStellar),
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
    math.max(
      _hasMarkers(node) ? _extent / 2 + 4 : 0.0,
      node.body.rings.any((r) => r.isBelt) ? BeltGlyph.size.height / 2 : 0.0,
    ),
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
    if (children.any(BodyNode.isStellar)) {
      return children.where((final n) => !BodyNode.isStellar(n));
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
      final stellar = BodyNode.isStellar(node);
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
            ? gap.translate(0, _junctionGap + 3)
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
    // Keep both outer corners on one contour so the stroke joins them.
    _line(junctions.first.anchor, near);
    _continueLine(near, bracketEnd);
    final joinsLast = bracketEnd == far && junctions.length > 1;
    if (joinsLast) _continueLine(far, junctions.last.anchor);
    for (var i = 1; i < junctions.length - (joinsLast ? 1 : 0); i++) {
      final point = junctions[i].anchor;
      _line(onBracket(point), point);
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
    lines.moveTo(from.dx, from.dy);
    _continueLine(from, to);
  }

  void _continueLine(Offset from, Offset to) {
    _edge(from, to);
    lines.lineTo(to.dx, to.dy);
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
        _line(from, firstTurn);
        _continueLine(firstTurn, secondTurn);
        _continueLine(secondTurn, to);
      }
      from = member.far;
    }
  }
}

class _DiagramMeshes extends CustomPainter {
  _DiagramMeshes(
    this.renderer,
    this.layout,
    this.pose,
    this.ratio,
    this.clocks,
    this.showSurveyProgress,
  ) : super(repaint: Listenable.merge(clocks.values));
  final OrreryRenderer renderer;
  final _OrbitLayout layout;
  final _Pose pose;
  final double ratio;
  final Map<SystemBody, SurfaceClock> clocks;
  final bool showSurveyProgress;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(pose.offset.dx, pose.offset.dy);
    canvas.scale(pose.scale);
    _OrbitLines(layout, 1, showSurveyProgress).paint(canvas, layout.size);
    canvas.restore();
    renderer.diagram(canvas, size, ratio, [
      for (final MapEntry(key: node, value: center) in layout.cells.entries)
        if (!node.predicted &&
            node.body.kind != BodyKind.barycentre &&
            !(node.placeholder && node.body.kind == BodyKind.planet))
          (
            body: node.body,
            center: center * pose.scale + pose.offset,
            radius:
                BodyGlyph.discRadius(node.body.kind, layout.tiles[node]!.size) *
                pose.scale,
            dimmed: node.placeholder,
            time: clocks[node.body]?.value,
          ),
    ], showSurveyProgress: showSurveyProgress);
  }

  @override
  bool shouldRepaint(_DiagramMeshes old) =>
      showSurveyProgress != old.showSurveyProgress ||
      renderer != old.renderer ||
      layout != old.layout ||
      pose != old.pose ||
      ratio != old.ratio;
}

class _OrbitLines extends CustomPainter {
  const _OrbitLines(this.layout, this.opacity, this.showSurveyProgress);

  final bool showSurveyProgress;

  final _OrbitLayout layout;
  final double opacity;

  @override
  void paint(final Canvas canvas, final Size size) {
    if (opacity == 0) return;
    final paint = Paint()
      ..color = FacilityMarker.lineColor.withValues(alpha: opacity)
      ..strokeWidth = OrreryScene.orbitWidth / layout.zoom
      ..style = PaintingStyle.stroke;
    canvas.save();
    if (showSurveyProgress) {
      canvas.clipPath(layout.lineClip, doAntiAlias: false);
    }
    canvas.drawPath(layout.lines, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(final _OrbitLines oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.opacity != opacity ||
      oldDelegate.showSurveyProgress != showSurveyProgress;
}

/// An orbital slot has its own place on the orbit chain. Surface slots
/// share a counter just above the landing arc.
class _BuildSlot extends StatelessWidget {
  const _BuildSlot(this.planner, this.body, this.surface);

  final ColonyPlannerState planner;
  final SystemBody body;
  final bool surface;

  @override
  Widget build(BuildContext context) {
    final used = planner.projection.occupied[body.id]?.surface ?? 0;
    final free = planner.projection.free[body.id]?.surface ?? 0;
    final full = surface && free == 0;
    final color = full ? Colors.white : EdnaTheme.ok;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            full ? planner.editSlots(body) : planner.editPlan(body, surface),
        onSecondaryTapUp: (d) => planner.showSlotMenu(body, d.globalPosition),
        onLongPressStart: (d) => planner.showSlotMenu(body, d.globalPosition),
        child: surface
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: systemMapBackground,
                  border: Border.all(color: color, width: .32),
                ),
                child: Row(
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: ColoredBox(
                        color: color,
                        child: Padding(
                          padding: const EdgeInsets.all(.7),
                          child: FittedBox(
                            child: StationGlyph.centeredIcon(
                              IcarusIcons.planetaryPort,
                              FacilityMarker.iconSize,
                              systemMapBackground,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: .8,
                          vertical: .6,
                        ),
                        child: FittedBox(
                          child: Text(
                            '$used/${used + free}',
                            style: _bodyLabelStyle.copyWith(
                              height: 1,
                              color: color,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Semantics(
                button: true,
                label: tr('Plan orbital facility'),
                child: CustomPaint(painter: _FreeOrbit(color)),
              ),
      ),
    );
  }
}

class _FreeOrbit extends CustomPainter {
  const _FreeOrbit(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const radius = FacilityMarker.iconSize * _facilityScale / 2;
    const step = math.pi / 6;
    final ring = Rect.fromCircle(center: center, radius: radius - .3);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = color.withValues(alpha: .64)
      ..strokeWidth = .6;
    for (var i = 0; i < 12; i++) {
      canvas.drawArc(ring, (i - .3) * step, .6 * step, false, paint);
    }
    paint
      ..color = color
      ..strokeWidth = 1.24;
    const arm = radius * .57;
    canvas.drawLine(center.translate(-arm, 0), center.translate(arm, 0), paint);
    canvas.drawLine(center.translate(0, -arm), center.translate(0, arm), paint);
  }

  @override
  bool shouldRepaint(_FreeOrbit old) => old.color != color;
}

class _OrbitBody extends StatelessWidget {
  final SurfaceClock? clock;
  final bool mesh;
  const _OrbitBody({
    this.mesh = false,
    this.clock,
    super.key,
    required this.node,
    required this.tile,
    required this.showProgress,
    this.surfaceHighlight,
    this.belt,
    this.survey,
  });

  final BodyNode node;
  final Color? surfaceHighlight;
  final BodyRing? belt;
  final _OrbitTile tile;
  final bool showProgress;
  final SurveyBody? survey;

  Widget _label(Color? color) {
    return FittedBox(
      child: Text(
        tile.label,
        maxLines: 1,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        textAlign: TextAlign.center,
        style: tile.labelStyle.copyWith(color: color),
      ),
    );
  }

  @override
  Widget build(final BuildContext context) {
    final body = node.body;
    final band = belt;
    final unknown =
        node.predicted || node.placeholder && body.kind == BodyKind.planet;
    final mapped = survey?.mapped == true;
    final selection = body.rings.isEmpty
        ? null
        : BodyDetailsOverlay.selectionOf(context, body);
    final selectedRing = selection != null && selection.body.sameBody(body)
        ? selection.ring
        : null;
    final glyphAndLabel = SizedBox(
      height: tile.above + tile.below - _bodyPadding,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: tile.above - (unknown ? tile.radius : tile.size / 2),
            left:
                tile.left -
                (band != null
                    ? BeltGlyph.size.width / 2
                    : unknown
                    ? tile.radius
                    : BodyGlyph.diagramWidth(body.kind, tile.size, body.rings) /
                          2),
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
                      mesh: mesh,
                      clock: mesh ? null : clock,
                      body: body,
                      kind: body.kind,
                      subType: body.subType,
                      hasAtmosphere: body.hasSurfaceAtmosphere,
                      landable:
                          tile.hasSurfaceFacilities || body.landable == true,
                      hasSurfaceFacilities: tile.hasSurfaceFacilities,
                      rings: body.rings,
                      highlightedRing: selectedRing,
                      size: tile.size,
                    ),
            ),
          ),
          Positioned.fromRect(
            rect: tile.caption.shift(Offset(tile.left, tile.above)),
            child: _label(
              unknown
                  ? EdnaTheme.textDisabled
                  : showProgress && mapped
                  ? EdnaTheme.ok
                  : null,
            ),
          ),
        ],
      ),
    );
    final filter = bodyColorFilter(
      preview: showProgress && body.edsmOnly,
      dimmed: node.placeholder && !unknown,
    );
    final cell = filter != null
        ? ColorFiltered(colorFilter: filter, child: glyphAndLabel)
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
      relatedHighlight: surfaceHighlight,
      name: band?.name ?? (node.name.isEmpty ? tile.label : node.name),
      belt: band,
      survey: survey,
      focusOnDoubleTap:
          !node.placeholder && (band == null || band.hasDimensions),
      ringAt: band != null || body.rings.isEmpty || unknown
          ? null
          : (point) => BodyGlyph.pickRing(
              point - Offset(tile.left, tile.above),
              body,
              tile.size,
            ),
      highlight: (color) => Positioned(
        left: tile.left - tile.brackets.width / 2,
        top: tile.above - tile.brackets.height / 2,
        width: tile.brackets.width,
        height: tile.brackets.height,
        child: CustomPaint(
          key: const ValueKey('orbit-body-hover'),
          painter: BodyBrackets(color, stroke: tile.stroke),
        ),
      ),
      child: cell,
    );
  }
}

// Approximate visible disc radii in map grid units, measured in Sol,
// Alpha Centauri, HD 31798 and Wredguia WQ-D d12-14. Numbered stars
// follow the planet scale but still draw a stellar glyph.
double _glyphSize(BodyNode node, {required bool moon}) {
  final body = node.body;
  final stellar = node.orbitKind == BodyKind.star;
  final radius = stellar ? body.solarRadii : body.physicalRadiusKm;
  if (radius != null && radius.isFinite && radius > 0) {
    final units = stellar
        ? 1 + 6 * (radius / (radius + 1.5))
        : math.min(7.0, .16 + radius / 52000);
    return units * _diagramUnit / BodyGlyph.discRadius(body.kind, 1);
  }
  // Keep the existing placeholder sizes when the radius is unknown.
  if (body.kind == BodyKind.star) return 78;
  if (body.subType?.toLowerCase().contains('giant') == true) return 63;
  return moon ? 33 : 45;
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
