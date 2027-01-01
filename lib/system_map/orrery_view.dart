import 'dart:async';
import 'dart:ui' show FrameTiming, FramePhase;
import 'dart:math' as math;

import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_surface.dart' show rotationAngle;
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_toolbar.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Each double click is a new camera request, even for the same body.
final class OrreryFocus {
  OrreryFocus(
    this.body, {
    this.belt,
    this.spot,
    this.facilityId,
    this.closeUp = false,
  });

  final SystemBody body;
  final BodyRing? belt;
  final SurfaceSpot? spot;
  final int? facilityId;
  final bool closeUp;
}

/// Interactive view of measured orbits, with a clock independent of gameplay.
class OrreryView extends StatefulWidget {
  const OrreryView({
    super.key,
    required this.map,
    this.renderer,
    this.facilities = const {},
    this.surfaceFacilities = const {},
    this.markers = const BodyMarkers(),
    this.flightRoute = const [],
    this.surfaceHighlights = const {},
    this.focusRequest,
    this.padding = defaultPadding,
    this.controlsPadding = EdgeInsets.zero,
    this.dimmedAreas = const [],
    this.orrerySelected = true,
    this.onModeChanged,
    this.extraTools = const [],
    this.colonyTools = const [],
    this.progress = 1,
    this.orbitOpacity = 1,
    this.showSurveyProgress = false,
    this.diagram = const {},
    this.diagramStations = const {},
    this.diagramBuilder,
    this.tradeLinks = const [],
  });

  static const defaultPadding = EdgeInsets.fromLTRB(32, 60, 32, 56);

  final SystemMap map;
  final OrreryRenderer? renderer;
  final Map<int, List<FacilityMarker>> facilities;
  final Map<int, List<FacilityMarker>> surfaceFacilities;
  final BodyMarkers markers;
  final List<SystemBody> flightRoute;
  final Map<int, Color> surfaceHighlights;

  /// Start a flight during the morph or refocus the current Orrery.
  final OrreryFocus? focusRequest;

  /// Margins used when framing the system. The grid fills the entire view.
  final EdgeInsets padding;

  /// Reserve space for the host's overlays around the Orrery's controls.
  final EdgeInsets controlsPadding;
  final List<Rect> dimmedAreas;
  final bool orrerySelected;
  final ValueChanged<bool>? onModeChanged;
  final List<Widget> extraTools;
  final List<Widget> colonyTools;
  final double progress;
  final double orbitOpacity;
  final bool showSurveyProgress;
  final Map<SystemBody, DiagramBody> diagram;
  final Map<int, Rect> diagramStations;

  /// The connectors and any diagram bodies without a projected counterpart.
  final Widget Function(Set<SystemBody> moving, Set<int> stations)?
  diagramBuilder;
  final List<EconomyConnection> tradeLinks;

  @override
  State<OrreryView> createState() => _OrreryViewState();
}

class _OrreryViewState extends State<OrreryView>
    with TickerProviderStateMixin, BodyHoverSource {
  late OrreryModel _model = OrreryModel.forDisplay(widget.map);
  OrreryNode? _target;
  bool _ownOrbit = false;
  OrreryNode? get _anchor =>
      (_ownOrbit ? _target?.parent : _target?.focus) ?? _model.primary;

  final _camera = OrbitCamera(galacticBounds: false);
  Size _size = Size.zero;
  EdgeInsets? _padding;
  GalaxyCameraPose? _overview;
  bool _fitPending = false;
  final _pointer = ValueNotifier<Offset?>(null);

  DateTime _time = DateTime.now().toUtc();
  // Moving the camera changes the projection, not the Kepler solution.
  // Never mutate positions already held by a previous frame.
  (OrreryNode?, DateTime)? _positionKey;
  Map<OrreryNode, OrbitPoint> _positions = const {};
  List<Widget>? _bodyItems;

  DateTime? _start;
  int _speed = 1;
  late final Ticker _ticker;
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  late final Timer _clock;
  final _surfaceClock = ValueNotifier(DateTime.now());
  Timer? _surfaceTimer;
  int _surfaceInterval = 1000;
  int _facilityInterval = 1000;
  DateTime? _lastFacilityFrame;

  // Keep the orbit calculation and controls at 1 Hz in real time.
  void _scheduleSurface(int interval) {
    if (_surfaceInterval == interval) return;
    _surfaceTimer?.cancel();
    _surfaceInterval = interval;
    if (interval < 1000) {
      _surfaceTimer = Timer.periodic(Duration(milliseconds: interval), (_) {
        final now = DateTime.now();
        _surfaceClock.value = now;
        // Icons and their hit targets move together. Reuse the cached
        // Kepler positions between one-second orbit updates.
        if (_facilityInterval < 1000 &&
            now.difference(_lastFacilityFrame ?? _time).inMilliseconds >=
                _facilityInterval) {
          setState(() => _lastFacilityFrame = now);
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();

    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_speed == 1) {
        setState(() => _time = DateTime.now().toUtc());
        _surfaceClock.value = _time;
        BodyDetailsOverlay.setTime(context, _time);
      }
    });
    _ticker = createTicker((elapsed) {
      setState(() => _time = _start!.add(elapsed * _speed));
      BodyDetailsOverlay.setTime(context, _time);
    });
  }

  void _setSpeed(int speed) {
    _ticker.stop();
    setState(() {
      _speed = speed;
      if (speed == 1) {
        _time = DateTime.now().toUtc();
        _surfaceClock.value = _time;
        BodyDetailsOverlay.setTime(context, _time);
      } else {
        _start = _time;
        _ticker.start();
      }
    });
  }

  @override
  void dispose() {
    _surfaceTimer?.cancel();

    _pointer.dispose();
    _surfaceClock.dispose();
    _clock.cancel();
    _ticker.dispose();
    _flow.dispose();
    _camera.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(OrreryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showSurveyProgress != oldWidget.showSurveyProgress) {
      _bodyItems = null;
    }
    if (widget.map.addressKey != oldWidget.map.addressKey ||
        widget.map.name != oldWidget.map.name ||
        !listEquals(widget.map.bodies, oldWidget.map.bodies)) {
      _model = OrreryModel.forDisplay(widget.map);
      _bodyItems = null;
      _target = _model.match(_target?.body);
      _scheduleFit();
    }
    final request = widget.focusRequest;
    if (request != null && request != oldWidget.focusRequest) {
      // The mounted camera notifies its navigation widget when a flight starts.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || request != widget.focusRequest) return;
        _focusRequest(request);
      });
    }
  }

  void _focusRequest(OrreryFocus request) {
    if (_model.match(request.body) case final node?) {
      _fit(
        node,
        belt: request.belt,
        facilityId: request.facilityId,
        spot: request.spot,
        closeUp: request.closeUp,
        toggleZoom: !request.closeUp,
      );
    }
  }

  // Surface sites face the camera. For orbiting facilities look down on
  // the equatorial track while keeping the facility on the optical axis.
  ({OrbitPoint direction, OrbitPoint focus})? _facilityView(
    OrreryNode node,
    int id,
  ) {
    final parent = node.body.id;
    final axes = node.equator;
    final period = node.body.rotationPeriodDays;
    for (final marker
        in widget.surfaceFacilities[parent] ?? const <FacilityMarker>[]) {
      if (marker.pin != null || marker.marketId != id) continue;

      const rad = math.pi / 180;
      final direction = axes.surfaceNormal(
        marker.latitude * rad,
        marker.longitude * rad + rotationAngle(period, _time),
      );
      return (direction: direction, focus: orbitOrigin);
    }
    final markers = widget.facilities[parent];
    if (markers == null) return null;
    final ordered = FacilityMarker.orbitOrder(markers, parent);
    final index = ordered.indexWhere((m) => m.marketId == id);
    if (index < 0) return null;
    final radial = OrreryScene.orbitalDirection(
      axes,
      OrreryScene.facilityPhase(
        node.body,
        _speed == 1 ? _surfaceClock.value : _time,
      ),
      index,
      ordered.length,
    );
    final km = node.body.physicalRadiusKm;
    if (km == null || !km.isFinite || km <= 0) return null;
    const pitch = math.pi / 12;
    final up = axes.normal.y < 0 ? axes.normal * -1 : axes.normal;
    final direction = radial * math.cos(pitch) + up * math.sin(pitch);
    final position = radial * (km * OrreryScene.facilityOrbitFactor);
    // Keep the planet's zoom depth by shifting only across the image plane.
    final focus = position - direction * position.dot(direction);
    return (direction: direction, focus: focus);
  }

  void _scheduleFit() {
    if (_overview == null || _fitPending) return;
    _fitPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitPending = false;
      if (mounted && _overview != null) _fit(null);
    });
  }

  void _cameraChanged() {
    // Keep an automatic fit through its own animation. A wheel gesture can
    // begin before its first change of distance, so latch it immediately.
    if (_camera.targetPose != _overview ||
        (_camera.animating && !_camera.centering)) {
      _overview = null;
    }
    setState(() {});
  }

  void _fit(
    OrreryNode? target, {
    bool animate = true,
    bool ownOrbit = false,
    bool toggleZoom = false,
    bool closeUp = false,
    BodyRing? belt,
    int? facilityId,
    SurfaceSpot? spot,
  }) {
    final old = _anchor;
    _target = target;
    _ownOrbit = ownOrbit;
    final anchor = _anchor;
    if (old != null && anchor != null && old != anchor) {
      if (old.frame == anchor.frame) {
        final locations = old.frame.positions(_time);
        _camera.focus = _camera.focus + locations[old]! - locations[anchor]!;
      } else {
        animate = false;
      }
    }
    var azimuth = target == null
        ? _model.overviewAzimuth
        : _camera.pose.azimuth;
    var elevation = target == null ? .74 : _camera.elevation;
    var radius = target == null
        ? anchor?.span ?? 0
        : target == anchor
        ? target.focusSpan
        : target.orbitSpan;
    if (target != null && belt != null && belt.hasDimensions) {
      // Frame this band independently of distant planets and other belts.
      // Look down at 30° to both the grid and the belt. Solve for the
      // nearest yaw where the eye direction dotted with each normal is .5.
      radius = belt.outerRadiusKm!;
      final normal = target.equator.normal;
      final up = normal.y < 0 ? normal * -1 : normal;
      elevation = math.pi / 6;
      if (up.y < 1 - 1e-12) {
        final yaw = math.atan2(up.x, -up.z);
        final offset = math.acos(
          math.tan(elevation) * math.sqrt((1 - up.y) / (1 + up.y)),
        );
        azimuth = yaw + (math.sin(azimuth - yaw) < 0 ? -offset : offset);
      }
    }
    var center = orbitOrigin;
    if (target != null && (facilityId != null || spot != null)) {
      final view = spot == null
          ? _facilityView(target, facilityId!)
          : (direction: spot.normal(target, _time), focus: orbitOrigin);
      if (view != null) {
        center = view.focus;
        final direction = view.direction;
        azimuth = math.atan2(direction.x, -direction.z);
        elevation = math.asin(direction.y.clamp(-1.0, 1.0));
      }
    }
    final km = anchor?.body.physicalRadiusKm;
    var fitRadius = radius > 0
        ? math.max(radius, km ?? 0.0)
        : math.max(1, km ?? 100000) * 5.0;
    double? diameter;
    if ((closeUp || (toggleZoom && old == anchor)) &&
        belt == null &&
        target == anchor &&
        km != null &&
        km.isFinite &&
        km > 0) {
      // Check the actual zoom so a manual zoom always returns to orbit first.
      final orbit = _camera.sphereFit(
        fitRadius,
        _size,
        padding: widget.padding,
      );
      if (closeUp || (_camera.distance / orbit.distance - 1).abs() < 1e-6) {
        // Fit the complete effect. Only neutron stars supply a predicted
        // physical jet length. A white dwarf keeps its scanned radius.
        if (anchor!.jets case final jets?) {
          fitRadius = jets is Pulsar ? jets.extentKm : km;
          final area = widget.padding.deflateRect(Offset.zero & _size);
          diameter =
              (area.isEmpty ? _size.shortestSide : area.shortestSide) *
              .82 /
              (jets is WhiteDwarfJets ? WhiteDwarfJets.radii : 1);
        } else {
          fitRadius = km;
          diameter = _size.shortestSide * (anchor.body.isBlackHole ? .30 : .50);
        }
      }
    }
    _camera.fitSphere(
      center,
      fitRadius,
      _size,
      padding: widget.padding,
      diameter: diameter,
      extent: radius > 0 && (target == null || ownOrbit)
          ? anchor?.extent
          : null,
      azimuth: azimuth,
      elevation: elevation,
      animate: animate && MediaQuery.maybeDisableAnimationsOf(context) != true,
    );
    _overview = target == null ? _camera.targetPose : null;
  }

  void _focusOn(OrreryNode? node) {
    BodyDetailsOverlay.cancelPreview(context);
    _fit(node);
  }

  bool _menuOpen = false;

  SurfaceSpot? _spotAt(OrreryScene scene, OrreryHit? hit, Offset point) {
    if (hit == null ||
        hit.orbit ||
        hit.ring != null ||
        hit.node.body.landable != true ||
        scene.progress != 1) {
      return null;
    }
    final p = scene.surfaceCoordinates(hit.node, point);
    if (p == null) return null;
    const degrees = 180 / math.pi;
    return (
      body: hit.node.body,
      latitude: p.latitude * degrees,
      longitude: p.longitude * degrees,
    );
  }

  Future<void> _bodyMenu(OrreryScene scene, Offset global, Offset local) async {
    final hit = scene.pick(local);
    if (hit == null || hit.orbit) return;
    final body = hit.node.body;
    _menuOpen = true;
    try {
      await BodyDetailsOverlay.showBodyMenu(
        context,
        global,
        (body: body, name: body.name, ring: hit.ring, survey: null),
        () {
          if (mounted) _select(hit, true);
        },
      );
    } finally {
      _menuOpen = false;
    }
  }

  void _select(OrreryHit? hit, bool center, {SurfaceSpot? spot}) {
    if (hit == null) {
      BodyDetailsOverlay.close(context);
    } else if (center) {
      BodyDetailsOverlay.cancelPreview(context);
      _fit(
        hit.node,
        ownOrbit: hit.orbit,
        toggleZoom: !hit.orbit && hit.ring == null,
        belt: hit.ring?.isBelt == true ? hit.ring : null,
      );
    } else {
      BodyDetailsOverlay.preview(context, hit.node.body, hit.ring, spot: spot);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      final paddingChanged = _padding != widget.padding;
      _padding = widget.padding;
      if (_size.isEmpty) {
        _size = size;
        _fit(null, animate: false);
        if (widget.focusRequest case final request?) _focusRequest(request);
      } else if (_size != size || paddingChanged) {
        _size = size;
        _scheduleFit();
      }
      final anchor = _anchor;
      final km = anchor?.body.physicalRadiusKm;
      _camera.minimumDistance = km != null && km.isFinite && km > 0
          ? km * 1.25
          : null;
      final frame = anchor?.frame;
      final key = (anchor, _time);
      if (key != _positionKey) {
        _positions = frame?.positions(_time) ?? const {};
        if (anchor != null && anchor != frame) {
          final center = _positions[anchor]!;
          _positions.updateAll((_, p) => p - center);
        }
        _positionKey = key;
      }
      final positions = _positions;
      final selection = BodyDetailsOverlay.selectionOf(context);
      final scene = OrreryScene(
        _camera.view(size),
        widget.map.name,
        positions,
        _model.match(selection?.body),
        _pointer.value,
        renderer: widget.progress == 1 ? widget.renderer : null,
        pixelRatio: View.of(context).devicePixelRatio,
        time: _time,
        surfaceClock: _speed == 1 && TickerMode.valuesOf(context).enabled
            ? _surfaceClock
            : null,
        markers: widget.markers,
        facilities: widget.facilities,
        surfaceFacilities: widget.surfaceFacilities,
        flightRoute: widget.flightRoute,
        tradeLinks: widget.progress == 1 ? widget.tradeLinks : const [],
        flow: widget.tradeLinks.isEmpty ? null : _flow,
        surfaceHighlights: widget.surfaceHighlights,
        focused: _target,
        listHover: _model.match(
          BodyDetailsOverlay.hoverFromOthers(context, this),
        ),
        selectedRing: selection?.ring,
        showSurveyProgress: widget.showSurveyProgress,
        diagram: widget.diagram,
        diagramStations: widget.diagramStations,
        dimmedAreas: widget.dimmedAreas,
        progress: widget.progress,
        orbitOpacity: widget.orbitOpacity,
        flyingToBody: widget.focusRequest != null && widget.progress < 1,
      );
      _facilityInterval = scene.facilityTickMs;
      _scheduleSurface(math.min(scene.surfaceTickMs, _facilityInterval));
      final over = scene.hovered;
      syncBodyHover(
        widget.orrerySelected && over?.ring == null ? over?.node.body : null,
      );
      final partial = _model.bodies.any((n) => !positions.containsKey(n));
      final estimated = positions.keys.any(
        (n) => n != frame && n.orbit?.timed == false,
      );
      final local = frame?.parent != null || _model.roots.length > 1;
      final noOrbits =
          (frame == null || frame.span == 0) &&
          !scene.hasSurfaceMarkers &&
          scene.facilityMarkers.isEmpty;
      if (scene.tradeCurves.isNotEmpty &&
          !MediaQuery.disableAnimationsOf(context)) {
        if (!_flow.isAnimating) _flow.repeat();
      } else if (_flow.isAnimating) {
        _flow.stop();
      }
      final t = widget.progress;
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            ignoring: t < 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.diagramBuilder case final build? when t < 1)
                  Opacity(
                    opacity: 1 - t,
                    child: build(
                      scene.movingBodies.toSet(),
                      scene.movingStations,
                    ),
                  ),
                GalaxyNavigation(
                  camera: _camera,
                  rotateOnTouch: true,
                  overStar: scene.hovered != null,
                  onChanged: _cameraChanged,
                  onHome: () => _focusOn(null),
                  onHover: (point) {
                    _pointer.value = point;
                    final hit = point == null ? null : scene.pick(point);
                    hoverBody(hit?.ring == null ? hit?.node.body : null);
                    if (scene.hovered != hit) setState(() {});
                  },
                  onClear: () => _select(null, false),
                  onSelect: (point, center, _) {
                    if (_menuOpen || scene.overFacility(point)) return;
                    final hit = scene.pick(point);
                    _select(
                      hit,
                      center,
                      spot: center ? null : _spotAt(scene, hit, point),
                    );
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapUp: (e) =>
                        _bodyMenu(scene, e.globalPosition, e.localPosition),
                    onLongPressStart: (e) =>
                        _bodyMenu(scene, e.globalPosition, e.localPosition),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: scene,
                        child: _facilities(scene),
                      ),
                    ),
                  ),
                ),
                if (scene.coordinates(_pointer) case final coordinates?)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(painter: coordinates),
                      ),
                    ),
                  ),
                if (const bool.fromEnvironment('EDNA_ORRERY_FPS'))
                  const Positioned(
                    top: 12,
                    left: 12,
                    child: IgnorePointer(child: _FrameStats()),
                  ),
                if (partial || estimated)
                  Positioned(
                    top: widget.padding.top,
                    left: 12,
                    right: 12,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: t,
                        child: Text(
                          [
                            if (partial)
                              noOrbits
                                  ? tr('Scan bodies to reveal their orbits.')
                                  : tr('Orbit data incomplete'),
                            if (estimated)
                              tr(
                                'Dashed orbits use simulated starting positions.',
                              ),
                          ].join('\n'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SystemToolbar(
            padding: widget.controlsPadding,
            orrery: widget.orrerySelected,
            onModeChanged: widget.onModeChanged,
            onFit: () => _focusOn(null),
            extraTools: widget.extraTools,
            colonyTools: widget.colonyTools,
            progress: t,
            clock: _clockControls(local),
            orbitTools: [
              IconButton(
                icon: const Icon(Icons.layers_outlined),
                tooltip: tr('View from above'),
                onPressed: () => _camera.lookDown(
                  animate: !MediaQuery.disableAnimationsOf(context),
                ),
              ),
              _bodyPicker(size.height),
            ],
          ),
        ],
      );
    },
  );

  // Keep the markers inside the navigation surface so the wheel and drag
  // gestures work over an icon too. The marker itself handles taps.
  Widget? _facilities(OrreryScene scene) {
    if (!scene.hasSurfaceMarkers && scene.facilityMarkers.isEmpty) return null;
    Widget markers() => Stack(
      children: [
        for (final slot in scene.facilityMarkers) _marker(scene, slot),
      ],
    );
    // Close-ups can repaint the rotating surface faster than orbital motion.
    final clock = scene.surfaceClock;
    if (!scene.hasSurfaceMarkers || clock == null) return markers();
    return ListenableBuilder(listenable: clock, builder: (_, _) => markers());
  }

  Widget _marker(OrreryScene scene, OrreryFacility slot) {
    final (:marker, :rect, :opacity, :tilt, :clip, normal: _, position: _) =
        slot;
    return Positioned.fromRect(
      key: marker.pin == null
          ? ValueKey(('orrery', marker.marketId))
          : ValueKey(('surface', marker.pin!.spot)),
      rect: rect,
      child: scene.renderer != null
          ? _PickTarget(
              (p) => scene.hitsFacility(slot, p + rect.topLeft),
              slot.normal == null ? marker.inOrbit(rect.width) : marker,
            )
          : Opacity(
              opacity: opacity,
              child: tilt != null
                  ? Transform(
                      transform: tilt,
                      alignment: Alignment.center,
                      transformHitTests: false,
                      child: marker,
                    )
                  : clip == null
                  ? marker.inOrbit(rect.width)
                  : ClipPath(
                      clipper: _StationClip(clip),
                      child: marker.inOrbit(rect.width),
                    ),
            ),
    );
  }

  Widget _bodyPicker(double height) {
    const rowHeight = 38.0;
    const padding = EdgeInsets.symmetric(vertical: 8);
    final above =
        height - widget.controlsPadding.bottom - SystemToolbar.clearance - 8;
    final menuHeight = math.min(
      rowHeight * _model.bodies.length + padding.vertical,
      math.max(rowHeight + padding.vertical, above),
    );
    return MenuAnchor(
      animated: !MediaQuery.disableAnimationsOf(context),
      consumeOutsideTap: true,
      crossAxisUnconstrained: false,
      alignmentOffset: Offset(0, -menuHeight),
      style: MenuStyle(
        alignment: Alignment.topLeft,
        backgroundColor: WidgetStatePropertyAll(
          PopupMenuTheme.of(context).color,
        ),
        maximumSize: WidgetStatePropertyAll(Size(double.infinity, menuHeight)),
        padding: const WidgetStatePropertyAll(padding),
      ),
      builder: (context, controller, _) => IconButton(
        tooltip: tr('Focus on a body'),
        icon: const Icon(Icons.travel_explore),
        onPressed: _model.bodies.isEmpty
            ? null
            : controller.isOpen
            ? controller.close
            : controller.open,
      ),
      menuChildren: _bodyItems ??= [
        for (final node in _model.bodies)
          Opacity(
            opacity: widget.showSurveyProgress && node.body.edsmOnly
                ? edsmPreviewOpacity
                : 1,
            child: SizedBox(
              height: rowHeight,
              child: MenuItemButton(
                onPressed: () {
                  if (_model.match(node.body) case final target?) {
                    _focusOn(target);
                  }
                },
                leadingIcon: SizedBox.square(
                  dimension: 27,
                  child: FittedBox(
                    child: BodyGlyph(
                      body: node.body,
                      kind: node.body.kind,
                      subType: node.body.subType,
                      rings: node.body.rings,
                      size: 27,
                    ),
                  ),
                ),
                child: Text(
                  node.body.name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _clockControls(bool local) {
    final speeds = {
      1: tr('Real time'),
      3600: tr('1 hour per second'),
      86400: tr('1 day per second'),
      2592000: tr('30 days per second'),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final fullTime = width >= 225;
        return FittedBox(
          alignment: Alignment.centerLeft,
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopupMenuButton<int>(
                tooltip: tr('Time scale'),
                initialValue: _speed,
                onSelected: _setSpeed,
                itemBuilder: (context) => [
                  for (final entry in speeds.entries)
                    PopupMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _speed == 1 ? Icons.schedule : Icons.fast_forward,
                        color: EdnaTheme.orange,
                        size: 21,
                      ),
                      if (width >= 330) ...[
                        const SizedBox(width: 6),
                        Text(
                          speeds[_speed]!,
                          style: TextStyle(color: EdnaTheme.orange),
                        ),
                      ],
                      if (width >= 60)
                        const Icon(Icons.arrow_drop_down, size: 18),
                    ],
                  ),
                ),
              ),
              if (_speed != 1)
                IconButton(
                  tooltip: tr('Return to real time'),
                  onPressed: () => _setSpeed(1),
                  icon: const Icon(Icons.restore, size: 19),
                ),
              if (width >= 135 || (_speed == 1 && width >= 90))
                Text(
                  fullTime
                      ? formatDateTime(_time, seconds: true)
                      : formatClock(_time, seconds: true),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              if (width >= 520 && local)
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(
                    tr('Local view'),
                    style: TextStyle(color: EdnaTheme.warn),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StationClip extends CustomClipper<Path> {
  const _StationClip(this.path);
  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_StationClip oldClipper) => path != oldClipper.path;
}

/// The scene paints this billboard. Keep Flutter's semantics, pointer
/// handling and navigation gestures without painting the widget twice.
class _PickTarget extends SingleChildRenderObjectWidget {
  const _PickTarget(this.hit, Widget child) : super(child: child);
  final bool Function(Offset) hit;
  @override
  _PickBox createRenderObject(BuildContext context) => _PickBox(hit);
  @override
  void updateRenderObject(BuildContext context, _PickBox renderObject) =>
      renderObject.hit = hit;
}

class _PickBox extends RenderProxyBox {
  _PickBox(this.hit);
  bool Function(Offset) hit;
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) &&
      hit(position) &&
      super.hitTest(result, position: position);
  @override
  void paint(PaintingContext context, Offset offset) {}
}

// Include frames that update only the cursor layer. No continuous ticker.
class _FrameStats extends StatefulWidget {
  const _FrameStats();

  @override
  State<_FrameStats> createState() => _FrameStatsState();
}

class _FrameStatsState extends State<_FrameStats> {
  int? _start;
  int _frames = 0, _build = 0, _raster = 0;
  String _stats = '';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_sample);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_sample);
    super.dispose();
  }

  void _sample(List<FrameTiming> timings) {
    for (final timing in timings) {
      final now = timing.timestampInMicroseconds(FramePhase.vsyncStart);
      final elapsed = now - (_start ??= now);
      _build = math.max(_build, timing.buildDuration.inMicroseconds);
      _raster = math.max(_raster, timing.rasterDuration.inMicroseconds);
      if (elapsed >= 1000000) {
        final fps = (_frames * 1000000 / elapsed).round();
        final stats =
            '$fps FPS  ·  max UI ${(_build / 1000).toStringAsFixed(1)} ms  ·  max raster ${(_raster / 1000).toStringAsFixed(1)} ms';
        if (_stats != stats) setState(() => _stats = stats);
        _start = now;
        _frames = _build = _raster = 0;
      }
      _frames++;
    }
  }

  @override
  Widget build(BuildContext context) => Text(
    _stats,
    style: const TextStyle(color: Colors.white, backgroundColor: Colors.black),
  );
}
