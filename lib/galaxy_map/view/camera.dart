import 'dart:math' as math;
import 'dart:ui';

import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

/// Galactic coordinates in light years, relative to Sol.
typedef GalaxyPoint = ({double x, double y, double z});

typedef GalaxyCameraPose = ({
  GalaxyPoint focus,
  double azimuth,
  double elevation,
  double distance,
});

extension GalaxyPosition on GalaxySystem {
  GalaxyPoint get position => (x: x, y: y, z: z);
}

/// Leave a short guide between a centred star and the grid, as in edmap.
GalaxyPoint systemFocus(final GalaxyPoint point) =>
    (x: point.x, y: point.y - 0.5, z: point.z);

GalaxyPoint interpolatePosition(GalaxyPoint a, GalaxyPoint b, double t) => (
  x: a.x + (b.x - a.x) * t,
  y: a.y + (b.y - a.y) * t,
  z: a.z + (b.z - a.z) * t,
);

/// Angular speed of the map's keyboard rotation in radians per second.
const galaxyKeyboardTurnRate = 1.0;

/// edmap's perspective camera. The orbit centre is also the origin of the
/// renderer's coordinate system, keeping the projection accurate far from Sol.
final class OrbitCamera extends ChangeNotifier {
  OrbitCamera({
    GalaxyPoint focus = (x: 0, y: 0, z: 0),
    GalaxyCameraPose? pose,
    this._options = const GalaxyMapOptions(),
    this.galacticBounds = true,
  }) : focus = pose?.focus ?? focus,
       _azimuth = pose?.azimuth ?? _defaultAzimuth,
       _elevation = pose?.elevation ?? _defaultElevation,
       _distance = pose?.distance ?? _defaultDistance;

  static const _defaultAzimuth = -math.pi / 15;
  static const _defaultElevation = 0.64;
  static const _defaultDistance = 24.0;

  /// The Orrery uses the same camera in kilometres around a local origin.
  final bool galacticBounds;

  /// Keep the eye outside the body being followed in a local view.
  double? minimumDistance;

  // Shift the projection, not the orbit pivot. Rotation and zoom then keep
  // the tracked body centred between the Orrery's controls.
  Offset _centerOffset = Offset.zero;
  Offset _center(Size size) => size.center(_centerOffset);

  // X and Z limits of the positioned systems in galaxy.db on 2026-12-13.
  static const _galaxyBounds = Rect.fromLTRB(
    -42213.8125,
    -23405.0,
    40503.8125,
    65630.15625,
  );
  GalaxyPoint focus;
  double _azimuth;
  double _elevation;
  double _distance;
  GalaxyCameraPose get pose => (
    focus: focus,
    azimuth: _azimuth,
    elevation: _elevation,
    distance: _distance,
  );
  double get elevation => _elevation;
  double get distance => _distance;
  GalaxyPoint? _followedFocus;
  bool get following => _followedFocus != null;
  GalaxyMapOptions _options;
  GalaxyMapOptions get options => _options;
  double get focalLength => 1 / math.tan(options.fieldOfView * math.pi / 360);
  double get starNear => options.starNear;
  double get starFar => options.starFar;

  void applyOptions(GalaxyMapOptions options, Size size) {
    if (_options == options) return;
    final lensChanged = _options.fieldOfView != options.fieldOfView;
    _options = options;
    if (lensChanged && galacticBounds) {
      final limit = _zoomOutDistance(size);
      if (_distance > limit ||
          targetPose.distance > limit ||
          (_wheel?.target ?? 0) > limit) {
        _wheel = null;
        _transition = null;
        _distance = math.min(_distance, limit);
      }
    }
    notifyListeners();
  }

  ({
    GalaxyCameraPose from,
    GalaxyCameraPose to,
    Offset startOffset,
    Offset endOffset,
  })?
  _transition;
  ({double target, double velocity})? _wheel;
  double _progress = 0;
  bool get centering => _transition != null;
  GalaxyCameraPose get targetPose => _transition?.to ?? pose;
  bool get animating => centering || _wheel != null;

  GalaxyPoint get _right => _rightAt(_azimuth);
  GalaxyPoint get _forward => _forwardAt(_azimuth, _elevation);
  GalaxyPoint get _up => _upAt(_azimuth, _elevation);

  GalaxyPoint get position {
    final forward = _forward;
    return (
      x: focus.x - forward.x * distance,
      y: focus.y - forward.y * distance,
      z: focus.z - forward.z * distance,
    );
  }

  /// Intersect a screen ray with the horizontal plane through the focus.
  GalaxyPoint? gridPoint(final Offset point, final Size size) {
    final scale = size.height * focalLength / 2;
    final center = _center(size);
    final horizontal = (point.dx - center.dx) / scale;
    final vertical = (center.dy - point.dy) / scale;
    final eye = position;
    final right = _right;
    final forward = _forward;
    final up = _up;
    final depth = (focus.y - eye.y) / (forward.y + up.y * vertical);
    if (!depth.isFinite || depth <= 0) return null;
    return (
      x: eye.x + depth * (forward.x + right.x * horizontal + up.x * vertical),
      y: focus.y,
      z: eye.z + depth * (forward.z + right.z * horizontal + up.z * vertical),
    );
  }

  void overview(final Size size) {
    _followedFocus = null;
    _transition = null;
    _wheel = null;
    focus = (x: 15, y: 0, z: 25895);
    _azimuth = 0;
    _elevation = 1.53;
    _distance = _zoomOutDistance(size);
    notifyListeners();
  }

  /// Centre on [target] and optionally keep it as the focus during rotation
  /// and zoom. Relocating the camera manually releases the followed focus.
  void centerOn(
    final GalaxyPoint target, {
    final bool animate = true,
    final bool follow = false,
  }) {
    if (follow || target != _followedFocus) {
      _followedFocus = follow ? target : null;
    }
    _moveTo((
      focus: target,
      azimuth: _azimuth,
      elevation: _elevation,
      distance: _distance,
    ), animate);
  }

  /// Follow a moving position without restarting a zoom or camera transition.
  void updateFollow(GalaxyPoint target) {
    final previous = _followedFocus;
    if (previous == null || previous == target) return;
    _followedFocus = target;
    if (_transition case final move?) {
      GalaxyCameraPose retarget(GalaxyCameraPose pose) => (
        focus: target,
        azimuth: pose.azimuth,
        elevation: pose.elevation,
        distance: pose.distance,
      );
      // Only a flight to the player has a distinct starting focus.
      _transition = (
        from: move.from.focus == previous ? retarget(move.from) : move.from,
        to: retarget(move.to),
        startOffset: move.startOffset,
        endOffset: move.endOffset,
      );
    }
    if (focus == previous || _transition == null) {
      focus = target;
      notifyListeners();
    }
  }

  /// Measure the same perspective fit as [fitSphere] without moving the camera.
  ({Rect? area, double distance}) sphereFit(
    double radius,
    Size size, {
    EdgeInsets? padding,
    double? diameter,
  }) {
    var area = padding?.deflateRect(Offset.zero & size);
    if (area != null && (area.width < 1 || area.height < 1)) area = null;
    final pixels = diameter ?? area?.shortestSide ?? size.shortestSide * .82;
    final scale = size.height * focalLength / pixels;
    return (area: area, distance: radius * math.sqrt(1 + scale * scale));
  }

  /// Fit a sphere inside [padding] in logical pixels. An explicit [diameter]
  /// changes the zoom while keeping the same centre between overlays.
  /// If known, [extent] gives tighter bounds along each side of the frustum.
  void fitSphere(
    GalaxyPoint center,
    double radius,
    Size size, {
    required double azimuth,
    required double elevation,
    required bool animate,
    EdgeInsets? padding,
    double? diameter,
    double Function(GalaxyPoint direction)? extent,
  }) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final fit = sphereFit(radius, size, padding: padding, diameter: diameter);
    final area = fit.area;
    var distance = fit.distance;
    if (diameter == null && extent != null && area != null) {
      final focal = size.height * focalLength;
      // For each edge, solve |x| * focal / width <= depth + distance
      // (and similarly for y). Keep the pivot at the centre of the frame.
      final forward = _forwardAt(azimuth, elevation);
      double fit(GalaxyPoint axis, double factor) {
        final normal = (
          x: factor * axis.x - forward.x,
          y: factor * axis.y - forward.y,
          z: factor * axis.z - forward.z,
        );
        return extent(normal);
      }

      final right = _rightAt(azimuth);
      final up = _upAt(azimuth, elevation);
      final requiredDistance = [
        fit(right, focal / area.width),
        fit(right, -focal / area.width),
        fit(up, focal / area.height),
        fit(up, -focal / area.height),
      ].reduce(math.max);
      if (requiredDistance > 0) distance = math.min(distance, requiredDistance);
    }
    _followedFocus = null;
    _moveTo(
      (
        focus: center,
        azimuth: azimuth,
        elevation: elevation,
        distance: distance,
      ),
      animate,
      centerOffset: (area ?? bounds).center - bounds.center,
    );
  }

  double _zoomOutDistance(final Size size) {
    final usableSide = math.max(1.0, size.shortestSide - 20.0);
    final scale = size.height * focalLength / 2;
    return math.max(5.0, _galaxyBounds.longestSide * scale / usableSide);
  }

  /// Fit the galactic plane in the viewport's shorter dimension, with
  /// 10 logical pixels on each side. Rotation and zoom keep the orbit centre.
  void topView(final Size size, {final bool animate = true}) =>
      _orient(0, math.pi / 2, _zoomOutDistance(size), animate);

  void resetView({final bool animate = true}) =>
      _orient(_defaultAzimuth, _defaultElevation, _defaultDistance, animate);

  void lookDown({final bool animate = true}) =>
      _orient(0, math.pi / 2, _distance, animate);

  /// Frame every supplied waypoint in [area], which is in viewport pixels.
  /// Prefer the view from the side that faces [lookTowards] when supplied.
  void fitRoute(
    final Size size,
    final Rect area,
    final List<GalaxyPoint> points, {
    final GalaxyPoint? lookTowards,
    final bool animate = true,
  }) {
    if (points.length < 2 || area.isEmpty) return;

    // The pair of farthest-apart waypoints provides the viewing direction.
    // The screen-space centre and distance are fitted using all waypoints.
    var chord = (x: 0.0, y: 0.0, z: 0.0);
    var midpoint = points.first;
    var longest = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      for (var j = i + 1; j < points.length; j++) {
        final span = points[j] - points[i];
        final length = span.dot(span);
        if (length > longest) {
          longest = length;
          chord = span;
          midpoint = interpolatePosition(points[i], points[j], .5);
        }
      }
    }
    final horizontal = math.sqrt(chord.x * chord.x + chord.z * chord.z);
    final portrait = area.height > area.width;
    final sign = portrait && chord.y < 0 ? -1 : 1;
    final heading = math.atan2(sign * chord.z, sign * chord.x);
    var yaw = portrait ? heading - math.pi / 2 : heading;
    var pitch = portrait
        ? math.atan2(horizontal, chord.y.abs())
        : math.atan2(horizontal, horizontal * 0.65 + chord.y.abs());
    if (lookTowards != null) {
      final direction = lookTowards - midpoint;
      if (horizontal == 0) {
        // A vertical route can be framed equally well at any azimuth.
        yaw = math.atan2(-direction.x, direction.z);
      } else if (_forwardAt(yaw, 0).dot(direction) < 0) {
        yaw += math.pi;
        // In portrait, keep a sloping route broadside from the opposite view.
        if (portrait && chord.y != 0) pitch = -pitch;
      }
    }
    final right = _rightAt(yaw);
    final up = _upAt(yaw, pitch);
    final forward = _forwardAt(yaw, pitch);
    final origin = points.first;
    final scale = size.height * focalLength / 2;
    final left = (area.left - size.width / 2) / scale;
    final rightEdge = (area.right - size.width / 2) / scale;
    final bottom = (size.height / 2 - area.bottom) / scale;
    final top = (size.height / 2 - area.top) / scale;

    // For a point (x, y, z) in camera axes, screen X is proportional to
    // (x - eyeX) / (z - eyeZ). Each edge bounds eyeX or eyeY. Pull the
    // camera back just until those intervals overlap for every waypoint.
    var maxLeft = double.negativeInfinity, minRight = double.infinity;
    var maxBottom = double.negativeInfinity, minTop = double.infinity;
    var nearDepth = double.infinity, farDepth = double.negativeInfinity;
    for (final point in points) {
      final offset = point - origin;
      final x = right.dot(offset), y = up.dot(offset), z = forward.dot(offset);
      maxLeft = math.max(maxLeft, x - rightEdge * z);
      minRight = math.min(minRight, x - left * z);
      maxBottom = math.max(maxBottom, y - top * z);
      minTop = math.min(minTop, y - bottom * z);
      nearDepth = math.min(nearDepth, z);
      farDepth = math.max(farDepth, z);
    }
    final focusDepth = (nearDepth + farDepth) / 2;
    final frontClearance = math.max(5.0, (farDepth - nearDepth) * 0.01);
    final eyeDepth = [
      (minRight - maxLeft) / (rightEdge - left),
      (minTop - maxBottom) / (top - bottom),
      nearDepth - frontClearance,
    ].reduce(math.min);
    final eyeX = (maxLeft + minRight + (rightEdge + left) * eyeDepth) / 2;
    final eyeY = (maxBottom + minTop + (top + bottom) * eyeDepth) / 2;
    _followedFocus = null;
    _moveTo((
      focus: (
        x: origin.x + right.x * eyeX + up.x * eyeY + forward.x * focusDepth,
        y: origin.y + right.y * eyeX + up.y * eyeY + forward.y * focusDepth,
        z: origin.z + right.z * eyeX + up.z * eyeY + forward.z * focusDepth,
      ),
      azimuth: yaw,
      elevation: pitch,
      distance: focusDepth - eyeDepth,
    ), animate);
  }

  void _orient(
    final double yaw,
    final double pitch,
    final double distance,
    final bool animate,
  ) => _moveTo((
    focus: _followedFocus ?? focus,
    azimuth: yaw,
    elevation: pitch,
    distance: distance,
  ), animate);

  void _moveTo(
    final GalaxyCameraPose target,
    final bool animate, {
    Offset? centerOffset,
  }) {
    _wheel = null;
    final from = pose;
    final turn =
        (target.azimuth - from.azimuth + math.pi) % (2 * math.pi) - math.pi;
    final to = (
      focus: target.focus,
      azimuth: from.azimuth + turn,
      elevation: target.elevation,
      distance: target.distance,
    );
    final endOffset = centerOffset ?? _centerOffset;
    // Consecutive scans may leave the fitted bounds unchanged. Do not
    // restart the easing curve while the camera is already headed there.
    if (animate &&
        centerOffset != null &&
        _transition?.to == to &&
        _transition?.endOffset == endOffset) {
      return;
    }
    if (animate && (to != from || endOffset != _centerOffset)) {
      _transition = (
        from: from,
        to: to,
        startOffset: _centerOffset,
        endOffset: endOffset,
      );
    } else {
      _transition = null;
      _applyPose(to);
      _centerOffset = endOffset;
    }
    _progress = 0;
    notifyListeners();
  }

  void _applyPose(final GalaxyCameraPose pose) {
    focus = pose.focus;
    _azimuth = pose.azimuth;
    _elevation = pose.elevation;
    _distance = pose.distance;
  }

  /// Advance a wheel gesture or the half-second flight to a new camera pose.
  void advanceFocus(final double seconds) {
    if (_wheel case final wheel?) {
      if (seconds <= 0) return;
      // Critically damped motion in log distance keeps the same feel at all
      // scales. The exact solution works even when rendering skips a frame.
      final t = seconds * 48;
      final decay = math.exp(-t);
      final gap = math.log(wheel.target / _distance);
      final step = (gap - wheel.velocity) * t;
      final remaining = (gap + step) * decay;
      if (remaining.abs() < .00005) {
        _distance = wheel.target;
        _wheel = null;
      } else {
        _distance = wheel.target * math.exp(-remaining);
        _wheel = (
          target: wheel.target,
          velocity: (wheel.velocity + step) * decay,
        );
      }
      notifyListeners();
      return;
    }
    final transition = _transition;
    if (transition == null) return;
    _progress += seconds / 0.5;
    if (_progress >= 1) {
      _applyPose(transition.to);
      _centerOffset = transition.endOffset;
      _transition = null;
    } else {
      final (:from, :to, :startOffset, :endOffset) = transition;
      // Reach cruising speed early and spend more of the flight braking.
      // Keep orientation-only changes and the Orrery's orbital zoom symmetric.
      final t = galacticBounds && from.focus != to.focus
          ? Curves.fastOutSlowIn.transform(_progress)
          : _progress * _progress * (3 - 2 * _progress);
      _centerOffset = Offset.lerp(startOffset, endOffset, t)!;
      final distance = from.distance == to.distance
          ? from.distance
          : from.distance * math.pow(to.distance / from.distance, t);
      // When diving from a stellar orbit to its moons, translate in step
      // with the exponential zoom so the target stays on screen.
      final pan = !galacticBounds && from.distance != to.distance
          ? (distance - from.distance) / (to.distance - from.distance)
          : t;
      double lerp(double a, double b, double fraction) =>
          a + (b - a) * fraction;
      _applyPose((
        focus: interpolatePosition(from.focus, to.focus, pan),
        azimuth: lerp(from.azimuth, to.azimuth, t),
        elevation: lerp(from.elevation, to.elevation, t),
        distance: distance,
      ));
    }
    notifyListeners();
  }

  void zoom(
    final double factor,
    final Size size, {
    final bool animate = false,
  }) {
    // Each detent applies to the destination, including events in one frame.
    final previous = _wheel;
    final base = animate ? previous?.target ?? _distance : _distance;
    // A fitted planetary nebula can be much smaller than the normal zoom
    // limit. Keep the next wheel step continuous during such close-ups.
    final minimum = minimumDistance ?? (base < 5 ? .05 : 5.0);
    final distance = (base * factor).clamp(
      minimum,
      galacticBounds ? _zoomOutDistance(size) : 1e15,
    );
    if (distance == _distance && !animating) return;
    _transition = null;
    focus = _followedFocus ?? focus;
    if (animate && distance != _distance) {
      // Preserve momentum without overshooting a closer or reversed target.
      final gap = math.log(distance / _distance);
      final speed = (previous?.velocity ?? 0.0).clamp(
        math.min(0.0, gap),
        math.max(0.0, gap),
      );
      _wheel = (target: distance, velocity: speed.toDouble());
      if (previous != null) return;
    } else {
      _wheel = null;
      _distance = distance;
    }
    notifyListeners();
  }

  void rotate(final double azimuth, final double elevation) {
    _transition = null;
    focus = _followedFocus ?? focus;
    _azimuth += azimuth;
    _elevation = (_elevation + elevation).clamp(-1.54, 1.54);
    notifyListeners();
  }

  /// Pan relative to camera yaw and move vertically along galactic Y.
  void move(final double right, final double forward, final double up) {
    final cos = math.cos(_azimuth);
    final sin = math.sin(_azimuth);
    final x = focus.x + right * cos - forward * sin;
    final y = focus.y + up;
    final z = focus.z + right * sin + forward * cos;
    final target = galacticBounds
        ? (
            x: x.clamp(-49985.0, 50015.0),
            y: y.clamp(-40985.0, 40925.0),
            z: z.clamp(-24105.0, 75895.0),
          )
        : (x: x, y: y, z: z);
    if (target == focus) return;
    _followedFocus = null;
    _transition = null;
    focus = target;
    notifyListeners();
  }

  ViewProjection view(final Size size) => ViewProjection._(this, size);
}

GalaxyPoint _rightAt(final double azimuth) =>
    (x: math.cos(azimuth), y: 0, z: math.sin(azimuth));

GalaxyPoint _forwardAt(final double azimuth, final double elevation) => (
  x: -math.sin(azimuth) * math.cos(elevation),
  y: -math.sin(elevation),
  z: math.cos(azimuth) * math.cos(elevation),
);

GalaxyPoint _upAt(final double azimuth, final double elevation) => (
  x: -math.sin(azimuth) * math.sin(elevation),
  y: math.cos(elevation),
  z: math.cos(azimuth) * math.sin(elevation),
);

extension on GalaxyPoint {
  GalaxyPoint operator -(final GalaxyPoint other) =>
      (x: x - other.x, y: y - other.y, z: z - other.z);

  double dot(final GalaxyPoint other) =>
      x * other.x + y * other.y + z * other.z;
}

/// An immutable snapshot for drawing, hit testing and data requests.
final class ViewProjection {
  ViewProjection._(final OrbitCamera camera, this.size)
    : focus = camera.focus,
      center = camera._center(size),
      options = camera.options,
      distance = camera.distance,
      elevation = camera.elevation,
      focalLength = camera.focalLength,
      frustum = StarFrustum._(camera, size.aspectRatio) {
    final right = frustum._right;
    final up = frustum._up;
    final forward = frustum._forward;
    final near = _near;
    final far = distance + 220000;
    final scale = (far + near) / (far - near);
    final horizontal = focalLength / size.aspectRatio;
    // Column-major, with OpenGL clip coordinates as used by edmap.
    matrix = Float32List.fromList([
      right.x * horizontal,
      up.x * focalLength,
      forward.x * scale,
      forward.x,
      0,
      up.y * focalLength,
      forward.y * scale,
      forward.y,
      right.z * horizontal,
      up.z * focalLength,
      forward.z * scale,
      forward.z,
      0,
      0,
      distance * scale - 2 * far * near / (far - near),
      distance,
    ]);
  }

  final Size size;

  /// Screen position of the orbit pivot in logical pixels.
  final Offset center;

  final GalaxyMapOptions options;
  final GalaxyPoint focus;
  final double distance;
  final double elevation;
  final double focalLength;
  final StarFrustum frustum;
  late final Float32List matrix;

  double depth(final GalaxyPoint point) =>
      matrix[3] * (point.x - focus.x) +
      matrix[7] * (point.y - focus.y) +
      matrix[11] * (point.z - focus.z) +
      matrix[15];

  double get _near => math.max(0.025, distance * 0.0007);

  /// Clip a route segment at the near plane, even if a star is behind us.
  (Offset, Offset)? projectSegment(GalaxyPoint a, GalaxyPoint b) {
    final near = _near;
    final da = depth(a), db = depth(b);
    if (da < near && db < near) return null;
    if (da < near) a = interpolatePosition(a, b, (near - da) / (db - da));
    if (db < near) b = interpolatePosition(b, a, (near - db) / (da - db));
    final from = project(a, clipViewport: false, clipDepth: false);
    final to = project(b, clipViewport: false, clipDepth: false);
    return from != null && to != null ? (from, to) : null;
  }

  Offset? project(
    final GalaxyPoint point, {
    final bool clipViewport = true,
    final bool clipDepth = true,
  }) {
    final w = depth(point);
    if (w <= 0) return null;
    final x = point.x - focus.x;
    final y = point.y - focus.y;
    final z = point.z - focus.z;
    double row(final int i) =>
        matrix[i] * x + matrix[i + 4] * y + matrix[i + 8] * z + matrix[i + 12];
    if (clipDepth && row(2).abs() > w) return null;
    final dx = center.dx + row(0) / w * size.width / 2;
    final dy = center.dy - row(1) / w * size.height / 2;
    if (clipViewport &&
        (dx < 0 || dy < 0 || dx > size.width || dy > size.height)) {
      return null;
    }
    return Offset(dx, dy);
  }
}

/// The shallow volume that supplies individual systems. The selected star and
/// the overview use the full depth range of the projection.
final class StarFrustum {
  StarFrustum._(final OrbitCamera camera, final double aspect)
    : eye = camera.position,
      _right = camera._right,
      _up = camera._up,
      _forward = camera._forward,
      _horizontal = aspect / camera.focalLength,
      _vertical = 1 / camera.focalLength,
      near = camera.starNear,
      far = camera.starFar;

  final GalaxyPoint eye;
  final GalaxyPoint _right;
  final GalaxyPoint _up;
  final GalaxyPoint _forward;
  final double _horizontal;
  final double _vertical;
  final double near;
  final double far;
  static const _epsilon = 1e-9;

  /// The extremes across the four corners of each clipping plane.
  GalaxyPoint _corner(final bool maximum) {
    double extent(final double forward, final double right, final double up) {
      final span = right.abs() * _horizontal + up.abs() * _vertical;
      if (maximum) {
        return math.max((forward + span) * near, (forward + span) * far);
      }
      return math.min((forward - span) * near, (forward - span) * far);
    }

    return (
      x: eye.x + extent(_forward.x, _right.x, _up.x),
      y: eye.y + extent(_forward.y, _right.y, _up.y),
      z: eye.z + extent(_forward.z, _right.z, _up.z),
    );
  }

  late final GalaxyPoint low = _corner(false);
  late final GalaxyPoint high = _corner(true);

  /// Reject a cell when its furthest corner lies outside any clipping plane.
  bool intersects(final GalaxyPoint low, final GalaxyPoint high) {
    bool inside(
      final double x,
      final double y,
      final double z,
      final double offset,
    ) =>
        x * ((x >= 0 ? high.x : low.x) - eye.x) +
            y * ((y >= 0 ? high.y : low.y) - eye.y) +
            z * ((z >= 0 ? high.z : low.z) - eye.z) +
            offset >=
        -_epsilon;
    bool side(final GalaxyPoint axis, final double slope, final int sign) =>
        inside(
          _forward.x * slope + sign * axis.x,
          _forward.y * slope + sign * axis.y,
          _forward.z * slope + sign * axis.z,
          0,
        );

    return inside(_forward.x, _forward.y, _forward.z, -near) &&
        inside(-_forward.x, -_forward.y, -_forward.z, far) &&
        side(_right, _horizontal, 1) &&
        side(_right, _horizontal, -1) &&
        side(_up, _vertical, 1) &&
        side(_up, _vertical, -1);
  }

  bool contains(final double x, final double y, final double z) {
    final dx = x - eye.x;
    final dy = y - eye.y;
    final dz = z - eye.z;
    final depth = dx * _forward.x + dy * _forward.y + dz * _forward.z;
    return depth >= near - _epsilon &&
        depth <= far + _epsilon &&
        (dx * _right.x + dz * _right.z).abs() <=
            depth * _horizontal + _epsilon &&
        (dx * _up.x + dy * _up.y + dz * _up.z).abs() <=
            depth * _vertical + _epsilon;
  }
}
