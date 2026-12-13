import 'dart:ui';

const _orange = Color(0xfff47b25);

/// A fixed-size pin with its tip five pixels above the star.
Rect bookmarkMarkerBounds(final Offset star) =>
    Rect.fromLTWH(star.dx - 13, star.dy - 35, 26, 30);

void drawBookmarkMarker(final Canvas canvas, final Rect bounds) {
  final body = Rect.fromLTWH(bounds.left, bounds.top, bounds.width, 25);
  final x = body.center.dx;
  final paint = Paint()..color = const Color(0xe519151b);
  canvas.drawRect(body, paint);
  paint.color = _orange;
  canvas.drawPath(
    Path()
      ..moveTo(x - 4.5, body.bottom - 1)
      ..lineTo(x + 4.5, body.bottom - 1)
      ..lineTo(x, bounds.bottom)
      ..close(),
    paint,
  );
  paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  canvas.drawRect(body.deflate(1), paint);
  paint.style = PaintingStyle.fill;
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
    paint,
  );
}
