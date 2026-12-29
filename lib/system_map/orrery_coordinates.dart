part of 'orrery_scene.dart';

/// A stationary cursor follows the rotating meridian. Keep this layer separate
/// so moving the mouse across one planet doesn't resubmit the 3D scene.
class _Coordinates extends CustomPainter {
  _Coordinates(this.scene, this.bodyHit, this.pointer)
    : super(repaint: Listenable.merge([pointer, scene.surfaceClock]));

  final OrreryScene scene;
  final _Symbol? bodyHit;
  final ValueNotifier<Offset?> pointer;

  @override
  void paint(Canvas canvas, Size size) {
    final cursor = pointer.value;
    if (cursor == null) return;
    final slot = bodyHit == null ? scene._facilityAt(cursor) : null;
    var host = bodyHit;
    if (host == null) {
      if (slot == null) return;
      for (final entry in scene._surfaceHosts.entries) {
        if (entry.value.contains(slot.marker)) {
          host = entry.key;
          break;
        }
      }
      if (host == null || host.node.body.landable != true) return;
    }
    final marker = slot?.marker;
    final node = host.node;
    const rad = math.pi / 180;
    final location = marker == null
        ? scene.surfaceCoordinates(node, cursor)
        : (latitude: marker.latitude * rad, longitude: marker.longitude * rad);
    if (location == null) return;
    final (:latitude, :longitude) = location;
    final axes = node.equator;
    final center = scene.positions[node]!;
    final radius = scene._radius(host);
    final eye = scene.view.frustum.eye - center;

    final turn = scene._rotation(node);
    final meridian = longitude + turn;
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    for (final front in scene._symbols.reversed) {
      if (front.depth >= host.depth) break;
      if (front.disc
          .visibleBounds(size)
          .overlaps(host.disc.visibleBounds(size))) {
        canvas.clipPath(
          Path.combine(
            PathOperation.difference,
            Path()..addRect(bounds),
            front.disc.silhouette(Offset.zero),
          ),
        );
      }
    }

    final equatorial =
        axes.p * math.sin(meridian) - axes.q * math.cos(meridian);
    final east = axes.p * math.cos(meridian) + axes.q * math.sin(meridian);
    final pole = axes.normal;

    // A point on a circle has normal base + x cos(t) + y sin(t). Its
    // horizon satisfies normal · eye = radius. Project only the visible
    // interval as exact conic arcs, independent of the zoom level.
    Path gridLine(bool parallel) {
      final base = parallel ? pole * math.sin(latitude) : orbitOrigin;
      final scale = parallel ? math.cos(latitude) : 1.0;
      final x = equatorial * scale, y = parallel ? east * scale : pole;
      final a = x.dot(eye), b = y.dot(eye);
      final amplitude = math.sqrt(a * a + b * b);
      final limit = radius - base.dot(eye);
      if (limit >= amplitude) return Path();
      final mid = math.atan2(b, a);
      final span = limit <= -amplitude ? math.pi : math.acos(limit / amplitude);
      final start = parallel ? mid - span : math.max(-math.pi / 2, mid - span);
      final end = parallel ? mid + span : math.min(math.pi / 2, mid + span);
      return OrreryPath.ellipse(
        scene.view,
        center + base * radius,
        x * radius,
        y * radius,
        start: start,
        end: end,
      ).path;
    }

    void line(bool parallel, Color colour) {
      final path = gridLine(parallel);
      final pen = Paint()..style = PaintingStyle.stroke;
      canvas.drawPath(
        path,
        pen
          ..color = const Color(0x73000000)
          ..strokeWidth = 2.5,
      );
      canvas.drawPath(
        path,
        pen
          ..color = colour
          ..strokeWidth = 1,
      );
    }

    const blue = Color(0xFF72E6FF), orange = Color(0xFFFFC078);
    line(true, blue);
    line(false, orange);
    canvas.restore();

    // Reserve room for a signed three-digit longitude even at the equator.
    TextPainter text(
      String value,
      Color color, {
      bool number = false,
      bool title = false,
    }) => TextPainter(
      text: TextSpan(
        text: value,
        style: number
            ? EdnaTheme.numbers(fontSize: EdnaTheme.fontLarge, color: color)
            : TextStyle(
                fontFamily: EdnaTheme.fontFamily,
                fontSize: title ? EdnaTheme.fontTitle : EdnaTheme.fontBody,
                fontWeight: FontWeight.bold,
                color: color,
              ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, size.width - 16));
    String degrees(double angle) =>
        '${(angle / rad).toStringAsFixed(3).padLeft(8)}°';
    final title =
        marker?.pin?.name ?? marker?.station?.name ?? marker?.site?.siteName;
    final name = title == null ? null : text(title, Colors.white, title: true);
    final rows = [
      (text(tr('Latitude'), blue), text(degrees(latitude), blue, number: true)),
      (
        text(tr('Longitude'), orange),
        text(degrees(longitude), orange, number: true),
      ),
    ];
    const gap = 4.0;
    var width = name?.width ?? 0.0;
    var height = name == null ? 0.0 : name.height + gap;
    for (final (label, value) in rows) {
      width = math.max(width, label.width + 12 + value.width);
      height += math.max(label.height, value.height) + gap;
    }
    height -= gap;
    final anchor = slot?.rect.center ?? cursor;
    final margin = slot == null ? 16.0 : slot.rect.width / 2 + 12;
    final x = anchor.dx + margin + width + 8 <= size.width
        ? anchor.dx + margin
        : math.max(8.0, anchor.dx - margin - width);
    final y = (anchor.dy - height / 2).clamp(
      6.0,
      math.max(6.0, size.height - height - 6),
    );
    canvas.save();
    canvas.translate(x, y.toDouble());
    canvas.scale(math.max(0.0, math.min(1.0, (size.width - 16) / width)));
    canvas.drawRect(
      Rect.fromLTWH(-6, -4, width + 12, height + 8),
      Paint()..color = const Color(0xB0000000),
    );
    var top = 0.0;
    if (name != null) {
      name.paint(canvas, Offset.zero);
      top += name.height + gap;
      name.dispose();
    }
    for (final (label, value) in rows) {
      final h = math.max(label.height, value.height);
      label.paint(canvas, Offset(0, top + (h - label.height) / 2));
      value.paint(
        canvas,
        Offset(width - value.width, top + (h - value.height) / 2),
      );
      top += h + gap;
      label.dispose();
      value.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Coordinates old) =>
      scene != old.scene || pointer != old.pointer;
}
