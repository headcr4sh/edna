import 'dart:math' as math;

import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Navigation symbols for the installations list.
class StationGlyph extends StatelessWidget {
  const StationGlyph(this.station, {super.key, required this.size});

  final SystemStation station;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = EdnaTheme.orange;
    final type = station.resolvedType;
    if (type == 'Installation') {
      return CustomPaint(
        size: Size.square(size),
        painter: _InstallationPainter(color),
      );
    }
    final icon = switch (type) {
      'Dodec' => IcarusIcons.dodecStarport,
      'Orbis' => IcarusIcons.orbisStarport,
      'Coriolis' => IcarusIcons.coriolisStarport,
      'Ocellus' ||
      'Bernal' ||
      'StationBernalSphere' => IcarusIcons.ocellusStarport,
      'AsteroidBase' => IcarusIcons.asteroidBase,
      'Outpost' => IcarusIcons.outpost,
      'CraterPort' || 'CraterOutpost' => IcarusIcons.planetaryPortLarge,
      'OnFootSettlement' when (station.large ?? 0) > 0 =>
        IcarusIcons.planetaryPort,
      _ => station.surface ? IcarusIcons.settlement : IcarusIcons.location,
    };
    return Icon(icon, size: size, color: color);
  }
}

/// The orbital installation in the navigation panel has four identical
/// solar arrays around a hollow diamond.
class _InstallationPainter extends CustomPainter {
  const _InstallationPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 40;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.rotate(math.pi / 4);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(const Rect.fromLTRB(-7, -7, 7, 7), paint);
    paint.style = PaintingStyle.fill;
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(const Rect.fromLTRB(-1.5, 7, 1.5, 13), paint);
      canvas.drawRect(const Rect.fromLTRB(-4.5, 12, 4.5, 21), paint);
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InstallationPainter oldDelegate) =>
      oldDelegate.color != color;
}
