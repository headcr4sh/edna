import 'dart:ui' show Color;

import 'package:edna/galaxy_map/bookmarks.dart' show bookmarkCategoryCount;
import 'package:edna/theme/hud_colors.dart' show HudColors;

/// The colour of bookmark category [index], recoloured with the HUD as the
/// status colours are.
Color bookmarkCategoryColor(final int index) => HudColors().status(
  const [
    Color(0xFFFF9F0A), // orange
    Color(0xFF3FA9FF), // blue
    Color(0xFF4CD964), // green
    Color(0xFFFFD60A), // yellow
    Color(0xFFFF453A), // red
    Color(0xFFBF5AF2), // purple
    Color(0xFF64D2FF), // cyan
    Color(0xFFFF6FB5), // pink
  ][index % bookmarkCategoryCount],
);
