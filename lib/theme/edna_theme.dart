import 'package:edna/theme/hud_colors.dart';
import 'package:flutter/material.dart';

/// Encapsulates the Elite Dangerous visual theme system for E.D.N.A.
abstract final class EdnaTheme {
  // Brand Colors
  /// The colour of the HUD of Elite Dangerous - orange unless the player
  /// recoloured it, see [HudColors]. All accents derive from it.
  static Color get orange => HudColors().accent;
  static Color get darkOrange => Color.lerp(bgBlack, orange, 0.78)!;
  static const Color bgBlack = Color(0xFF0C0D10);
  static const Color panelBg = Color(0xFF14181F);
  static Color get panelBorder => Color.lerp(bgBlack, orange, 0.23)!;

  // Text Colors
  static const Color textHighEmphasis = Color(0xDEFFFFFF); // ~87% opacity white
  static const Color textMediumEmphasis = Color(0x99FFFFFF); // ~60% opacity white
  static const Color textDisabled = Color(0x61FFFFFF); // ~38% opacity white

  /// Returns the customized dark ThemeData for Elite Dangerous UI components.
  static ThemeData get darkTheme {
    final baseDark = ThemeData.dark(useMaterial3: true);
    return baseDark.copyWith(
      scaffoldBackgroundColor: bgBlack,
      canvasColor: bgBlack,
      colorScheme: baseDark.colorScheme.copyWith(
        primary: orange,
        secondary: darkOrange,
        surface: panelBg,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bgBlack,
        foregroundColor: orange,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: orange,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 2.0,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: panelBorder,
        thickness: 1,
      ),
    );
  }

  /// Returns the customized light ThemeData.
  static ThemeData get lightTheme {
    final baseLight = ThemeData.light(useMaterial3: true);
    return baseLight.copyWith(
      colorScheme: baseLight.colorScheme.copyWith(
        primary: orange,
        secondary: darkOrange,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: orange,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
    );
  }

  /// Creates a standard Elite Dangerous panel container.
  static Widget buildPanel({required List<Widget> children, EdgeInsetsGeometry? margin}) {
    return Container(
      margin: margin ?? const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: panelBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: panelBorder, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  /// Creates a standard HUD section header.
  static Widget buildHeader(String title, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: orange.withOpacity(0.15),
        border: Border(
          left: BorderSide(color: orange, width: 4),
          bottom: BorderSide(color: panelBorder, width: 1),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: orange, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: orange,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
