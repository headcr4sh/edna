import 'package:flutter/widgets.dart';

const mapPinOrange = 0xfff47b25;

/// The same cut-out carrier emblem in the pin and the layer legend.
final class FleetCarrierGlyph extends CustomPainter {
  const FleetCarrierGlyph({this.destination = false});

  final bool destination;

  static const _center = Offset(16, 17.5);
  static final _hull = Path()
    ..moveTo(13, 0)
    ..lineTo(19, 0)
    ..lineTo(31.5, 24)
    ..lineTo(24, 32)
    ..lineTo(19, 32)
    ..lineTo(17.5, 29)
    ..lineTo(14.5, 29)
    ..lineTo(13, 32)
    ..lineTo(8, 32)
    ..lineTo(0.5, 24)
    ..close();
  static final _shape = Path.from(_hull)
    ..fillType = PathFillType.evenOdd
    ..addOval(Rect.fromCircle(center: _center, radius: 8.6))
    ..addOval(Rect.fromCircle(center: _center, radius: 5.7))
    ..addRect(Rect.fromCenter(center: _center, width: 7.6, height: 2.4));

  // The destination has a four-stop route cut through the same hull.
  static final _destination = Path.combine(
    PathOperation.difference,
    _hull,
    Path()
      ..moveTo(15, 11.5)
      ..lineTo(17, 10.5)
      ..lineTo(24, 21)
      ..lineTo(13, 21)
      ..lineTo(9, 26.5)
      ..lineTo(7, 25.5)
      ..lineTo(12, 19)
      ..lineTo(20, 19)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(16, 11), radius: 2.7))
      ..addOval(Rect.fromCircle(center: const Offset(22, 20), radius: 2.7))
      ..addOval(Rect.fromCircle(center: const Offset(12.5, 20), radius: 2.7))
      ..addOval(Rect.fromCircle(center: const Offset(8, 26), radius: 2.7)),
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    canvas.drawPath(
      destination ? _destination : _shape,
      Paint()..color = const Color(mapPinOrange),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FleetCarrierGlyph oldDelegate) =>
      destination != oldDelegate.destination;
}

/// Both symbols share a tip five pixels above the star when they coincide.
final class MapPin {
  const MapPin.bookmark() : bookmarked = true, _glyph = null;
  const MapPin.fleet({required bool destination, required this.bookmarked})
    : _glyph = destination
          ? const FleetCarrierGlyph(destination: true)
          : const FleetCarrierGlyph();

  final bool bookmarked;
  final FleetCarrierGlyph? _glyph;
  bool get _shared => bookmarked && _glyph != null;
  double get width => _shared ? 42 : 26;

  Rect bounds(Offset star) =>
      Rect.fromLTWH(star.dx - width / 2, star.dy - 35, width, 30);

  void draw(Canvas canvas, Offset star) {
    final rect = bounds(star);
    final body = Rect.fromLTWH(rect.left, rect.top, rect.width, 25);
    final x = star.dx;
    final paint = Paint()..color = const Color(0xe519151b);
    canvas.drawRect(body, paint);
    paint.color = const Color(mapPinOrange);
    canvas.drawPath(
      Path()
        ..moveTo(x - 4.5, body.bottom - 1)
        ..lineTo(x + 4.5, body.bottom - 1)
        ..lineTo(x, rect.bottom)
        ..close(),
      paint,
    );
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(body.deflate(1), paint);
    if (bookmarked) {
      final center = _shared ? x - 10 : x;
      final top = body.top + 5;
      final bottom = body.bottom - 5;
      canvas.drawPath(
        Path()
          ..moveTo(center - 4.5, top)
          ..lineTo(center + 4.5, top)
          ..lineTo(center + 4.5, bottom)
          ..lineTo(center, bottom - 4)
          ..lineTo(center - 4.5, bottom)
          ..close(),
        paint..style = PaintingStyle.fill,
      );
    }
    if (_glyph case final glyph?) {
      canvas.save();
      const size = Size.square(18);
      final center = _shared ? x + 8 : x;
      canvas.translate(
        center - size.width / 2,
        body.center.dy - size.height / 2,
      );
      glyph.paint(canvas, size);
      canvas.restore();
    }
  }
}
