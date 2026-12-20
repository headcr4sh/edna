import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A bar of [parts] side by side, each a share of the whole and a colour.
class StackedBar extends StatelessWidget {
  const StackedBar({super.key, required this.parts, required this.height});

  final List<(double, Color)> parts;
  final double height;

  @override
  Widget build(final BuildContext context) {
    var end = 0.0;
    final ends = [
      for (final (share, color) in parts)
        (end = (end + (share > 0 ? share : 0)).clamp(0.0, 1.0), color),
    ];
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: EdnaTheme.panelBorder.withValues(alpha: 0.3)),
          // The longest first: each part shows where the next ends.
          for (final (end, color) in ends.reversed)
            if (end > 0)
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: end,
                child: ColoredBox(color: color),
              ),
        ],
      ),
    );
  }
}
