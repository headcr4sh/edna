import 'dart:math' as math;

import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/system_body.dart';

/// The ordered parent chains also locate ScanBaryCentre events, which have
/// orbital elements but no Parents field of their own.
final class OrreryModel {
  OrreryModel(SystemMap map) {
    final tree = BodyTree.orbital(
      map.bodies.where(
        (b) => b.countsForDiscovery || b.kind == BodyKind.barycentre,
      ),
      system: map.name,
      predictMissing: false,
    );
    for (final root in tree.roots) {
      final node = OrreryNode._(root, null, OrbitAxes.reference);
      if (node.descendants.any((n) => n.visible)) roots.add(node);
    }
    // A disconnected component can be inspected in its own local frame.
    // Prefer the main star's component when opening the system.
    for (final root in roots) {
      for (final member in root.descendants) {
        if (member.isBarycentre) barycentres.add(member);
        if (!member.visible) continue;
        bodies.add(member);
        if (member.body.isMainStar) primary = root;
      }
    }
    primary ??= roots.firstOrNull;
    if (primary?.span == 0) {
      for (final member in bodies.followedBy(barycentres)) {
        if (member.frame.span > primary!.span) primary = member.frame;
      }
    }
  }

  final List<OrreryNode> roots = [];
  final List<OrreryNode> bodies = [];

  /// Includes centres identified only by their members' parent chains.
  final List<OrreryNode> barycentres = [];
  OrreryNode? primary;

  OrreryNode? match(SystemBody? previous) {
    if (previous == null) return null;
    final nodes = previous.kind == BodyKind.barycentre ? barycentres : bodies;
    return nodes
        .where(
          (n) =>
              n.body.kind == previous.kind &&
              (previous.id != null
                  ? n.body.id == previous.id
                  : n.body.name == previous.name),
        )
        .firstOrNull;
  }
}

/// One orbital frame. The axes of a satellite are relative to its parent's
/// equator. A barycentre has no axial tilt or visible disc.
final class OrreryNode {
  OrreryNode._(BodyNode node, this.parent, OrbitAxes reference)
    : body = node.body,
      visible = !node.placeholder && node.body.countsForDiscovery,
      orbit = parent == null
          ? null
          : KeplerOrbit.fromBody(
              node.body,
              parent: reference,
              allowMissingNode: true,
            ) {
    final axes = orbit?.axes ?? OrbitAxes.reference;
    final tilt = body.axialTilt;
    final equator = tilt != null && tilt.isFinite ? axes.tilt(tilt) : axes;
    // Both binary members orbit in the barycentre's frame. Wider orbits
    // around that same centre use the orientation of its first member,
    // but do not inherit that member's displacement.
    final binary = body.kind == BodyKind.barycentre
        ? _binaryReference(node.children, equator)
        : null;
    for (final child in node.children) {
      final wider =
          binary != null &&
          (child.body.orbitalPeriodDays ?? 0) >
              binary.period * _periodTolerance;
      children.add(OrreryNode._(child, this, wider ? binary.axes : equator));
    }
  }

  // The periods of the two binary members can differ in the last digits
  // after conversion to catalogue days.
  static const _periodTolerance = 1.000001;

  static ({double period, OrbitAxes axes})? _binaryReference(
    List<BodyNode> children,
    OrbitAxes reference,
  ) {
    SystemBody? first;
    for (final node in children) {
      if (node.body.kind == BodyKind.planet) continue;
      final period = node.body.orbitalPeriodDays;
      if (period == null || period <= 0 || !period.isFinite) continue;
      if (first == null ||
          period * _periodTolerance < first.orbitalPeriodDays! ||
          (period <= first.orbitalPeriodDays! * _periodTolerance &&
              (node.body.id ?? 0) < (first.id ?? 0))) {
        first = node.body;
      }
    }
    if (first == null) return null;
    final orbit = KeplerOrbit.fromBody(
      first,
      parent: reference,
      allowMissingNode: true,
    );
    return orbit == null
        ? null
        : (period: first.orbitalPeriodDays!, axes: orbit.axes);
  }

  final SystemBody body;
  final bool visible;
  bool get isBarycentre => body.kind == BodyKind.barycentre;
  final OrreryNode? parent;
  final KeplerOrbit? orbit;
  final List<OrreryNode> children = [];

  Iterable<OrreryNode> get descendants sync* {
    yield this;
    for (final child in children) {
      yield* child.descendants;
    }
  }

  /// The highest ancestor for which the full chain of offsets is known.
  OrreryNode get frame => orbit?.timed == true ? parent!.frame : this;

  double get _radius {
    final radius = body.physicalRadiusKm;
    return radius != null && radius.isFinite && radius > 0 ? radius : 0;
  }

  /// Bound all the paths and discs that can be drawn relative to this body.
  late final double span = children.fold<double>(0, (radius, child) {
    final path = child.orbit;
    if (path == null) return radius;
    return math.max(
      radius,
      path.a * (1 + path.e) +
          (path.timed ? math.max(child.span, child._radius) : 0),
    );
  });

  /// A timed body can be followed even without satellites. An undated leaf
  /// has only a path to focus on, relative to its parent.
  OrreryNode get focus => orbit?.timed == false && span == 0 ? parent! : this;

  /// Keep the usual orbital scale when centring a leaf. A barycentre frames
  /// just its binary, even with much wider circumbinary planets.
  double get focusSpan =>
      _binarySpan ?? (span > 0 ? math.max(span, _radius) : orbitSpan);

  late final double? _binarySpan = _innerPairSpan();

  double? _innerPairSpan() {
    if (!isBarycentre) return null;
    OrreryNode? inner;
    var shortest = double.infinity;
    for (final member in children) {
      final period = member.body.orbitalPeriodDays;
      if (member.orbit != null &&
          period != null &&
          period > 0 &&
          period < shortest) {
        inner = member;
        shortest = period;
      }
    }
    return inner?.orbitSpan;
  }

  /// Include the surface of a close companion, or the inner pair when the
  /// companion is itself a binary. Wider satellites are framed separately.
  double get _envelope {
    final path = orbit!;
    return path.a * (1 + path.e) + (path.timed ? _binarySpan ?? _radius : 0);
  }

  /// Frame both halves of a binary, without zooming out to any wider
  /// circumbinary orbits around the same point.
  double get orbitSpan {
    if (orbit == null) return 0;
    var radius = _envelope;
    final period = body.orbitalPeriodDays;
    if (parent?.isBarycentre == true && period != null && period > 0) {
      for (final other in parent!.children) {
        final sibling = other.orbit;
        final otherPeriod = other.body.orbitalPeriodDays;
        if (sibling != null &&
            otherPeriod != null &&
            otherPeriod <= period * _periodTolerance &&
            period <= otherPeriod * _periodTolerance) {
          radius = math.max(radius, other._envelope);
        }
      }
    }
    return radius;
  }

  /// Only dated measurements yield positions. Orbit-only children appear
  /// in [children] for the renderer but are never placed at an invented phase.
  Map<OrreryNode, OrbitPoint> positions(DateTime time) {
    final result = <OrreryNode, OrbitPoint>{};
    void visit(OrreryNode node, OrbitPoint center) {
      result[node] = center;
      for (final child in node.children) {
        final offset = child.orbit?.position(time);
        if (offset != null) visit(child, center + offset);
      }
    }

    visit(this, orbitOrigin);
    return result;
  }
}
