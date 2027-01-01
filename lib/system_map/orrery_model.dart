import 'dart:math' as math;

import 'package:edna/system_map/body_tree.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/system_body.dart';

/// The ordered parent chains also locate ScanBaryCentre events, which have
/// orbital elements but no Parents field of their own.
final class OrreryModel {
  /// Only the visualisation may assign a phase to an undated catalogue
  /// orbit. Survey routes and surface lighting require measured positions.
  OrreryModel.forDisplay(SystemMap map)
    : this._(map, map.addressKey ?? map.name);

  OrreryModel(SystemMap map) : this._(map, null);

  OrreryModel._(SystemMap map, String? system) {
    final tree = BodyTree.orbital(
      map.bodies.where(
        (b) => b.countsForDiscovery || b.kind == BodyKind.barycentre,
      ),
      system: map.name,
      predictMissing: false,
    );
    for (final root in tree.roots) {
      final node = OrreryNode._(root, null, OrbitAxes.reference, system);
      if (node.descendants.any((n) => n.visible)) roots.add(node);
    }
    // A disconnected component can be inspected in its own local frame.
    // Prefer the main star's component when opening the system.
    for (final root in roots) {
      for (final member in root.descendants) {
        if (member.isBarycentre) barycentres.add(member);
        if (!member.visible) continue;
        bodies.add(member);
        if (member.body.isMainStar) {
          primary = system == null ? root : member.frame;
        }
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

  /// Present the widest drawable orbit as face-on as the fixed elevation
  /// allows. An undated orbit is visible if its parent's position is known.
  double get overviewAzimuth {
    KeplerOrbit? widest;
    for (final node in bodies.followedBy(barycentres)) {
      final path = node.orbit;
      if (path == null || node.parent?.frame != primary) continue;
      if (widest == null || path.a > widest.a) widest = path;
    }
    final normal = widest?.normal;
    if (normal == null || normal.y.abs() >= 1 - 1e-12) return -.32;
    // The camera is above the grid. Align its X/Z offset with the upward
    // plane normal, including for retrograde orbits.
    final up = normal.y < -1e-12 ? normal * -1 : normal;
    return math.atan2(up.x, -up.z);
  }

  OrreryNode? match(SystemBody? previous) {
    if (previous == null) return null;
    final nodes = previous.kind == BodyKind.barycentre ? barycentres : bodies;
    return nodes.where((node) => previous.sameBody(node.body)).firstOrNull;
  }
}

/// One orbital frame. The axes of a satellite are relative to its parent's
/// equator. A barycentre has no axial tilt or visible disc.
final class OrreryNode {
  OrreryNode._(
    BodyNode node,
    this.parent,
    OrbitAxes reference,
    String? system, [
    SystemBody? partner,
  ]) : body = node.body,
       visible = !node.placeholder && node.body.countsForDiscovery,
       orbit = parent == null
           ? null
           : KeplerOrbit.fromBody(
               node.body,
               parent: reference,
               allowMissingNode: true,
               preview: system != null && node.body.knownToEdsm
                   ? (system: system, source: partner ?? node.body)
                   : null,
             ) {
    final axes = orbit?.axes ?? OrbitAxes.reference;
    final tilt = body.axialTilt;
    equator = tilt != null && tilt.isFinite ? axes.tilt(tilt) : axes;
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
      children.add(
        OrreryNode._(
          child,
          this,
          wider ? binary.axes : equator,
          system,
          system != null && isBarycentre && child.body.knownToEdsm
              ? _phaseSource(child.body, node.children)
              : null,
        ),
      );
    }
  }

  // The periods of the two binary members can differ in the last digits
  // after conversion to catalogue days.
  static const _periodTolerance = 1.000001;

  // Binary members have opposite periapses but advance through the same
  // mean anomaly. Use a dated sibling when possible, else the lower ID.
  // Wider circumbinary planets must keep their own phase.
  static SystemBody? _phaseSource(SystemBody body, List<BodyNode> siblings) {
    final period = body.orbitalPeriodDays;
    final angle = body.argumentOfPeriapsis;
    if (period == null || angle == null || body.anomalyEpoch != null) {
      return null;
    }
    for (final sibling in siblings) {
      final other = sibling.body;
      final p = other.orbitalPeriodDays;
      final w = other.argumentOfPeriapsis;
      if (p == null ||
          !p.isFinite ||
          p <= 0 ||
          w == null ||
          p > period * _periodTolerance ||
          period > p * _periodTolerance ||
          ((angle - w) % 360 - 180).abs() > .01) {
        continue;
      }
      if ((other.anomalyEpoch != null && other.meanAnomaly?.isFinite == true) ||
          (other.id ?? 0) < (body.id ?? 0)) {
        return other;
      }
    }
    return null;
  }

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

  /// The ring plane and reference frame for satellite orbits.
  late final OrbitAxes equator;
  late final StellarJets? jets = visible ? StellarJets.of(body) : null;
  Pulsar? get pulsar => switch (jets) {
    final Pulsar star => star,
    _ => null,
  };
  late final double outerRingRadiusKm = body.rings.fold<double>(
    0,
    (radius, ring) =>
        ring.hasDimensions ? math.max(radius, ring.outerRadiusKm!) : radius,
  );

  Iterable<OrreryNode> get descendants sync* {
    yield this;
    for (final child in children) {
      yield* child.descendants;
    }
  }

  /// The highest ancestor for which the full chain of offsets can be drawn.
  OrreryNode get frame => orbit?.canPosition == true ? parent!.frame : this;

  double get _radius {
    final radius = body.physicalRadiusKm;
    return radius != null && radius.isFinite && radius > 0 ? radius : 0;
  }

  /// Bound all the paths, rings and discs drawn relative to this body.
  late final double span = children.fold<double>(
    math.max(outerRingRadiusKm, pulsar?.extentKm ?? 0.0),
    (radius, child) {
      final path = child.orbit;
      if (path == null) return radius;
      return math.max(
        radius,
        path.a * (1 + path.e) +
            (path.canPosition ? math.max(child.span, child._radius) : 0),
      );
    },
  );

  /// Maximum dot product with a frustum plane normal over every phase.
  /// An ellipse projects to an interval about its centre, displaced from
  /// the focus by -ae. Add the satellite's own extent recursively so moon
  /// systems stay in frame even when the simulation clock is accelerated.
  double extent(OrbitPoint normal) {
    var result =
        math.max(_radius, pulsar?.extentKm ?? 0.0) *
        math.sqrt(normal.dot(normal));
    if (outerRingRadiusKm > 0) {
      final x = normal.dot(equator.p);
      final y = normal.dot(equator.q);
      result = math.max(result, outerRingRadiusKm * math.sqrt(x * x + y * y));
    }
    for (final child in children) {
      final path = child.orbit;
      if (path == null) continue;
      final x = path.a * normal.dot(path.p);
      final y = path.b * normal.dot(path.q);
      final far = math.sqrt(x * x + y * y) - path.e * x;
      result = math.max(
        result,
        far + (path.canPosition ? child.extent(normal) : 0),
      );
    }
    return result;
  }

  /// When only a path is known, frame it relative to its parent.
  OrreryNode get focus =>
      orbit?.canPosition == false && span == 0 ? parent! : this;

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

  /// Include the surface and rings of a close companion, or the inner pair
  /// when the companion is itself a binary. Frame wider satellites separately.
  double get _envelope {
    final path = orbit!;
    final size =
        _binarySpan ??
        math.max(_radius, math.max(outerRingRadiusKm, pulsar?.extentKm ?? 0.0));
    return path.a * (1 + path.e) + (path.canPosition ? size : 0);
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

  /// Positions relative to this frame, including its drawable satellites.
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
