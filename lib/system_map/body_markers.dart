import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot;
import 'package:edna/player_journal/status.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:material_ui/material_ui.dart';

/// The commander's whereabouts and the game's navigation target, independent
/// of the body selected for inspection in E.D.N.A.
final class BodyMarkers {
  const BodyMarkers({this.current, this.destination, this.facilityId});

  final SystemBody? current;

  /// Fallback when the target facility has no visible marker at this zoom.
  final SystemBody? destination;
  final int? facilityId;

  factory BodyMarkers.forMap(
    SystemMap map,
    Status? status, {
    List<ConstructionDepot> sites = const [],
    CarrierState? carrier,
  }) {
    SystemBody? resolve(int? id, String? name) {
      if (id == null && name == null) return null;
      final owner = ringOwnerName(name);
      for (final body in map.bodies) {
        if (!body.countsForDiscovery) continue;
        if (owner == null && id != null && body.id != null) {
          if (body.id == id) return body;
        } else if (body.name == (owner ?? name)) {
          return body;
        }
      }
      return null;
    }

    final approach = map.approachedBody;
    final current = resolve(approach?.id, approach?.name);
    final live =
        status != null && status.online && !status.telepresenceMulticrew
        ? status
        : null;
    final target = live?.destination;
    // Body IDs are only unique within a system. A hyperspace target often
    // has the same body ID as the local arrival star.
    if (target == null ||
        target.system == null ||
        target.system != map.address) {
      return BodyMarkers(current: current);
    }
    // Destination.Body can be the host planet even for an orbital site.
    // Match the full destination name before using that ID.
    final name = target.name?.trim().toLowerCase();
    final callsign = carrier?.callsign?.toLowerCase();
    final facility = name == null
        ? null
        : [
            if (carrier != null &&
                carrier.orbit?.address == map.addressKey &&
                carrier.id != null &&
                callsign != null &&
                callsign.isNotEmpty &&
                (name == callsign || name.endsWith(' $callsign')))
              (id: carrier.id!, parent: carrier.orbit?.body),
            for (final s in map.stations)
              if (s.name.toLowerCase() == name)
                (id: s.marketId, parent: s.parentId),
            for (final s in sites)
              if (s.station?.toLowerCase() == name)
                (id: s.marketId, parent: s.parentId),
          ].singleOrNull;
    final destination = resolve(facility?.parent ?? target.body, target.name);
    return BodyMarkers(
      facilityId: facility?.id,
      current: current,
      destination: destination == current ? null : destination,
    );
  }

  bool get isEmpty =>
      current == null && destination == null && facilityId == null;
  bool marks(SystemBody body) => body == current || body == destination;
}

/// Paint in screen space so the pins stay legible through zoom and the
/// transition between the hierarchy and the projected orbits.
final class BodyMarkerPainter extends CustomPainter {
  BodyMarkerPainter(
    BodyMarkers markers,
    Map<SystemBody, Offset> centers, {
    Offset? facilityCenter,
  }) : _current = centers[markers.current],
       _destination = facilityCenter ?? centers[markers.destination];

  final Offset? _current;
  final Offset? _destination;

  static const _cyan = Color(0xFF43E8EE);
  static const _orange = Color(0xFFFFB61F);

  static final _pin = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(0, 0)
    ..lineTo(-16, -47)
    ..lineTo(0, -55)
    ..lineTo(16, -47)
    ..close()
    ..moveTo(0, -53)
    ..lineTo(-12.5, -47)
    ..lineTo(0, -41)
    ..lineTo(12.5, -47)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    // Keep even the pin's glow in screen space when a flyby projects its
    // anchor far outside the viewport.
    final visible = (Offset.zero & size).inflate(72);
    if (_destination case final center? when visible.contains(center)) {
      drawTarget(canvas, center);
    }
    if (_current case final center? when visible.contains(center)) {
      _draw(canvas, center, _cyan);
    }
  }

  static void drawTarget(Canvas canvas, Offset center, {double opacity = 1}) =>
      _draw(canvas, center, _orange.withValues(alpha: opacity));

  static void _draw(Canvas canvas, Offset center, Color color) {
    canvas.save();
    // Offset the tip in screen pixels before scaling the pin around it.
    canvas.translate(center.dx, center.dy - 5);
    canvas.scale(.75);
    final paint = Paint()
      ..color = color.withValues(alpha: .44 * color.a)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawPath(_pin, paint);
    paint
      ..color = color
      ..maskFilter = null;
    canvas.drawPath(_pin, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BodyMarkerPainter oldDelegate) =>
      _current != oldDelegate._current ||
      _destination != oldDelegate._destination;
}
