import 'package:flutter/widgets.dart';

const mapPinOrange = 0xfff47b25;

/// The same cut-out carrier emblem in the pin and the layer legend.
final class FleetCarrierGlyph extends CustomPainter {
  const FleetCarrierGlyph({
    this.destination = false,
    this.color = const Color(mapPinOrange),
  });

  final bool destination;
  final Color color;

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
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FleetCarrierGlyph oldDelegate) =>
      destination != oldDelegate.destination || color != oldDelegate.color;
}

/// One framed icon in a system's stack.
final class MapPin {
  const MapPin.bookmark({required this.color})
    : destination = null,
      icon = null;
  const MapPin.fleet({required bool this.destination, required this.color})
    : icon = null;
  const MapPin.ships({required this.color, required TextPainter this.icon})
    : destination = null;

  final TextPainter? icon;

  final bool? destination;
  final Color color;

  void _draw(Canvas canvas, Rect body, {required bool pointed}) {
    final x = body.center.dx;
    final paint = Paint()..color = const Color(0xe519151b);
    canvas.drawRect(body, paint);
    paint.color = color;
    if (pointed) {
      canvas.drawPath(
        Path()
          ..moveTo(x - 4.5, body.bottom - 1)
          ..lineTo(x + 4.5, body.bottom - 1)
          ..lineTo(x, body.bottom + MapPinStack._tipHeight)
          ..close(),
        paint,
      );
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(body.deflate(1), paint);
    if (icon case final glyph?) {
      glyph.paint(canvas, body.center - glyph.size.center(Offset.zero));
    } else if (destination case final isDestination?) {
      canvas.save();
      const size = Size.square(18);
      canvas.translate(x - size.width / 2, body.center.dy - size.height / 2);
      FleetCarrierGlyph(
        destination: isDestination,
        color: color,
      ).paint(canvas, size);
      canvas.restore();
    } else {
      final top = body.top + 5;
      final bottom = body.bottom - 5;
      canvas.drawPath(
        Path()
          ..moveTo(x - 4.5, top)
          ..lineTo(x + 4.5, top)
          ..lineTo(x + 4.5, bottom)
          ..lineTo(x, bottom - 4)
          ..lineTo(x - 4.5, bottom)
          ..close(),
        paint..style = PaintingStyle.fill,
      );
    }
  }
}

/// Stack pins from the star upwards, with a single tip on the bottom frame.
final class MapPinStack {
  const MapPinStack(this.pins);

  final List<MapPin> pins;
  static const width = 26.0;
  static const _frameHeight = 25.0;
  static const _tipHeight = 5.0;
  static const _starGap = 5.0;
  static const _frameGap = 2.0;

  Rect bounds(Offset star) {
    final height =
        pins.length * (_frameHeight + _frameGap) - _frameGap + _tipHeight;
    return Rect.fromLTWH(
      star.dx - width / 2,
      star.dy - _starGap - height,
      width,
      height,
    );
  }

  void draw(Canvas canvas, Offset star) {
    final bottom = star.dy - _starGap - _tipHeight;
    for (final (index, pin) in pins.indexed) {
      final top = bottom - _frameHeight - index * (_frameHeight + _frameGap);
      pin._draw(
        canvas,
        Rect.fromLTWH(star.dx - width / 2, top, width, _frameHeight),
        pointed: index == 0,
      );
    }
  }
}
