import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show Gradient;

import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/galaxy_map/view/map_pin.dart';
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/view/regions.dart';
import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

const _selectionColor = Color(0xffffac54);
const galaxyPlayerColor = Color(0xff4aa9ff);
const _markerRadius = 9.0;
const _markerStroke = 2.0;
const _markerDiameter = 2 * _markerRadius + _markerStroke;
const _arrowPitch = _markerDiameter / 2;
const _flownRouteColor = Color(0xbb529ba6);
const _remainingRouteColor = Color(0xfaffac54);
// Visits have no jump distance. Allow for neutron-boosted Caspian jumps
// beyond 600 ly before treating a gap as missing travel history.
const _maxHistoryLegLy = 650.0;
const _gridTextScale = 0.75;
const _systemTextScale = 1.125;

typedef _Point = ({GalaxySystem star, Offset screen});
typedef _Guide = ({
  GalaxyPoint origin,
  Offset top,
  Offset foot,
  double opacity,
});
typedef _Caption = ({
  String name,
  String? detail,
  Color? accent,
  Rect bounds,
  double cameraDistance,
  double fontSize,
  double detailSize,
  Color color,
  bool active,
});

double _distance(final GalaxyPoint a, final GalaxyPoint b) {
  final x = a.x - b.x, y = a.y - b.y, z = a.z - b.z;
  return math.sqrt(x * x + y * y + z * z);
}

bool _sameSystem(final GalaxySystem? a, final GalaxySystem? b) =>
    identical(a, b) ||
    (a != null &&
        b != null &&
        (a.addressKey != null && b.addressKey != null
            ? a.addressKey == b.addressKey
            : a.name == b.name && a.position == b.position));

double _fade(final double start, final double end, final double value) {
  final t = ((value - start) / (end - start)).clamp(0.0, 1.0);
  return 1 - t * t * (3 - 2 * t);
}

enum _TextPass { grid, outline, name }

/// Reuse shaped text as the camera moves. Limit the cache because panning
/// through the galaxy introduces an unbounded number of distinct labels.
final class GalaxyAnnotationCache {
  final _layouts = <(String, double, int, _TextPass, double), TextPainter>{};
  final _icons = <MapLayer, TextPainter>{};
  final _visits = Expando<Map<String, GalaxySystem>>();

  TextPainter label(String text, double size, Color color, bool outline) =>
      _layout(text, size, color, outline ? _TextPass.outline : _TextPass.name);

  TextPainter _icon(MapLayer layer, IconData glyph) =>
      _icons[layer] ??= TextPainter(
        text: TextSpan(
          text: String.fromCharCode(glyph.codePoint),
          style: TextStyle(
            fontFamily: glyph.fontFamily,
            package: glyph.fontPackage,
            color: layer.color,
            fontSize: layer == MapLayer.ships ? 18 : EdnaTheme.fontLarge,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  TextPainter _layout(
    final String text,
    final double size,
    final Color color,
    final _TextPass pass, {
    final double outlineScale = 1,
  }) {
    final key = (text, size, color.toARGB32(), pass, outlineScale);
    final previous = _layouts.remove(key);
    if (previous != null) return _layouts[key] = previous;
    if (_layouts.length >= 512) _layouts.remove(_layouts.keys.first)!.dispose();
    final ink = Paint()..color = color;
    if (pass == _TextPass.outline) {
      ink
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.4 * _systemTextScale * outlineScale;
    }
    return _layouts[key] = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          // Painted outside of the theme: its font named, like all text.
          fontFamily: EdnaTheme.fontFamily,
          fontSize: size,
          fontWeight: pass == _TextPass.grid
              ? FontWeight.w400
              : FontWeight.w500,
          foreground: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void dispose() {
    for (final icon in _icons.values) {
      icon.dispose();
    }
    _icons.clear();
    for (final painter in _layouts.values) {
      painter.dispose();
    }
    _layouts.clear();
  }
}

/// EDMap's foreground annotations use exactly the projection of the GPU pass.
class GalaxyAnnotations extends CustomPainter {
  GalaxyAnnotations({
    required this.cache,
    this.devicePixelRatio = 1,
    required this.view,
    required this.grid,
    required this.stars,
    required this.selected,
    this.current,
    this.jump,
    required this.pointer,
    this.route = const NavRoute(),
    this.bookmarks = const [],
    this.history = const [],
    this.regions,
    this.markers = const {},
    this.carrierCountdown,
    this.nebulae = const {},
    this.controlBounds = const [],
  });

  final GalaxyAnnotationCache cache;
  final double devicePixelRatio;
  final ViewProjection view;
  final GalaxyGrid grid;
  final List<GalaxySystem> stars;
  final GalaxySystem? selected;
  final GalaxySystem? current;
  final GalaxyJump? jump;
  final Offset? pointer;
  final NavRoute route;
  final List<({GalaxySystem star, Color color})> bookmarks;
  final List<GalaxySystem?> history;
  final GalaxyRegions? regions;
  final Map<String, MapMarker> markers;
  final String? carrierCountdown;
  final Map<String, Nebula> nebulae;
  final List<Rect> controlBounds;
  // Cursor, captions and guides share this frame's projected positions.
  late final _routePoints = _projectRoute().toList();
  late final _playerPoint = _sameSystem(selected, current)
      ? null
      : _projectMarker(current);
  late final _selectionPoint = _projectMarker(selected);
  late final _jumpTarget = _projectMarker(jump?.destination);
  late final _bookmarkPoints = [
    for (final (:star, :color) in bookmarks)
      if (_projectMarker(star) case final point?) (point: point, color: color),
  ];
  // The trace uses every visit in chronological order. Keep the last one
  // per address for dots and captions, even if another layer owns the dot.
  late final _latestVisits = cache._visits[history] ??= {
    for (final star in history.nonNulls) ?star.addressKey: star,
  };
  late final _historyPoints = [
    for (final star in _latestVisits.values) ?_projectMarker(star),
  ];
  late final _destinations = _projectDestinations();
  late final _points = _project().toList();
  late final GalaxySystem? hovered = pointer == null
      ? null
      : systemAt(pointer!);

  // Keep fleet pins in the same pick list as other destinations, even
  // beyond the local star volume. Only their symbols move above the star.
  ({
    List<_Point> places,
    Map<Offset, MapPinStack> pins,
    GalaxyPoint? carrier,
    GalaxyPoint? destination,
  })
  _projectDestinations() {
    final places = <_Point>[];
    GalaxyPoint? carrier, destination;
    final pins = <Offset, List<MapPin>>{};
    for (final (:point, :color) in _bookmarkPoints) {
      (pins[point.screen] ??= []).add(MapPin.bookmark(color: color));
    }
    for (final marker in markers.values) {
      final point = _projectMarker(marker.star);
      if (point != null) places.add(point);
      if (!marker.layer.fleet) continue;
      if (point != null &&
          marker.places.any((p) => p.layer == MapLayer.ships)) {
        const ships = MapLayer.ships;
        (pins[point.screen] ??= []).add(
          MapPin.ships(
            color: ships.color,
            icon: cache._icon(ships, ships.glyph!),
          ),
        );
      }
      for (final place in marker.places) {
        if (place.layer != MapLayer.carrier) continue;
        final isDestination = place.departure != null;
        // The jump can cross the viewport even with both stars off screen.
        if (isDestination) {
          destination = marker.star.position;
        } else {
          carrier = marker.star.position;
        }
        if (point != null) {
          (pins[point.screen] ??= []).add(
            MapPin.fleet(destination: isDestination, color: place.layer.color),
          );
        }
      }
    }
    return (
      places: places,
      pins: pins.map((point, stack) => MapEntry(point, MapPinStack(stack))),
      carrier: carrier,
      destination: destination,
    );
  }

  Offset? get playerMarker {
    final flight = jump;
    if (flight == null || flight.progress == 0) return _playerPoint?.screen;
    if (flight.progress == 1 && _sameSystem(selected, flight.destination)) {
      return null;
    }
    return view.project(flight.position, clipDepth: false);
  }

  Offset? get selectionMarker => _selectionPoint?.screen;

  _Point? _projectMarker(final GalaxySystem? star) {
    if (star == null) return null;
    final screen = view.project(star.position, clipDepth: false);
    return screen == null ? null : (star: star, screen: screen);
  }

  Iterable<({int index, _Point point})> _projectRoute() sync* {
    for (final (index, stop) in route.stops.indexed) {
      final position = stop.position;
      if (position == null) continue;
      final screen = view.project(position, clipDepth: false);
      if (screen == null) continue;
      yield (index: index, point: (star: stop.galaxySystem!, screen: screen));
    }
  }

  Iterable<_Point> _project() sync* {
    final markerAddresses = <String>{};
    for (final point in [
      for (final bookmark in _bookmarkPoints) bookmark.point,
      _selectionPoint,
      _playerPoint,
      _jumpTarget,
    ]) {
      if (point == null) continue;
      final address = point.star.addressKey;
      if (address != null && !markerAddresses.add(address)) continue;
      yield point;
    }
    for (final stop in _routePoints) {
      final point = stop.point;
      final address = point.star.addressKey;
      if (address != null && !markerAddresses.add(address)) continue;
      if (!_sameSystem(point.star, selected) &&
          !_sameSystem(point.star, current)) {
        yield point;
      }
    }
    for (final point in [..._destinations.places, ..._historyPoints]) {
      final address = point.star.addressKey;
      if (address != null && !markerAddresses.add(address)) continue;
      yield point;
    }
    for (final star in stars) {
      if (markerAddresses.contains(star.addressKey) ||
          _sameSystem(star, selected) ||
          _sameSystem(star, current) ||
          !view.frustum.contains(star.x, star.y, star.z)) {
        continue;
      }
      final screen = view.project(star.position, clipDepth: false);
      if (screen != null) yield (star: star, screen: screen);
    }
  }

  /// The closest displayed star within the same 16 px hit area used for hover.
  GalaxySystem? systemAt(final Offset p) {
    GalaxySystem? nearest;
    var closest = 16.0 * 16;
    for (final point in _points) {
      final distance = (point.screen - p).distanceSquared;
      if (distance < closest &&
          _destinations.pins[point.screen]?.bounds(point.screen).contains(p) !=
              true) {
        closest = distance;
        nearest = point.star;
      }
    }
    return nearest;
  }

  TextPainter _label(String text, double size, Color color, bool outline) =>
      cache._layout(
        text,
        size,
        color,
        outline ? _TextPass.outline : _TextPass.name,
        outlineScale: outline ? math.min(view.options.textScale, size / 13) : 1,
      );

  @override
  void paint(final Canvas canvas, final Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _gridLabels(canvas);
    final icons = _drawPlaces(canvas);
    regions?.paint(
      canvas,
      view,
      layout: _label,
      controls: [
        ...controlBounds,
        for (final pin in _destinations.pins.entries) pin.value.bounds(pin.key),
        for (final p in icons) Rect.fromCircle(center: p.screen, radius: 10),
      ],
    );
    _drawHistory(canvas);
    _routeLines(canvas);
    final from = _destinations.carrier;
    final to = _destinations.destination;
    if (from != null && to != null && from != to) {
      _connection(
        canvas,
        from,
        to,
        Paint()
          ..color = MapLayer.carrier.color
          ..strokeWidth = 2,
      );
    }
    final dot = Paint();
    for (final (:index, :point) in _routePoints) {
      if (_sameSystem(point.star, current) ||
          _sameSystem(point.star, jump?.destination)) {
        continue;
      }
      dot.color = index < route.position
          ? _flownRouteColor
          : _remainingRouteColor;
      canvas.drawCircle(point.screen, 3.5, dot);
    }
    if (jump != null) {
      dot.color = galaxyPlayerColor;
      if (_playerPoint case final origin?) {
        canvas.drawCircle(origin.screen, 2.5, dot);
      }
      if (_jumpTarget case final target?) {
        canvas.drawCircle(target.screen, 3.5, dot);
      }
    }
    final core = Paint()
      ..isAntiAlias = false
      ..color = const Color(0xffe4ecf7);
    for (final entry in _destinations.pins.entries) {
      final point = entry.key;
      canvas.drawRect(
        Rect.fromLTWH(point.dx.floorToDouble(), point.dy.floorToDouble(), 1, 1),
        core,
      );
      entry.value.draw(canvas, point);
    }
    final ring = _outline(view.focus, view.distance * 0.034);
    if (ring != null) {
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0x85359fae)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
      canvas.drawPath(ring, stroke);
      stroke
        ..color = const Color(0xff40e4f0)
        ..maskFilter = null;
      canvas.drawPath(ring, stroke);
    }
    final span = 2 * view.distance * size.aspectRatio / view.focalLength;
    final guideOpacity = _fade(45, 50, span);
    _systemLabels(canvas, guideOpacity);
    canvas.restore();
  }

  List<_Point> _drawPlaces(Canvas canvas) {
    if (_destinations.places.isEmpty) return const [];
    final ink = Paint();
    final background = Paint()..color = const Color(0xe9121a26);
    // At overview scale a whole survey can fit under a single icon. Keep
    // every location as a pickable dot and thin out only the large glyphs.
    final occupied = <(int, int)>{};
    final icons = <_Point>[];
    for (final point in _destinations.places) {
      final p = point.screen;
      final layer = _glyphLayer(point);
      if (layer == null) continue;
      final x = (p.dx / 12).floor(), y = (p.dy / 12).floor();
      if (!occupied.contains((x, y))) {
        icons.add(point);
        for (var i = x - 1; i <= x + 1; i++) {
          for (var j = y - 1; j <= y + 1; j++) {
            occupied.add((i, j));
          }
        }
      }
      ink.color = layer.color;
      canvas.drawCircle(p, 1.8, ink);
    }
    for (final point in icons.reversed) {
      final layer = _glyphLayer(point)!;
      final icon = cache._icon(layer, layer.glyph!);
      final p = point.screen;
      canvas.drawCircle(p, 9.5, background);
      icon.paint(canvas, p - icon.size.center(Offset.zero));
      ink.color = layer.color;
      canvas.drawCircle(p, 1, ink);
      final shots =
          markers[point.star.addressKey]!.screenshots?.screenshots?.length;
      // Behind the glyph of another layer, the number alone tells of them.
      if (shots != null && (shots > 1 || layer != MapLayer.screenshots)) {
        final number = cache.label(
          '$shots',
          EdnaTheme.fontTiny,
          const Color(0xff111921),
          false,
        );
        final badge = Rect.fromCenter(
          center: p + const Offset(9, -8),
          width: math.max(13, number.width + 6),
          height: 13,
        );
        ink.color = MapLayer.screenshots.color;
        canvas.drawRRect(
          RRect.fromRectAndRadius(badge, const Radius.circular(6.5)),
          ink,
        );
        number.paint(canvas, badge.center - number.size.center(Offset.zero));
      }
    }
    return icons;
  }

  /// The layer whose glyph is drawn at the star itself. Fleet pins sit above it.
  MapLayer? _glyphLayer(final _Point point) {
    final marker = markers[point.star.addressKey]!;
    if (!marker.layer.fleet) return marker.layer;
    return marker.screenshots?.layer;
  }

  void _drawHistory(final Canvas canvas) {
    if (history.isEmpty) return;
    final stops = route.stops;
    final routeEdges = <(String?, String?)>{};
    for (var i = 1; i < stops.length; i++) {
      final a = stops[i - 1], b = stops[i];
      if (a.position != null && b.position != null) {
        routeEdges.add((a.addressKey, b.addressKey));
        routeEdges.add((b.addressKey, a.addressKey));
      }
    }
    final paint = Paint()
      ..color = const Color(0xffffffff)
      ..strokeWidth = 1.5;
    GalaxySystem? previous;
    for (final star in history) {
      final from = previous;
      previous = star;
      if (from != null &&
          star != null &&
          jump?.connects(from.position, star.position) != true &&
          from.distanceTo(star) <= _maxHistoryLegLy &&
          !routeEdges.contains((from.addressKey, star.addressKey))) {
        _connection(canvas, from.position, star.position, paint);
      }
    }
    for (final point in _historyPoints) {
      if (_sameSystem(point.star, current) ||
          _sameSystem(point.star, selected)) {
        continue;
      }
      canvas.drawCircle(point.screen, 2, paint);
    }
  }

  void _routeLines(final Canvas canvas) {
    final stops = route.stops;
    if (stops.length < 2) return;
    final paint = Paint()..strokeWidth = 2;
    for (var i = 1; i < stops.length; i++) {
      final a = stops[i - 1].position;
      final b = stops[i].position;
      if (a == null || b == null || jump?.connects(a, b) == true) continue;
      paint.color = i <= route.position
          ? _flownRouteColor
          : _remainingRouteColor;
      _connection(canvas, a, b, paint);
    }
  }

  void _connection(
    final Canvas canvas,
    GalaxyPoint a,
    GalaxyPoint b,
    final Paint paint,
  ) {
    if (view.projectSegment(a, b) case (final from, final to)) {
      canvas.drawLine(from, to, paint);
    }
  }

  /// Map the glyphs onto the X/Z plane through the focus. The two axes change
  /// sign as the orbit crosses a label or passes under the plane.
  void _gridLabels(final Canvas canvas) {
    final opacity = 0.58 * GalaxyGrid.opacity(view);
    if (opacity <= 0 || view.elevation.abs() < 0.0001) return;
    final m = view.matrix;
    final step = grid.step;
    final height = 0.3 * step * _gridTextScale * view.options.textScale;
    // Map X/Z straight to screen space while retaining perspective.
    final transform = Float64List(16);
    for (final (from, to) in const [(0, 0), (8, 4), (12, 12)]) {
      final w = m[from + 3];
      transform[to] = view.size.width * (m[from] + w) / 2;
      transform[to + 1] = view.size.height * (w - m[from + 1]) / 2;
      transform[to + 3] = w;
    }
    // Impeller converts text above 250 px to paths using the raw basis before
    // dividing by W. Normalize W at the focus, allowing for wide glyphs and
    // high-DPI screens. Scaling all coordinates equally preserves projection.
    double basis(final int i) => math.sqrt(
      transform[i] * transform[i] + transform[i + 1] * transform[i + 1],
    );
    final pixels =
        math.max(basis(0), basis(4)) * (height * 32 / 48) * devicePixelRatio;
    final divisor = math.max(m[15], pixels / 180);
    for (var i = 0; i < transform.length; i++) {
      transform[i] /= divisor;
    }
    transform[10] = 1;
    canvas.save();
    canvas.transform(transform);
    // At a wide FOV a large grid can have thousands of intersections.
    // Space labels at least 24 px apart at the focus and leave room in
    // the 512-entry text cache for system names. The widest coordinates
    // take about nine times the height of the text.
    final rows = math.min(
      math.sqrt(360 / view.size.aspectRatio),
      view.size.height / 24,
    );
    final depthLimit = 5 * step * view.focalLength * rows / 2;
    final stride = math
        .max(9 * height / (5 * step), view.distance / depthLimit)
        .ceil();
    final maxDepth = stride * depthLimit;
    for (final point in grid.intersections(stride)) {
      final dx = point.x - view.focus.x, dz = point.z - view.focus.z;
      if (m[3] * dx + m[11] * dz + m[15] > maxDepth) continue;
      final fade = _fade(0.9, 1, math.sqrt(dx * dx + dz * dz) / grid.radius);
      if (fade == 0) continue;
      final text = '${point.x.round()}:${point.y.round()}:${point.z.round()}';
      // The reference atlas gives each digit 21 units in a 48-unit tile.
      final width =
          (text.length * 21 - 22 - 10 * '-'.allMatches(text).length) *
          height /
          48;
      final x = dx - step * 0.13 - width / 2;
      final z = dz - step * 0.12 - height / 2;
      final clipX = m[0] * x + m[8] * z + m[12];
      final clipY = m[1] * x + m[9] * z + m[13];
      final w = m[3] * x + m[11] * z + m[15];
      // Include partially visible labels, including on narrow viewports.
      final farW = w + (m[3].abs() * width + m[11].abs() * height) / 2;
      final extentX = (m[0].abs() * width + m[8].abs() * height) / 2;
      final extentY = (m[1].abs() * width + m[9].abs() * height) / 2;
      if (w <= 0 ||
          clipX.abs() > farW + extentX ||
          clipY.abs() > farW + extentY) {
        continue;
      }
      final flipX = m[0] * w < m[3] * clipX;
      final flipZ = flipX != (view.frustum.eye.y < point.y);
      final label = cache._layout(
        text,
        32,
        const Color(0xff5cb8bf).withValues(alpha: opacity * fade),
        _TextPass.grid,
      );
      canvas.save();
      canvas.translate(x, z);
      canvas.scale(
        (flipX ? -width : width) / label.width,
        (flipZ ? height : -height) / 48,
      );
      label.paint(canvas, Offset(-label.width / 2, 1 - label.height / 2));
      canvas.restore();
    }
    canvas.restore();
  }

  void _systemLabels(final Canvas canvas, final double guideOpacity) {
    final showRegular = guideOpacity > 0 || view.distance < 105;
    if (!showRegular && selected == null && hovered == null) return;
    final guideRadius = guideOpacity > 0 ? view.options.guideRadius : 0.0;
    final radius = math.max(guideRadius, math.max(8.0, view.distance * 0.85));
    final candidates = <({double distance, _Point point, bool active})>[];
    for (final point in _points) {
      final distance = _distance(point.star.position, view.focus);
      final active = _sameSystem(point.star, selected) || point.star == hovered;
      if (active || (showRegular && distance < radius)) {
        candidates.add((point: point, distance: distance, active: active));
      }
    }
    candidates.sort((a, b) => a.distance.compareTo(b.distance));
    final area = view.size.width * view.size.height;
    var remaining = (area / 44000).round().clamp(8, 34);
    // At very large text sizes almost no regular label may fit. Limit
    // layout attempts while always trying the hovered and selected names.
    final budget = remaining * 4;
    final captions = <_Caption>[];
    final above = <_Guide>[], below = <_Guide>[], active = <_Guide>[];
    for (final (index, candidate) in candidates.indexed) {
      final regular =
          showRegular &&
          remaining > 0 &&
          index < budget &&
          candidate.distance < radius;
      if (!regular && !candidate.active) continue;
      final point = candidate.point;
      final chosen = _sameSystem(point.star, selected);
      final caption = _caption(point, chosen, candidate.active);
      if (caption != null) {
        captions.add(caption);
        if (regular) remaining--;
      }
      final pos = point.star.position;
      if (guideOpacity <= 0 ||
          (pos.y - view.focus.y).abs() > view.options.maxGuideLength) {
        continue;
      }
      final focused = chosen && systemFocus(pos) == view.focus;
      if (caption == null && !focused) continue;
      final origin = (x: pos.x, y: view.focus.y, z: pos.z);
      final foot = view.project(origin, clipViewport: false);
      if (foot == null || (!focused && (point.screen - foot).distance < 4)) {
        continue;
      }
      if (candidate.active) {
        active.add((
          origin: origin,
          top: point.screen,
          foot: foot,
          opacity: 0.78,
        ));
      } else if (candidate.distance < guideRadius) {
        final guides = pos.y > origin.y ? above : below;
        guides.add((
          origin: origin,
          top: point.screen,
          foot: foot,
          opacity: math.min(0.65, (1 - candidate.distance / guideRadius) * 2.8),
        ));
      }
    }
    // Reserve room on either side of the plane and share unused slots.
    final share = (area / 180000).floor().clamp(2, 6);
    for (final guide in [
      ...above.take(math.max(share, 2 * share - below.length)),
      ...below.take(math.max(share, 2 * share - above.length)),
      ...active,
    ]) {
      _drawGuide(canvas, guide, guideOpacity * guide.opacity);
    }
    _drawCaptions(canvas, captions);
  }

  Path? _outline(final GalaxyPoint center, final double radius) {
    final path = Path();
    for (var i = 0; i < 32; i++) {
      final angle = i * math.pi / 16;
      final point = view.project((
        x: center.x + radius * math.cos(angle),
        y: center.y,
        z: center.z + radius * math.sin(angle),
      ), clipViewport: false);
      if (point == null) return null;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  void _drawGuide(final Canvas canvas, final _Guide guide, final double alpha) {
    final stroke = Paint()
      ..color = const Color(0xff66c3d0).withValues(alpha: alpha)
      ..strokeWidth = view.options.guideWidth
      ..style = PaintingStyle.stroke;
    canvas.drawLine(guide.top, guide.foot, stroke);
    final outline = _outline(guide.origin, view.distance * 0.0065);
    if (outline == null) return;
    canvas.drawPath(outline, stroke);
    stroke
      ..style = PaintingStyle.fill
      ..color = const Color(0xff53bfce).withValues(alpha: alpha * 0.68);
    canvas.drawPath(outline, stroke);
  }

  _Caption? _caption(final _Point point, final bool chosen, final bool active) {
    final pos = point.star.position;
    final scale = math.sqrt(view.distance / view.depth(pos));
    final textScale = view.options.textScale;
    var fontSize =
        (15 * scale).clamp(12, 19).round() * _systemTextScale * textScale;
    final color = chosen
        ? _selectionColor
        : _sameSystem(point.star, current)
        ? galaxyPlayerColor
        : active
        ? const Color(0xffb3eff2)
        : const Color(0xffe4ecf7);
    final name = point.star.name;
    var layout = cache._layout(name, fontSize, color, _TextPass.name);
    final maxTextWidth = math.max(1.0, view.size.width - 22);
    if (active && layout.width > maxTextWidth) {
      fontSize *= maxTextWidth / layout.width;
      layout = cache._layout(name, fontSize, color, _TextPass.name);
    }
    final address = point.star.addressKey;
    final marker = markers[address];
    final place = active
        ? marker?.caption(selected: chosen, countdown: carrierCountdown) ??
              nebulae[address]?.title
        : marker?.screenshots?.title;
    final at = active ? _latestVisits[address]?.lastVisit : null;
    final detail = at == null
        ? place
        : [
            tr('Last visit: {time}', {
              'time': formatDateTime(at, seconds: true),
            }),
            ?place,
          ].join('\n');
    final accent =
        marker?.layer.color ??
        (place == null ? MapLayer.history.color : MapLayer.volumes.color);
    var detailSize = 13 * textScale;
    var details = detail == null
        ? null
        : cache.label(detail, detailSize, accent, false);
    if (details != null) {
      // Keep the entire visit time or ship list on screen at large scales.
      final fit = math.min(
        maxTextWidth / details.width,
        math.max(1.0, view.size.height - 21 - fontSize) / details.height,
      );
      if (fit < 1) {
        detailSize *= fit;
        details = cache.label(detail!, detailSize, accent, false);
      }
    }
    final height = fontSize + 5 + (details?.height ?? 0);
    final top = point.screen.dy - (fontSize + 5) / 2;
    // Keep multi-ship lists clear of the search and history controls.
    final margin = detail?.contains('\n') == true
        ? ((view.size.height - height) / 2).clamp(8.0, 64.0)
        : 8.0;
    final bottomLimit = math.max(margin, view.size.height - height - margin);
    if (!active && (top < margin || top > bottomLimit)) return null;
    final detailWidth = details?.width ?? 0.0;
    final width =
        math
            .max(layout.width, math.min(maxTextWidth, detailWidth))
            .ceilToDouble() +
        6;
    final pin = _destinations.pins[point.screen];
    final gap = pin != null
        ? MapPinStack.width / 2 + 3
        : marker != null
        ? 16.0
        : 9.0;
    var left = point.screen.dx + gap;
    if (left + width > view.size.width - 8) {
      left = point.screen.dx - width - gap;
    }
    if (active) {
      left = left.clamp(8.0, math.max(8.0, view.size.width - width - 8));
    } else if (left < 8) {
      return null;
    }
    return (
      name: name,
      detail: detail,
      accent: accent,
      fontSize: fontSize,
      detailSize: detailSize,
      color: color,
      bounds: Rect.fromLTWH(
        left,
        top.clamp(margin, bottomLimit),
        width,
        height,
      ),
      cameraDistance: _distance(pos, view.frustum.eye),
      active: active,
    );
  }

  void _drawCaptions(final Canvas canvas, final List<_Caption> captions) {
    captions.sort(
      (a, b) => a.active == b.active
          ? b.cameraDistance.compareTo(a.cameraDistance)
          : a.active
          ? 1
          : -1,
    );
    for (var i = 0; i < captions.length; i++) {
      final label = captions[i];
      final bounds = label.bounds;
      var overlap = 0.0;
      for (var j = i + 1; j < captions.length; j++) {
        if (captions[j].cameraDistance >= label.cameraDistance) continue;
        final shared = bounds.intersect(captions[j].bounds);
        if (!shared.isEmpty) {
          overlap = math.max(
            overlap,
            (shared.width * shared.height) / (bounds.width * bounds.height),
          );
        }
      }
      final opacity = label.active
          ? 1.0
          : (1.17 - 0.3 * label.cameraDistance / view.distance).clamp(
                  0.52,
                  0.98,
                ) *
                (1 - 0.4 * math.min(1, overlap * 2));
      final outline = _label(
        label.name,
        label.fontSize,
        const Color(0xff111921).withValues(alpha: opacity * 0.85),
        true,
      );
      final fill = cache._layout(
        label.name,
        label.fontSize,
        label.color.withValues(alpha: opacity),
        _TextPass.name,
      );
      final origin = Offset(
        bounds.left + 3,
        bounds.top + (label.fontSize + 5 - fill.height) / 2,
      );
      outline.paint(canvas, origin);
      fill.paint(canvas, origin);
      if (label.detail case final detail?) {
        final fill = cache.label(
          detail,
          label.detailSize,
          label.accent!,
          false,
        );
        final stroke = _label(
          detail,
          label.detailSize,
          const Color(0xff111921),
          true,
        );
        final offset = Offset(origin.dx, bounds.bottom - fill.height - 1);
        canvas.save();
        canvas.clipRect(bounds);
        stroke.paint(canvas, offset);
        fill.paint(canvas, offset);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(final GalaxyAnnotations old) =>
      view != old.view ||
      grid != old.grid ||
      devicePixelRatio != old.devicePixelRatio ||
      stars != old.stars ||
      route != old.route ||
      !listEquals(bookmarks, old.bookmarks) ||
      history != old.history ||
      markers != old.markers ||
      carrierCountdown != old.carrierCountdown ||
      nebulae != old.nebulae ||
      regions != old.regions ||
      !listEquals(controlBounds, old.controlBounds) ||
      current != old.current ||
      jump != old.jump ||
      selected != old.selected ||
      hovered != old.hovered;
}

/// Visual estimate only. The journal remains authoritative for the current
/// system and for the end of the jump, even if travel takes longer than usual.
final class GalaxyJump extends ValueNotifier<Duration> {
  GalaxyJump(this.origin, this.destination, super.value);

  final GalaxySystem origin;
  final GalaxySystem destination;
  static const _countdown = Duration(seconds: 5);
  static const _total = Duration(milliseconds: 18500);
  static final _flightSeconds =
      (_total - _countdown).inMicroseconds / Duration.microsecondsPerSecond;

  double get _secondsFromTakeoff =>
      (value - _countdown).inMicroseconds / Duration.microsecondsPerSecond;

  double get progress => (_secondsFromTakeoff / _flightSeconds).clamp(0.0, 1.0);

  GalaxyPoint get position =>
      interpolatePosition(origin.position, destination.position, progress);

  bool connects(GalaxyPoint a, GalaxyPoint b) =>
      a == origin.position && b == destination.position ||
      b == origin.position && a == destination.position;
}

/// Keep the moving arrows separate from the expensive labels and static paths.
class GalaxyJumpLine extends CustomPainter {
  GalaxyJumpLine(this.view, this.jump) : super(repaint: jump);

  final ViewProjection view;
  final GalaxyJump jump;

  @override
  void paint(Canvas canvas, Size size) {
    final ends = view.projectSegment(
      jump.origin.position,
      jump.destination.position,
    );
    if (ends == null) return;
    final (start, end) = ends;
    final delta = end - start;
    final length = delta.distance;
    const side = .75 * _arrowPitch;
    if (length < side || !length.isFinite) return;
    final direction = delta / length;
    final normal = Offset(-direction.dy, direction.dx) * (side / 2);

    // The arrows move only with the ship, so they stay put while it waits
    // at either end of the route and when the camera follows it.
    final marker = view.project(
      jump.position,
      clipViewport: false,
      clipDepth: false,
    );
    double along(Offset p) =>
        (p.dx - start.dx) * direction.dx + (p.dy - start.dy) * direction.dy;
    final anchor = marker == null
        ? (view.depth(jump.origin.position) > 0 ? length : 0.0)
        : along(marker).clamp(0.0, length);

    // Project the viewport onto the route. An endpoint clipped by the near
    // plane can lie millions of pixels off screen.
    final middle = along(size.center(Offset.zero));
    final extent = size.longestSide;
    final first = math.max(0.0, middle - extent - side);
    final last = math.min(length - side, middle + extent + side);
    final arrows = Path();
    for (
      var d = first + (anchor - first) % _arrowPitch;
      d <= last;
      d += _arrowPitch
    ) {
      final base = start + direction * d;
      final tip = base + direction * side;
      arrows
        ..moveTo(base.dx + normal.dx, base.dy + normal.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(base.dx - normal.dx, base.dy - normal.dy)
        ..close();
    }
    // Pulse once a second during countdown and while awaiting FSDJump.
    // Both transitions meet the steady flight at full brightness.
    final seconds = jump._secondsFromTakeoff;
    final pulseSeconds =
        seconds - seconds.clamp(0.0, GalaxyJump._flightSeconds);
    final opacity = .7 + .3 * math.cos(2 * math.pi * pulseSeconds);
    final fill = Paint()..color = galaxyPlayerColor.withValues(alpha: opacity);
    if (marker != null && (Offset.zero & size).contains(marker)) {
      // Keep the pulsing ring legible against the arrows.
      fill.shader = ui.Gradient.radial(
        marker,
        _markerDiameter,
        const [Color(0x004aa9ff), galaxyPlayerColor],
        const [.5, .85],
      );
    }
    canvas.drawPath(arrows, fill);
  }

  @override
  bool shouldRepaint(GalaxyJumpLine old) =>
      view != old.view || jump != old.jump;
}

/// A separate layer keeps the pulse from repainting the map between frames.
class GalaxyPositionMarker extends StatelessWidget {
  const GalaxyPositionMarker({
    super.key,
    required this.center,
    this.color = _selectionColor,
  });

  final Offset? center;
  final Color color;

  @override
  Widget build(final BuildContext context) {
    final point = center;
    if (point == null) return const SizedBox.shrink();
    return Positioned(
      left: point.dx - 48,
      top: point.dy - 48,
      width: 96,
      height: 96,
      child: IgnorePointer(child: RepaintBoundary(child: _Pulse(color))),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse(this.color);

  final Color color;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => CustomPaint(
    painter: _MarkerPainter(
      widget.color,
      _animation.isAnimating ? _animation : null,
    ),
  );
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.color, this.animation) : super(repaint: animation);

  final Color color;
  final Animation<double>? animation;

  @override
  void paint(final Canvas canvas, final Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..color = color;
    canvas.drawRect(
      Rect.fromCenter(center: center, width: 1, height: 1),
      paint,
    );
    paint.style = PaintingStyle.stroke;
    if (animation case final pulse?) {
      final t = const Cubic(0.16, 0.64, 0.48, 1).transform(pulse.value);
      final scale = 1 + t * 1.8;
      final opacity = 0.8 * (1 - t);
      paint
        ..color = color.withValues(alpha: 0.7 * opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * scale)
        ..strokeWidth = 5 * scale;
      canvas.drawCircle(center, 8.5 * scale, paint);
      paint
        ..color = color.withValues(alpha: 0.56 * opacity)
        ..maskFilter = null
        ..strokeWidth = 3 * scale;
      canvas.drawCircle(center, 8.5 * scale, paint);
    }
    paint
      ..color = color
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5)
      ..strokeWidth = 4;
    canvas.drawCircle(center, _markerRadius, paint);
    paint
      ..color = color
      ..maskFilter = null
      ..strokeWidth = _markerStroke;
    canvas.drawCircle(center, _markerRadius, paint);
  }

  @override
  bool shouldRepaint(final _MarkerPainter old) =>
      color != old.color || animation != old.animation;
}
