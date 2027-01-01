import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show lerpDouble;

import 'package:edna/app_settings.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/render/map_gpu.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_disc.dart';
import 'package:edna/system_map/orrery_light.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_path.dart';
import 'package:edna/system_map/orrery_rings.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

part 'orrery_coordinates.dart';
part 'orrery_renderer.dart';
part 'orrery_trade.dart';

typedef OrreryHit = ({OrreryNode node, bool orbit, BodyRing? ring});
typedef _Symbol = ({
  OrreryNode node,
  OrreryDisc disc,
  double depth,
  OrreryLight? light,
  OrreryRings? rings,
});
typedef _SpinAxis = ({OrbitPoint center, OrbitPoint pole, Color color});
typedef _Caption = ({
  OrreryNode node,
  Offset start,
  double depth,
  OrreryDisc? disc,
});
typedef OrreryFacility = ({
  FacilityMarker marker,
  Rect rect,
  double opacity,
  Matrix4? tilt,
  OrbitPoint? position,
  OrbitPoint? normal,
  Path? clip,
});

/// Measurements in the diagram's viewport after panning and zooming.
typedef DiagramBody = ({
  Offset center,
  double radius,
  Size brackets,
  double scale,
  Offset labelOffset,
  String label,
  TextStyle labelStyle,
  bool dimmed,
});

const systemMapBackground = Color(0xFF05090D);
const edsmPreviewOpacity = .5;
const _previewColors = ColorFilter.matrix(<double>[
  1, 0, 0, 0, 0, // Red
  0, 1, 0, 0, 0, // Green
  0, 0, 1, 0, 0, // Blue
  0, 0, 0, edsmPreviewOpacity, 0, // Alpha
]);

ColorFilter? bodyColorFilter({required bool preview, required bool dimmed}) =>
    preview
    ? _previewColors
    : dimmed
    ? _dimBodyColors
    : null;

const _dimBodyColors = ColorFilter.matrix(<double>[
  0.6, 0, 0, 0, 0, // Red
  0, 0.6, 0, 0, 0, // Green
  0, 0, 0.6, 0, 0, // Blue
  0, 0, 0, 1, 0, // Preserve alpha
]);

/// Fade only the foreground layer beneath the map panels. The grid
/// has already been painted outside this layer, so its contrast is unchanged.
class BodyOverlayMask extends CustomPainter {
  const BodyOverlayMask(this.areas);

  final List<Rect> areas;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..blendMode = BlendMode.dstOut
      ..color = const Color(0xCF000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final area in areas) {
      canvas.drawRect(area.inflate(2), paint);
    }
  }

  @override
  bool shouldRepaint(BodyOverlayMask oldDelegate) =>
      !listEquals(areas, oldDelegate.areas);
}

/// One perspective projection shared by drawing and pointer picking.
final class OrreryScene extends CustomPainter {
  OrreryScene(
    this.view,
    this.system,
    this.positions,
    this.selected,
    Offset? pointer, {
    this.renderer,
    this.pixelRatio = 1,
    this.time,
    this.surfaceClock,
    this.markers = const BodyMarkers(),
    this.facilities = const {},
    Map<int, List<FacilityMarker>> surfaceFacilities = const {},
    this.flightRoute = const [],
    this.tradeLinks = const [],
    this.flow,
    this.surfaceHighlights = const {},
    this.focused,
    this.listHover,
    this.selectedRing,
    this.showSurveyProgress = false,
    this.diagram = const {},
    this.diagramStations = const {},
    this.dimmedAreas = const [],
    this.progress = 1,
    this.orbitOpacity = 1,
    this.flyingToBody = false,
  }) : super(
         repaint: Listenable.merge([
           bodyProgram,
           jetProgram,
           atmosphereProgram,
           terminatorProgram,
           surfaceClock,
           flow,
         ]),
       ) {
    final viewport = Offset.zero & view.size;
    final minimum = <OrreryNode, double>{};
    final stars = OrreryLight.stars(positions);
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
          node != selected &&
          node != focused &&
          node != listHover &&
          !surfaceHighlights.containsKey(node.body.id) &&
          !markers.marks(node.body);
      for (final child in node.children) {
        final orbit = child.orbit;
        if (orbit == null) continue;
        if (orbitOpacity > 0) _orbits.add(child);
        if (!orbit.canPosition && child.visible) {
          _pathLabel(child, position, orbit);
        }
      }
      if (node.isBarycentre && unresolved) minimum[node] = limit;
      if (node.visible) {
        if (node.pulsar case final jet?) {
          final reach = jet.extentKm;
          // A cone can cross the viewport when its star is off screen.
          final center = view.project(
            position,
            clipViewport: false,
            clipDepth: false,
          );
          final bound = depth > reach
              ? reach *
                    (_focalPixels + (center! - view.center).distance) /
                    (depth - reach)
              : double.infinity;
          if ((flyingToBody && progress < 1) ||
              (depth > -reach &&
                  (depth <= reach ||
                      viewport.inflate(bound).contains(center!)))) {
            final px =
                jet.lengthKm * _focalPixels / math.max(depth, jet.lengthKm);
            if (px > 1 || progress < 1) {
              _jets.add((
                node: node,
                jet: jet,
                position: position,
                pixels: px,
                length: jet.lengthKm,
              ));
              if (surfaceClock != null) {
                surfaceTickMs = math.min(surfaceTickMs, jet.intervalMs(px));
              }
            }
          }
        }
        OrreryLight? illumination() =>
            OrreryLight.at(node.body, position, stars, view, progress);
        final disc = OrreryDisc.project(view, position, node.body);
        if (disc == null) {
          // Looking out from a gap between rings, the planet may be behind us.
          if (node.outerRingRadiusKm > 0 && node.outerRingRadiusKm > -depth) {
            _ringsOnly.add(
              OrreryRings(
                node,
                view,
                position,
                null,
                progress,
                null,
                light: illumination(),
                canvasShadows: renderer == null,
              ),
            );
          }
          continue;
        }
        if (disc.enlarged) {
          minimum[node] = disc.radius * depth / _focalPixels;
          if (unresolved) {
            if (progress == 1) continue;
            // A moon that ends up inside its parent's minimum symbol
            // still travels with the other bodies before disappearing.
            _unresolved.add(node);
          }
        }
        final origin = diagram[node.body];
        final symbol = origin == null || progress == 1
            ? disc
            : disc.fromDiagram(origin.center, origin.radius, progress);
        // A camera flight can move the destination off screen while the
        // symbol is still crossing the diagram.
        final bounds = flyingToBody ? symbol : disc;
        final dwarf = node.jets is WhiteDwarfJets;
        final extent = node.body.isBlackHole
            ? accretionExtent
            : dwarf
            ? WhiteDwarfJets.radii
            : 1.0;
        final margin =
            math.max(BodyGlyph.maxRingScale, extent) * bounds.outerRadius;
        if (!viewport.inflate(margin).contains(bounds.center)) {
          // A wide ring can cross the viewport long after its planet leaves.
          final outer = node.outerRingRadiusKm;
          if (outer == 0) continue;
          if (depth > outer) {
            final offset = (bounds.center - view.center).distance;
            final reach = outer * (_focalPixels + offset) / (depth - outer);
            if (!viewport.inflate(reach).contains(bounds.center)) continue;
          }
        }
        if (surfaceClock != null &&
            node.pulsar == null &&
            viewport
                .inflate(symbol.outerRadius * extent)
                .contains(symbol.center)) {
          surfaceTickMs = math.min(
            surfaceTickMs,
            surfaceIntervalMs(node.body, symbol.outerRadius),
          );
        }
        if (node.jets case final WhiteDwarfJets jet) {
          final radius = disc.enlarged
              ? disc.radius * depth / _focalPixels
              : node.body.physicalRadiusKm!;
          _jets.add((
            node: node,
            jet: jet,
            position: position,
            pixels: disc.radius * WhiteDwarfJets.radii,
            length: radius * WhiteDwarfJets.radii,
          ));
        }
        final light = illumination();
        _symbols.add((
          node: node,
          disc: symbol,
          depth: depth,
          light: light,
          rings: node.outerRingRadiusKm > 0 && !unresolved
              ? OrreryRings(
                  node,
                  view,
                  position,
                  disc,
                  progress,
                  origin?.center,
                  light: light,
                  canvasShadows: renderer == null,
                )
              : null,
        ));
      }
    }
    _symbols.sort((a, b) => b.depth.compareTo(a.depth));
    if ((facilities.isNotEmpty || surfaceFacilities.isNotEmpty) &&
        (orbitOpacity > 0 || diagramStations.isNotEmpty)) {
      for (final host in _symbols.reversed) {
        if (host.disc.enlarged && diagramStations.isEmpty) continue;
        final body = host.node.body;
        final orbital = facilities[body.id];
        if (orbital != null && orbital.isNotEmpty) {
          _placeFacilities(host, orbital);
        }
        final ground = surfaceFacilities[body.id];
        if (orbitOpacity > 0 &&
            ground != null &&
            ground.isNotEmpty &&
            body.kind == BodyKind.planet &&
            host.disc.radius > _surfaceThreshold) {
          _surfaceHosts[host] = ground;
        }
      }
    }
    hovered = pointer == null ? null : pick(pointer);
  }

  final OrreryRenderer? renderer;
  final double pixelRatio;
  final ViewProjection view;
  final DateTime? time;
  final ValueNotifier<DateTime>? surfaceClock;
  int surfaceTickMs = 1000;
  int facilityTickMs = 1000;
  // Freeze marker and trade endpoint positions together for each scene.
  late final DateTime? facilityTime = surfaceClock?.value ?? time;
  final BodyMarkers markers;
  final Map<int, List<FacilityMarker>> facilities;
  final List<SystemBody> flightRoute;
  final List<EconomyConnection> tradeLinks;
  final Animation<double>? flow;
  late final tradeCurves = _tradeCurves(this);
  final Map<int, Color> surfaceHighlights;
  double get _focalPixels => view.size.height * view.focalLength / 2;
  final String system;
  final bool showSurveyProgress;
  bool _preview(SystemBody body) => showSurveyProgress && body.edsmOnly;
  ColorFilter? _filter(SystemBody body) => bodyColorFilter(
    preview: _preview(body),
    dimmed: diagram[body]?.dimmed == true,
  );

  final Map<SystemBody, DiagramBody> diagram;
  final Map<int, Rect> diagramStations;
  final movingStations = <int>{};
  final List<Rect> dimmedAreas;
  final double progress;
  final double orbitOpacity;
  final bool flyingToBody;

  // During a flight the diagram copy must stay hidden even after its symbol
  // leaves the viewport. On the way back, off-screen bodies just fade in.
  Iterable<SystemBody> get movingBodies => flyingToBody
      ? positions.keys.where((node) => node.visible).map((node) => node.body)
      : _symbols.map((s) => s.node.body);
  final Map<OrreryNode, OrbitPoint> positions;

  /// A camera target can be too close to its parent to resolve at first.
  final OrreryNode? focused;
  final OrreryNode? listHover;
  final OrreryNode? selected;
  final BodyRing? selectedRing;
  late final OrreryHit? hovered;
  final _symbols = <_Symbol>[];
  final _jets =
      <
        ({
          OrreryNode node,
          StellarJets jet,
          OrbitPoint position,
          double pixels,
          double length,
        })
      >[];
  final _ringsOnly = <OrreryRings>[];
  final _unresolved = <OrreryNode>{};
  final _orbits = <OrreryNode>[];
  // GPU tracks only need the projected canvas path for picking.
  OrreryPath _path(OrreryNode node) =>
      _paths[node] ??= OrreryPath(view, positions[node.parent]!, node.orbit!);
  final _paths = <OrreryNode, OrreryPath>{};
  final _pathLabels = <OrreryNode, Rect>{};
  final _captions = <_Caption>[];
  final _tracks = <OrreryNode, ({double radius, double opacity})>{};
  final _facilityTracks = <OrreryNode, ({Path path, double opacity})>{};
  final _orbitalMarkers = <OrreryFacility>[];
  // Wait until at least four settlement symbols fit across the disc.
  static const _surfaceThreshold = 48.0;
  final _surfaceHosts = <_Symbol, List<FacilityMarker>>{};
  bool get hasSurfaceMarkers => _surfaceHosts.isNotEmpty;

  static double _clearance(OrreryDisc disc) =>
      disc.enlarged ? 0.0 : disc.radius * (facilityOrbitFactor - 1);

  Iterable<OrreryFacility> get facilityMarkers sync* {
    yield* _orbitalMarkers;
    yield* _surfaceMarkers();
  }

  Iterable<OrreryFacility> _surfaceMarkers() sync* {
    for (final entry in _surfaceHosts.entries) {
      final host = entry.key;
      final disc = host.disc;
      final pose = _surfaceView(host.node, disc);
      final turn = _rotation(host.node);
      final zoom = ((disc.radius - _surfaceThreshold) / 32).clamp(0.0, 1.0);
      const rad = math.pi / 180;
      for (final marker in entry.value) {
        if (renderer != null) {
          final axes = host.node.equator;
          final latitude = marker.latitude * rad;
          final longitude = marker.longitude * rad + turn;
          final normal = axes.surfaceNormal(latitude, longitude);
          final position = positions[host.node]! + normal * _radius(host);
          final eye = view.frustum.eye - position;
          final facing = normal.dot(eye) / math.sqrt(eye.dot(eye));
          final point = _screen(position);
          if (point == null || !view.size.contains(point) || facing <= .12) {
            continue;
          }
          final side =
              marker.surfaceExtent * (disc.radius / 200).clamp(1.0, 3.5);
          final fade = ((facing - .12) / .18).clamp(0.0, 1.0);
          yield (
            marker: marker,
            rect: Rect.fromCenter(center: point, width: side, height: side),
            opacity: orbitOpacity * zoom * fade,
            tilt: null,
            position: position,
            normal: normal,
            clip: null,
          );
          continue;
        }
        final spot = disc.surfacePoint(
          pose,
          marker.latitude * rad,
          marker.longitude * rad + turn,
        );
        if (spot == null || spot.facing <= .12) continue;
        final point = spot.point;
        if (!view.size.contains(point) ||
            _obscured(host.node, point, host.depth)) {
          continue;
        }
        final side = marker.surfaceExtent * (disc.radius / 200).clamp(1.0, 3.5);
        // A symbol lying on the ground foreshortens towards the limb.
        final angle = (point - disc.center).direction;
        final tilt = Matrix4.identity()
          ..rotateZ(angle)
          ..scaleByDouble(spot.facing, 1, 1, 1)
          ..rotateZ(-angle);
        final fade = ((spot.facing - .12) / .18).clamp(0.0, 1.0);
        final dim = dimmedAreas.any((area) => area.contains(point));
        yield (
          marker: marker,
          rect: Rect.fromCenter(center: point, width: side, height: side),
          opacity: orbitOpacity * zoom * fade * (dim ? .2 : 1),
          tilt: tilt,
          position: null,
          normal: null,
          clip: null,
        );
      }
    }
  }

  bool _obscured(OrreryNode node, Offset point, double depth) => _symbols.any(
    (s) =>
        s.node != node &&
        s.depth < depth &&
        s.disc.distanceTo(point) <= s.disc.radius,
  );

  OrreryFacility? _facilityAt(Offset point) {
    for (final slot in facilityMarkers) {
      if (slot.rect.contains(point) && hitsFacility(slot, point)) return slot;
    }
    return null;
  }

  bool overFacility(Offset point) => _facilityAt(point) != null;

  /// Pick along the pointer ray up to the billboard plane. Reading the
  /// GPU depth buffer back for pointer moves would stall rendering.
  bool hitsFacility(OrreryFacility slot, Offset point) {
    if (renderer == null) {
      return slot.clip?.contains(point - slot.rect.topLeft) ?? true;
    }
    final position = slot.position;
    if (position == null) return true;
    return visibleTo(
      point,
      view.depth(position),
      host: slot.normal == null ? null : slot.marker.parentId,
    );
  }

  OrbitPoint _ray(Offset point) {
    final m = view.matrix;
    final x =
        (point.dx - view.center.dx) /
        _focalPixels *
        view.size.aspectRatio /
        view.focalLength;
    final y = (view.center.dy - point.dy) / _focalPixels / view.focalLength;
    return (
      x: m[3] + m[0] * x + m[1] * y,
      y: m[7] + m[5] * y,
      z: m[11] + m[8] * x + m[9] * y,
    );
  }

  /// Whether the ray from the eye to a marker reaches its plane before
  /// intersecting a sphere. Ground decals are tangent to their own host.
  bool visibleTo(Offset point, double depth, {int? host}) {
    if (depth <= 0) return false;
    final ray = _ray(point);
    for (final symbol in _symbols) {
      if (host != null && symbol.node.body.id == host) continue;
      final center = positions[symbol.node]! - view.frustum.eye;
      final t = (center.dot(ray) / ray.dot(ray)).clamp(0.0, depth);
      final delta = center - ray * t;
      final r = _radius(symbol);
      if (delta.dot(delta) < r * r) return false;
    }
    return true;
  }

  double _radius(_Symbol symbol) => symbol.disc.enlarged
      ? symbol.disc.radius * symbol.depth / _focalPixels
      : symbol.node.body.physicalRadiusKm!;

  // Stations have a parent, but no measured orbit. Use a single schematic
  // equatorial track, independent of the system fit and the planet's moons.
  static const facilityOrbitFactor = 1.7;

  // One extra lap relative to the ground, in the direction of rotation.
  static const _lap = Duration(minutes: 90);

  static double facilityPhase(SystemBody body, DateTime? time) {
    final days = body.rotationPeriodDays;
    final spin = rotationAngle(days, time);
    if (time == null || body.kind != BodyKind.planet) return spin;
    final fraction =
        (time.microsecondsSinceEpoch % _lap.inMicroseconds) /
        _lap.inMicroseconds;
    return spin + ((days ?? 0) < 0 ? -1 : 1) * 2 * math.pi * fraction;
  }

  static OrbitPoint orbitalDirection(
    OrbitAxes axes,
    double phase,
    int index,
    int count,
  ) {
    final angle = phase + 2 * math.pi * index / count;
    return axes.p * math.cos(angle) + axes.q * math.sin(angle);
  }

  void _placeFacilities(_Symbol host, List<FacilityMarker> markers) {
    const factor = facilityOrbitFactor;
    final node = host.node;
    final center = positions[node]!;
    // The host disc is itself in motion. Project the final orbit once so
    // both the icon and the body follow exactly the same easing curve.
    final disc = progress == 1
        ? host.disc
        : OrreryDisc.project(view, center, node.body)!;
    final clearance = _clearance(disc);
    final resolved = clearance > FacilityMarker.iconSize;
    if (!resolved && diagramStations.isEmpty) return;
    // Scale the glyph with orbital altitude, keeping room for its brackets.
    final size = !resolved
        ? 0.0
        : clearance * .33 * FacilityMarker.extent / FacilityMarker.iconSize;
    // Keep the visibility threshold independent of the changing icon size.
    final visibility =
        ((clearance - FacilityMarker.iconSize) / (FacilityMarker.extent / 2))
            .clamp(0.0, 1.0);
    final opacity = visibility * orbitOpacity;
    final radius = node.body.physicalRadiusKm;
    if (radius == null || !radius.isFinite || radius <= 0) return;
    final orbit = radius * factor;
    final axes = node.equator;
    if (renderer != null) {
      _tracks[node] = (radius: orbit, opacity: opacity);
    } else if (opacity > 0) {
      final eye = (view.frustum.eye - center) * (1 / radius);

      // At the horizon the sight line from the eye to a station is tangent
      // to the unit sphere. Only the track has zero width at the limb.
      final horizon =
          1 - math.sqrt(math.max(0, eye.dot(eye) - 1) * (factor * factor - 1));
      final (:x, :y, :length) = axes.facing(eye);
      final reach = length * factor;
      if (horizon >= reach) return;
      final track = OrreryPath.ellipse(
        view,
        center,
        x * orbit,
        y * orbit,
        start: horizon <= -reach ? null : math.asin(horizon / reach),
      );
      _facilityTracks[node] = (path: track.path, opacity: opacity);
    }
    final ordered = FacilityMarker.orbitOrder(markers, node.body.id);
    final phase = facilityPhase(node.body, facilityTime);
    if (surfaceClock != null &&
        opacity > 0 &&
        node.body.kind == BodyKind.planet) {
      // Limit orbital motion to a quarter pixel per update in close-ups.
      final days = node.body.rotationPeriodDays;
      final spin = days != null && days.isFinite && days != 0
          ? 1 / (days.abs() * Duration.millisecondsPerDay)
          : 0.0;
      final speed =
          2 *
          math.pi *
          disc.outerRadius *
          factor *
          (spin + 1 / _lap.inMilliseconds);
      facilityTickMs = math.min(
        facilityTickMs,
        (.25 / speed).clamp(16, 1000).floor(),
      );
    }
    markersLoop:
    for (final (i, marker) in ordered.indexed) {
      final direction = orbitalDirection(axes, phase, i, ordered.length);
      final position = center + direction * orbit;
      final start = diagramStations[marker.marketId];
      if (start == null && opacity == 0) continue;
      final target = resolved ? _screen(position) : disc.center;
      if (target == null || !target.isFinite) continue;
      if (start != null) movingStations.add(marker.marketId);
      final end = Rect.fromCenter(center: target, width: size, height: size);
      final rect = start == null ? end : Rect.lerp(start, end, progress)!;
      final point = rect.center;
      final side = rect.width;
      final alpha = start == null
          ? opacity
          : lerpDouble(1, visibility, progress)!;
      if (!rect.overlaps(Offset.zero & view.size)) continue;
      Path? clip;
      if (renderer == null) {
        final eye = (view.frustum.eye - center) * (1 / radius);
        // On the unit sphere the tangent points satisfy eye · point = 1.
        // A sprite behind that plane can straddle the limb on either side
        // of the instant when its centre disappears.
        final behindLimb = eye.dot(direction) * factor < 1;
        final depth = view.depth(position);
        for (final other in _symbols) {
          if (other.node == node ? !behindLimb : other.depth >= depth) continue;
          final limb = other.disc;
          if (limb.distanceTo(point) > limb.radius + side * math.sqrt1_2) {
            continue;
          }
          clip = Path.combine(
            PathOperation.difference,
            clip ?? (Path()..addRect(Offset.zero & rect.size)),
            limb.silhouette(rect.topLeft),
          );
          if (clip.getBounds().isEmpty) continue markersLoop;
        }
        if (diagramStations.isEmpty &&
            _orbitalMarkers.any((slot) => slot.rect.overlaps(rect))) {
          continue;
        }
      }
      final dim = dimmedAreas.any((area) => area.contains(point));
      _orbitalMarkers.add((
        marker: marker,
        rect: rect,
        opacity: renderer == null && dim ? alpha * .2 : alpha,
        tilt: null,
        position: position,
        normal: null,
        clip: clip,
      ));
    }
  }

  void _paintFacilityTarget(Canvas canvas, Size size, int id) {
    // GPU orbital pins are billboards. Ground markers already fade at the limb.
    final slots = renderer == null ? facilityMarkers : _surfaceMarkers();
    for (final slot in slots) {
      if (slot.marker.pin != null ||
          slot.marker.marketId != id ||
          slot.opacity <= 0) {
        continue;
      }
      final center = slot.rect.center;
      if (renderer != null && !hitsFacility(slot, center)) return;
      canvas.save();
      if (slot.tilt == null && slot.normal == null) {
        final depth = view.depth(slot.position!);
        for (final s in _symbols) {
          if (s.depth >= depth ||
              s.disc.distanceTo(center) > s.disc.radius + 72) {
            continue;
          }
          canvas.clipPath(
            Path()
              ..fillType = PathFillType.evenOdd
              ..addRect(Offset.zero & size)
              ..addPath(s.disc.silhouette(Offset.zero), Offset.zero),
          );
        }
      }
      BodyMarkerPainter.drawTarget(canvas, center, opacity: slot.opacity);
      canvas.restore();
      return;
    }
  }

  bool _selectedBody(OrreryNode node) =>
      selected == node && selectedRing == null;
  bool _active(OrreryNode node) =>
      _selectedBody(node) ||
      listHover == node ||
      hovered?.node == node && hovered?.ring == null;

  BodyRing? _highlighted(OrreryNode node) =>
      selected == node ? selectedRing : null;

  BodyRing? _hoveredRing(OrreryNode node) =>
      hovered?.node == node ? hovered?.ring : null;

  OrreryHit? pick(Offset pointer) {
    if (overFacility(pointer)) return null;
    OrreryHit? result, belt;
    var nearest = double.infinity;
    // Reverse the paint order. A foreground arc can cross its own
    // planet, while a ring behind the planet must never intercept it.
    for (final s in _symbols.reversed) {
      final local = s.disc.localPoint(pointer);
      final d = local.distance;
      final inside = d <= s.disc.radius;
      final body = s.node.body;
      final measured = s.rings;
      var ring = measured?.pick(pointer, front: inside);
      if ((measured?.opacity ?? 0) < .5 && body.rings.isNotEmpty) {
        ring ??= BodyGlyph.pickRing(
          local,
          body,
          s.disc.radius / BodyGlyph.discRadius(body.kind, 1),
        );
      }
      // The wireframe can span most of the view. Keep the bodies visible
      // through it clickable, even if they are farther away than the star.
      if (!inside && ring?.isBelt == true) {
        belt ??= (node: s.node, orbit: false, ring: ring);
        continue;
      }
      if (ring != null || inside) {
        return (node: s.node, orbit: false, ring: ring);
      }
      if (d < nearest && d < math.max(10, s.disc.radius + 4)) {
        nearest = d;
        result = (node: s.node, orbit: false, ring: null);
      }
    }
    if (belt != null) return belt;
    for (final rings in _ringsOnly.reversed) {
      final ring = rings.pick(pointer, front: false);
      if (ring != null) return (node: rings.node, orbit: false, ring: ring);
    }
    if (result != null) return result;
    for (final entry in _pathLabels.entries) {
      if (entry.value.contains(pointer)) {
        return (node: entry.key, orbit: true, ring: null);
      }
    }
    for (final node in _orbits) {
      final distance = _path(node).distanceTo(pointer, 5);
      if (distance < nearest) {
        nearest = distance;
        result = (node: node, orbit: true, ring: null);
      }
    }
    return result;
  }

  // The transition and the canvas fallback project each pole separately.
  void _paintJets(Canvas canvas) {
    final now = surfaceClock?.value ?? DateTime.now();
    for (final (:node, :jet, :position, pixels: _, :length) in _jets) {
      final body = node.body;
      final origin = diagram[body];
      final seed = bodySurface(body.kind, body.subType, body).seed;
      final angle = jet.phase(now);
      final opacity = _preview(body)
          ? edsmPreviewOpacity
          : (origin?.dimmed == true ? .6 : 1.0);
      for (final sign in [-1.0, 1.0]) {
        final tip = position + node.equator.normal * (sign * length);
        final projected = view.projectSegment(position, tip);
        if (projected == null) continue;
        var (from, to) = projected;
        var width =
            length *
            jet.spread *
            _focalPixels /
            math.max(view.depth(tip), view.distance * .0007);
        if (origin != null && progress < 1) {
          final length = origin.radius * jet.diagramReach;
          from = Offset.lerp(origin.center, from, progress)!;
          to = Offset.lerp(
            origin.center +
                Offset.fromDirection(StellarJets.diagramAngle, length * sign),
            to,
            progress,
          )!;
          width = lerpDouble(length * jet.spread, width, progress)!;
        }
        BodyGlyph.paintJet(canvas, from, to, width, jet, angle, seed, opacity);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _grid(canvas);
    if (dimmedAreas.isNotEmpty) canvas.saveLayer(Offset.zero & size, Paint());
    for (final active in [false, true]) {
      for (final node in _orbits) {
        if (!_meshOrbit(node) && _active(node) == active) {
          _drawPath(canvas, node, _path(node).path);
        }
      }
    }
    if (flightRoute.length > 1 && orbitOpacity > 0) _drawRoute(canvas);
    if (renderer == null) {
      if (_jets.isNotEmpty) _paintJets(canvas);
      for (final rings in _ringsOnly) {
        final body = rings.node.body;
        rings.paint(
          canvas,
          front: false,
          filter: _filter(body),
          highlighted: _highlighted(rings.node),
          hovered: _hoveredRing(rings.node),
        );
      }
    }
    for (final s in _symbols) {
      final axis = renderer == null ? _axis(s) : null;
      if (axis != null) _drawAxis(canvas, axis, front: false);
      _drawBody(canvas, s);
      if (axis != null) _drawAxis(canvas, axis, front: true);
      if (_facilityTracks[s.node] case final track?) {
        canvas.drawPath(
          track.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = orbitWidth
            ..color = const Color(
              0xFF8AC9E1,
            ).withValues(alpha: .55 * track.opacity),
        );
      }
    }
    if (renderer case final gpuScene?) {
      gpuScene.render(canvas, this, pixelRatio);
      for (final symbol in _symbols) {
        _brackets(canvas, symbol);
      }
    }
    if (renderer == null) _paintTradeCurves(canvas, this);
    _labels(canvas, size);
    if (!markers.isEmpty) {
      final id = markers.facilityId;
      BodyMarkerPainter(markers, {
        for (final s in _symbols)
          if (s.node.body == markers.current ||
              (id == null && s.node.body == markers.destination))
            s.node.body: s.disc.center,
      }).paint(canvas, size);
      if (id != null) _paintFacilityTarget(canvas, size, id);
    }
    if (dimmedAreas.isNotEmpty) {
      BodyOverlayMask(dimmedAreas).paint(canvas, size);
      canvas.restore();
    }
    canvas.restore();
  }

  // Use the current projection, including the simulation clock and any
  // moving camera anchor. Never join stops across missing positions.
  void _drawRoute(Canvas canvas) {
    final points = {for (final e in positions.entries) e.key.body: e.value};
    final pen = Paint()
      ..color = const Color(0xFFFFB61F).withValues(alpha: .92 * orbitOpacity)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    for (var i = 1; i < flightRoute.length; i++) {
      final a = points[flightRoute[i - 1]], b = points[flightRoute[i]];
      if (a == null || b == null) continue;
      final segment = view.projectSegment(a, b);
      if (segment == null) continue;
      final (from, to) = segment;
      canvas.drawLine(from, to, pen);
      final delta = to - from;
      if (delta.distance < 30) continue;
      final direction = delta / delta.distance;
      final side = Offset(-direction.dy, direction.dx) * 4;
      final middle = (from + to) / 2;
      final tip = middle + direction * 4;
      final back = middle - direction * 3;
      canvas.drawLine(back + side, tip, pen);
      canvas.drawLine(back - side, tip, pen);
    }
  }

  static const orbitWidth = 1.5;

  Paint _orbitPen(OrreryNode node) {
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
    final alpha = !over && orbit.a > view.distance * 2 ? .28 : color.a;
    final preview = _preview(node.body) && !over && !active;
    return Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = over
          ? 2.8
          : active
          ? 2.1
          : orbitWidth
      ..color = color.withValues(
        alpha: alpha * orbitOpacity * (preview ? edsmPreviewOpacity : 1),
      );
  }

  // Very long arcs at close zoom retain the exact projected conic. A
  // float mesh spanning an entire system would jitter at this scale.
  bool _meshOrbit(OrreryNode node) =>
      renderer != null &&
      node.orbit!.timed &&
      node.orbit!.a < view.distance * 8;

  void _drawPath(Canvas canvas, OrreryNode node, Path path) {
    final pen = _orbitPen(node);
    if (node.orbit!.timed) {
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

  double _rotation(OrreryNode node) =>
      rotationAngle(node.body.rotationPeriodDays, surfaceClock?.value ?? time);

  CustomPainter? coordinates(ValueNotifier<Offset?> pointer) {
    final hit = hovered;
    if (progress != 1) return null;
    // Facility icons own their hit area, so pick() returns no body there.
    // Keep listening across moves between icons even if the body hit stays null.
    if (hit == null) {
      return hasSurfaceMarkers ? _Coordinates(this, null, pointer) : null;
    }
    if (hit.orbit ||
        hit.ring != null ||
        hit.node.body.kind != BodyKind.planet ||
        hit.node.body.landable != true) {
      return null;
    }
    for (final host in _symbols) {
      if (host.node == hit.node && !host.disc.enlarged) {
        return _Coordinates(this, host, pointer);
      }
    }
    return null;
  }

  /// Invert the projection used by surface markers. Angles are in radians.
  ({double latitude, double longitude})? surfaceCoordinates(
    OrreryNode node,
    Offset cursor,
  ) {
    final host = _symbols.where((s) => s.node == node).firstOrNull;
    if (host == null ||
        host.disc.enlarged ||
        host.disc.distanceTo(cursor) > host.disc.radius) {
      return null;
    }
    if (renderer == null) {
      // Invert the apparent disc projection used by the canvas shader.
      final pose = _surfaceView(node, host.disc);
      final local = host.disc.localPoint(cursor) / host.disc.radius;
      final z = math.sqrt(math.max(0, 1 - local.distanceSquared));
      final k = pose.perspective;
      final xy = local * (math.sqrt(1 - k * k) / (1 + k * z));
      final towardEye = (z + k) / (1 + k * z);
      final east = Offset.fromDirection(pose.roll);
      final x = xy.dx * east.dx + xy.dy * east.dy;
      final up = xy.dx * east.dy - xy.dy * east.dx;
      final c = math.cos(pose.latitude), s = math.sin(pose.latitude);
      final depth = towardEye * c - up * s;
      final longitude = math.atan2(x, depth) + pose.longitude - _rotation(node);
      return (
        latitude: math.asin((up * c + towardEye * s).clamp(-1, 1)),
        longitude: (longitude + math.pi) % (2 * math.pi) - math.pi,
      );
    }
    final axes = node.equator;
    final ray = _ray(cursor);
    final center = positions[node]! - view.frustum.eye;
    // Closest approach first to avoid subtracting two squared orbital distances.
    final offset = ray * (center.dot(ray) / ray.dot(ray)) - center;
    final radius = _radius(host);
    final squared = radius * radius - offset.dot(offset);
    if (squared < 0) return null;
    final normal =
        (offset - ray * math.sqrt(squared / ray.dot(ray))) * (1 / radius);
    final longitude =
        math.atan2(normal.dot(axes.p), -normal.dot(axes.q)) - _rotation(node);
    return (
      latitude: math.asin(normal.dot(axes.normal).clamp(-1, 1)),
      longitude: (longitude + math.pi) % (2 * math.pi) - math.pi,
    );
  }

  static const _axisLength = 1.45;
  static const _axisWidth = 1.4;

  _SpinAxis? _axis(_Symbol symbol) {
    final node = symbol.node;
    if (node.body.kind != BodyKind.planet ||
        symbol.disc.enlarged ||
        symbol.disc.radius <= 16 ||
        orbitOpacity <= 0) {
      return null;
    }
    final alpha =
        ((symbol.disc.radius - 16) / 20).clamp(0.0, 1.0) * orbitOpacity;
    return (
      center: positions[node]!,
      pole: node.equator.normal * _radius(symbol),
      color: const Color(0xFF409CFF).withValues(alpha: .9 * alpha),
    );
  }

  // The Canvas fallback has no depth buffer. Paint a spoke in front only
  // when the eye is above the tangent plane at that pole.
  void _drawAxis(Canvas canvas, _SpinAxis axis, {required bool front}) {
    final eye = view.frustum.eye - axis.center;
    for (final sign in const [-1.0, 1.0]) {
      final pole = axis.pole * sign;
      if ((eye.dot(pole) > pole.dot(pole)) != front) continue;
      final segment = view.projectSegment(
        axis.center + pole,
        axis.center + pole * _axisLength,
      );
      if (segment == null) continue;
      canvas.drawLine(
        segment.$1,
        segment.$2,
        Paint()
          ..strokeWidth = _axisWidth
          ..color = axis.color,
      );
    }
  }

  SurfaceView _surfaceView(OrreryNode node, OrreryDisc disc) {
    final delta = view.frustum.eye - positions[node]!;
    final distance = math.sqrt(delta.dot(delta));
    final start = node.body.isBlackHole
        ? blackHoleDiagramSurface
        : diagramSurface;
    if (distance == 0 || !distance.isFinite) return start;
    final eye = delta * (1 / distance);
    final (:right, :down) = discAxes(view, eye);
    final axes = node.equator;
    final pole = axes.normal;
    final roll = math.atan2(pole.dot(right), -pole.dot(down));
    // The projected equator still determines longitude at a pole, where
    // the direction of the projected spin axis alone is ambiguous.
    final east = right * math.cos(roll) + down * math.sin(roll);
    final longitude = math.atan2(east.dot(axes.q), east.dot(axes.p));
    final offset = (roll - start.roll + math.pi) % (2 * math.pi) - math.pi;
    return (
      roll: start.roll + offset * progress,
      latitude: lerpDouble(
        start.latitude,
        math.asin(pole.dot(eye).clamp(-1, 1)),
        progress,
      )!,
      longitude: longitude * progress,
      perspective: disc.enlarged
          ? 0.0
          : ((node.body.physicalRadiusKm ?? 0) / distance).clamp(0, .99999) *
                progress,
    );
  }

  void _drawBody(Canvas canvas, _Symbol symbol) {
    final (:node, :disc, :rings, :light, depth: _) = symbol;
    final body = node.body;
    final fading = _unresolved.contains(node);
    final filter = _filter(body);
    final schematic = 1.0 - (rings?.opacity ?? 0.0);
    // The GPU already owns the globe, its tint and any resolved rings.
    // Avoid a separate offscreen layer for each EDSM preview.
    if (renderer != null &&
        body.kind == BodyKind.planet &&
        (schematic == 0 || body.rings.isEmpty) &&
        (!body.hasSurfaceAtmosphere ||
            BodyGlyph.atmosphereOpacity(disc.radius) == 0)) {
      return;
    }
    final highlighted = _highlighted(node);
    if (renderer == null) {
      rings?.paint(
        canvas,
        front: false,
        filter: filter,
        highlighted: highlighted,
        hovered: _hoveredRing(node),
      );
    }
    // The projected centre can be millions of pixels off screen even when
    // the coarse circular visibility test passes. Check the actual ellipse
    // separately from the rings, which can remain visible on their own.
    final visible = disc.visibleBounds(
      view.size,
      margin: BodyGlyph.projectedMargin(
        body,
        disc.radius,
        schematicRings: schematic > 0,
      ),
    );
    if (visible.isEmpty) return;
    // Mask the trajectory behind a translucent disc in its projected shape.
    if (renderer == null && _preview(body)) {
      canvas.save();
      disc.transform(canvas);
      canvas.drawPath(
        BodyGlyph.discPath(Offset.zero, disc.radius),
        Paint()
          ..color = systemMapBackground.withValues(
            alpha: fading ? 1 - progress : 1,
          ),
      );
      canvas.restore();
    }
    if (filter != null || fading) {
      canvas.saveLayer(
        visible,
        Paint()
          ..colorFilter = filter
          ..color = Colors.white.withValues(alpha: fading ? 1 - progress : 1),
      );
    } else {
      canvas.save();
    }
    disc.transform(canvas);
    BodyGlyph.paintAt(
      canvas,
      Offset.zero,
      body,
      disc.radius / BodyGlyph.discRadius(body.kind, 1),
      decorationsOnly: renderer != null,
      schematicRings: schematic,
      diagram: 1 - progress,
      highlightedRing: highlighted,
      surfaceView: _surfaceView(node, disc),
      time: surfaceClock?.value ?? time,
      // Accelerate the orbits and spin, but keep the plasma from strobing.
      activityTime: body.kind == BodyKind.star && surfaceClock == null
          ? DateTime.now()
          : null,
      shade: light?.paintSurface,
      limbLights: body.hasSurfaceAtmosphere ? light?.limbLights : null,
    );
    canvas.restore();
    if (renderer != null) return;
    // Draw the continuous bands behind the planet, then restore only the
    // part in front of its disc. Two adjacent translucent halves leave a seam.
    if (rings != null && rings.opacity > 0) {
      canvas.save();
      disc.transform(canvas);
      canvas.clipPath(
        BodyGlyph.discPath(Offset.zero, disc.radius),
        doAntiAlias: false,
      );
      disc.untransform(canvas);
      rings.paint(
        canvas,
        front: true,
        filter: filter,
        highlighted: highlighted,
        hovered: _hoveredRing(node),
      );
      canvas.restore();
    }
    _brackets(canvas, symbol);
  }

  void _brackets(Canvas canvas, _Symbol symbol) {
    final node = symbol.node;
    final disc = symbol.disc;
    final body = node.body;
    final highlighted = _highlighted(node);
    final related = surfaceHighlights[body.id];
    final bracketColor = _selectedBody(node)
        ? EdnaTheme.orange
        : _active(node)
        ? Colors.white.withValues(alpha: progress)
        : related;
    if (bracketColor != null && highlighted == null) {
      final margin =
          math.min(4.0, disc.radius * .4) +
          (body.hasSurfaceAtmosphere ? math.min(7.0, disc.radius * .43) : 0);
      // The disc is already interpolated. Only blend the frame's margin
      // and its scaled stroke width.
      final origin = diagram[body];
      var dx = margin, dy = margin, scale = 1.0;
      if (origin != null && progress < 1) {
        double gap(double span) =>
            lerpDouble(span / 2 - origin.radius, margin, progress)!;
        dx = gap(origin.brackets.width);
        dy = gap(origin.brackets.height);
        scale = lerpDouble(origin.scale, 1, progress)!;
      }
      final size = Size((disc.extentX + dx) * 2, (disc.extentY + dy) * 2);
      canvas.save();
      canvas.translate(
        disc.center.dx - size.width / 2,
        disc.center.dy - size.height / 2,
      );
      canvas.scale(scale);
      BodyBrackets(
        bracketColor,
        stroke:
            lerpDouble(
              BodyBrackets.diagramStroke,
              BodyBrackets.strokeWidth(size.shortestSide),
              progress,
            )! /
            scale,
      ).paint(canvas, size / scale);
      canvas.restore();
    }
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
    _captions.add((
      node: node,
      start: start,
      depth: view.depth(edge),
      disc: null,
    ));
    final text = _text(node, _selectedBody(node));
    _pathLabels[node] = (start.translate(0, -text.height / 2) & text.size)
        .inflate(3);
    if (renderer == null) text.dispose();
  }

  TextPainter _text(OrreryNode node, bool active, [double opacity = 1]) {
    final origin = diagram[node.body];
    final name = node.body.name;
    final label = _selectedBody(node)
        ? name
        : origin?.label ??
              (name.startsWith('$system ')
                  ? name.substring(system.length + 1)
                  : name);
    final style =
        origin?.labelStyle ??
        const TextStyle(
          fontFamily: EdnaTheme.fontFamily,
          fontSize: EdnaTheme.fontBody,
          fontWeight: FontWeight.w500,
          shadows: [Shadow(blurRadius: 4, color: Colors.black)],
        );
    var color = _selectedBody(node)
        ? EdnaTheme.orange
        : style.color ?? const Color(0xFFE0EDF3);
    if (_preview(node.body) && !active) {
      color = color.withValues(alpha: color.a * edsmPreviewOpacity);
    } else if (origin?.dimmed == true && !active) {
      color = Color.lerp(color, Colors.black, .4)!;
    }
    final textStyle = style.copyWith(
      fontSize: EdnaTheme.fontBody,
      fontWeight: active ? FontWeight.bold : null,
      color: color.withValues(alpha: color.a * opacity),
    );
    final width = math.max(1.0, view.size.width - 12);
    TextPainter create() => TextPainter(
      text: TextSpan(text: label, style: textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width);
    final cache = renderer?._labels;
    if (cache == null) return create();
    final key = (label, textStyle, width);
    final text = cache.remove(key) ?? create();
    cache[key] = text;
    return text;
  }

  // Keep the text clear of the moving disc from any diagram side.
  Offset _labelPosition(
    OrreryDisc disc,
    DiagramBody? origin,
    Size text,
    SystemBody body,
  ) {
    final right = body.isBlackHole
        ? disc.extentX * 2.9 + 7
        : disc.extentX +
              (body.hasSurfaceAtmosphere
                  ? math.min(7.0, disc.radius * .43)
                  : 0) +
              7;
    // Lift the label above the horizontal optical flare.
    final lift =
        body.kind == BodyKind.star && WhiteDwarfJets.matches(body.subType)
        ? (text.height / 2 + math.max(3.0, disc.radius * .075)) * progress
        : 0.0;
    if (origin == null || progress == 1) {
      return disc.center.translate(right, -text.height / 2 - lift);
    }
    final start = origin.labelOffset;
    final finish = right + text.width / 2;
    if (start.dx == 0) {
      final angle = progress * math.pi / 2;
      return disc.center.translate(
            finish * progress,
            start.dy * math.cos(angle) - lift,
          ) -
          text.center(Offset.zero);
    }
    final angle = math.atan2(start.dy, start.dx) * (1 - progress);
    final extent = lerpDouble(start.distance, finish, progress)!;
    return disc.center +
        Offset.fromDirection(angle, extent) -
        Offset(0, lift) -
        text.center(Offset.zero);
  }

  void _labels(Canvas canvas, Size size) {
    final captions =
        [
          ..._captions,
          for (final (:node, :disc, :depth, rings: _, light: _) in _symbols)
            (node: node, start: disc.center, disc: disc, depth: depth),
        ]..sort(
          (a, b) => _active(a.node) == _active(b.node)
              ? a.depth.compareTo(b.depth)
              : _active(a.node)
              ? -1
              : 1,
        );
    // Keep the side and offset fixed. Give the nearest label priority and
    // paint it last, without making other labels jump to another quadrant.
    final limbs = [
      for (final s in _symbols.reversed)
        (depth: s.depth, disc: s.disc, bounds: s.disc.visibleBounds(size)),
    ];
    final silhouettes = <OrreryDisc, Path>{};
    final labels = <({TextPainter text, Rect box, Path? clip, double scale})>[];
    for (final (:node, :start, :disc, :depth) in captions) {
      final active = _active(node);
      final opacity = disc == null
          ? progress
          : _unresolved.contains(node)
          ? 1 - progress
          : 1.0;
      var text = _text(node, active, opacity);
      final scale = disc == null || node.jets != null
          ? 1.0
          : BodyGlyph.labelScale(2 * disc.radius);
      final labelSize = text.size * scale;
      final topLeft = disc == null
          ? start.translate(0, -text.height / 2)
          : _labelPosition(disc, diagram[node.body], labelSize, node.body);
      final box = topLeft & labelSize;
      if (!(Offset.zero & size).overlaps(box)) {
        if (renderer == null) text.dispose();
        continue;
      }
      // Text is painted on the canvas after the GPU pass. Clip only where
      // a nearer silhouette intersects the glyphs or their shadow.
      final bounds = box.inflate(8);
      Path? clip;
      for (final front in limbs) {
        if (front.depth >= depth) break;
        if (!bounds.overlaps(front.bounds)) continue;
        clip = Path.combine(
          PathOperation.difference,
          clip ?? (Path()..addRect(bounds)),
          silhouettes[front.disc] ??= front.disc.silhouette(Offset.zero),
        );
        if (clip.getBounds().isEmpty) break;
      }
      if (clip != null && clip.getBounds().isEmpty) {
        if (renderer == null) text.dispose();
        continue;
      }
      if (!active) {
        var overlap = 0.0;
        for (final label in labels) {
          if (!box.overlaps(label.box)) continue;
          final shared = box.intersect(label.box);
          overlap = math.max(
            overlap,
            shared.width * shared.height / (box.width * box.height),
          );
        }
        if (overlap > 0) {
          if (renderer == null) text.dispose();
          text = _text(
            node,
            false,
            opacity * (1 - .72 * progress * math.min(1, overlap * 2)),
          );
        }
      }
      labels.add((text: text, box: box, clip: clip, scale: scale));
    }
    for (final label in labels.reversed) {
      if (label.clip case final clip?) {
        canvas.save();
        canvas.clipPath(clip);
      }
      // Reuse the same paragraph as the camera moves.
      if (label.scale < 1) {
        canvas.save();
        canvas.translate(label.box.left, label.box.top);
        canvas.scale(label.scale);
        label.text.paint(canvas, Offset.zero);
        canvas.restore();
      } else {
        label.text.paint(canvas, label.box.topLeft);
      }
      if (label.clip != null) canvas.restore();
      if (renderer == null) label.text.dispose();
    }
    renderer?._trimLabels(256);
  }

  Offset? _screen(OrbitPoint p) =>
      view.project(p, clipViewport: false, clipDepth: false);

  late final _gridPaths = _projectGrid();

  (Path, Path) _projectGrid() {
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
    return (major, minor);
  }

  void _grid(Canvas canvas) {
    final (major, minor) = _gridPaths;
    final horizon = (view.elevation.abs() / .15).clamp(0, 1);
    for (final path in [major, minor]) {
      final opacity = (path == major ? .4 : .19) * horizon * progress;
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
