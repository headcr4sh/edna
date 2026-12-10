import 'package:edna/theme/hud_colors.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:material_ui/material_ui.dart';

/// The look of the Elite Dangerous HUD for E.D.N.A.: near-black glass, thin
/// lines in the colour of the HUD, panels with two cut corners, wide-set
/// capital labels in an angular typeface.
///
/// Every colour derives from the HUD colour the player chose - orange unless
/// they recoloured the cockpit, see [HudColors] - and the colours which carry
/// meaning (good, warning, danger) go through the same colour matrix the game
/// applies, so that they match the cockpit of the player.
abstract final class EdnaTheme {
  /// The typeface: Oxanium (SIL OFL), standing in for the angular, wide
  /// Eurostile-like lettering of the game.
  static const String fontFamily = 'Oxanium';

  // HUD colours
  /// The colour of the HUD of Elite Dangerous - orange unless the player
  /// recoloured it, see [HudColors]. All accents derive from it.
  static Color get orange => HudColors().accent;
  static Color get darkOrange => Color.lerp(bgBlack, orange, 0.78)!;
  static const Color bgBlack = Color(0xFF070605);
  static const Color panelBg = Color(0xFF0E0B09);
  static Color get panelBorder => Color.lerp(bgBlack, orange, 0.55)!;

  /// The colour of labels and secondary text: the HUD colour, dimmed - what
  /// the game draws the names of fields in, while the values are white.
  static Color get label => Color.lerp(bgBlack, orange, 0.72)!;

  /// The glow of lit lines and lettering.
  static List<Shadow> get glow => HudFx.textBloom(orange);

  /// What the cockpit shows for good, caution and danger: the colours of the
  /// game's HUD, seen through the player's colour matrix.
  static Color get ok => HudColors().status(const Color(0xFF4CD964));
  static Color get warn => HudColors().status(const Color(0xFFFFC107));
  static Color get danger => HudColors().status(const Color(0xFFFF3B30));

  /// What is elsewhere than the ship: on the fleet carrier.
  static Color get info => HudColors().status(const Color(0xFF3FA9FF));

  // Text Colors
  static const Color textHighEmphasis = Color(0xF2FFFFFF);
  static const Color textMediumEmphasis = Color(0xB3FFFFFF);
  static const Color textDisabled = Color(0x61FFFFFF); // ~38% opacity white

  /// The outline of a panel: thin frame, two cut corners and - unless
  /// [holo] is off - the glow of a hologram.
  static HudCutBorder panelShape({
    final double cut = 10,
    final Color? color,
    final double width = 1.2,
    final bool holo = true,
  }) => HudCutBorder(
    cut: cut,
    side: BorderSide(color: color ?? panelBorder, width: width),
    glow: holo ? orange : null,
  );

  /// Returns the customized dark ThemeData for Elite Dangerous UI components.
  static ThemeData get darkTheme {
    final accent = orange;
    final baseDark = ThemeData.dark(useMaterial3: true);
    final scheme = baseDark.colorScheme.copyWith(
      primary: accent,
      onPrimary: Colors.black,
      secondary: darkOrange,
      surface: panelBg,
      onSurface: textHighEmphasis,
      onSurfaceVariant: label,
      primaryContainer: Color.lerp(bgBlack, accent, 0.22),
      onPrimaryContainer: accent,
      surfaceContainerLow: Color.lerp(bgBlack, accent, 0.06),
      surfaceContainer: panelBg,
      surfaceContainerHigh: Color.lerp(panelBg, accent, 0.06),
      outline: panelBorder,
      outlineVariant: Color.lerp(bgBlack, accent, 0.18),
      error: danger,
    );
    final text = baseDark.textTheme
        .apply(fontFamily: fontFamily, bodyColor: textHighEmphasis)
        .copyWith(
          bodySmall: baseDark.textTheme.bodySmall?.copyWith(
            fontFamily: fontFamily,
            color: label,
            letterSpacing: 0.8,
          ),
          labelSmall: baseDark.textTheme.labelSmall?.copyWith(
            fontFamily: fontFamily,
            color: label,
            letterSpacing: 1.2,
          ),
          titleLarge: baseDark.textTheme.titleLarge?.copyWith(
            fontFamily: fontFamily,
            letterSpacing: 2,
            fontWeight: FontWeight.w600,
            color: accent,
            shadows: glow,
          ),
          titleMedium: baseDark.textTheme.titleMedium?.copyWith(
            fontFamily: fontFamily,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w600,
            color: accent,
            shadows: glow,
          ),
          titleSmall: baseDark.textTheme.titleSmall?.copyWith(
            fontFamily: fontFamily,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w600,
            color: accent,
          ),
          labelLarge: baseDark.textTheme.labelLarge?.copyWith(
            fontFamily: fontFamily,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w600,
          ),
        );
    final buttonShape = HudCutBorder(
      cut: 6,
      side: BorderSide(color: accent, width: 1),
    );
    final buttonText = TextStyle(
      fontFamily: fontFamily,
      letterSpacing: 1.5,
      fontWeight: FontWeight.w700,
    );
    // The buttons of the cockpit light up when pointed at: the HUD colour
    // fills them and the lettering goes dark. No ripples.
    WidgetStateProperty<Color?> litFill(final double rest) =>
        WidgetStateProperty.resolveWith((final s) {
          if (s.contains(WidgetState.disabled)) return Colors.transparent;
          if (s.contains(WidgetState.pressed)) {
            return Color.lerp(accent, Colors.white, 0.25);
          }
          if (s.contains(WidgetState.hovered) ||
              s.contains(WidgetState.focused)) {
            return accent;
          }
          return accent.withValues(alpha: rest);
        });
    final litText = WidgetStateProperty.resolveWith<Color?>((final s) {
      if (s.contains(WidgetState.disabled)) return textDisabled;
      if (s.contains(WidgetState.hovered) ||
          s.contains(WidgetState.focused) ||
          s.contains(WidgetState.pressed)) {
        return Colors.black;
      }
      return accent;
    });
    final litShadow = WidgetStateProperty.resolveWith<Color?>(
      (final s) =>
          s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
          ? accent.withValues(alpha: 0.8)
          : Colors.transparent,
    );
    final litElevation = WidgetStateProperty.resolveWith<double?>(
      (final s) =>
          s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
          ? 6
          : 0,
    );
    const noOverlay = WidgetStatePropertyAll<Color?>(Colors.transparent);
    return baseDark.copyWith(
      splashFactory: NoSplash.splashFactory,
      hoverColor: accent.withValues(alpha: 0.12),
      highlightColor: accent.withValues(alpha: 0.25),
      focusColor: accent.withValues(alpha: 0.18),
      splashColor: Colors.transparent,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: HudPageTransitionsBuilder(),
          TargetPlatform.iOS: HudPageTransitionsBuilder(),
          TargetPlatform.linux: HudPageTransitionsBuilder(),
          TargetPlatform.macOS: HudPageTransitionsBuilder(),
          TargetPlatform.windows: HudPageTransitionsBuilder(),
          TargetPlatform.fuchsia: HudPageTransitionsBuilder(),
        },
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (final s) =>
              s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged)
              ? accent
              : accent.withValues(alpha: 0.45),
        ),
        trackColor: WidgetStatePropertyAll(accent.withValues(alpha: 0.06)),
        radius: Radius.zero,
        thickness: const WidgetStatePropertyAll(4),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            HudCutBorder(cut: 5, side: BorderSide.none),
          ),
          overlayColor: WidgetStateProperty.resolveWith(
            (final s) => s.contains(WidgetState.pressed)
                ? accent.withValues(alpha: 0.35)
                : s.contains(WidgetState.hovered) ||
                      s.contains(WidgetState.focused)
                ? accent.withValues(alpha: 0.18)
                : null,
          ),
        ),
      ),
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: bgBlack,
      colorScheme: scheme,
      textTheme: text,
      primaryTextTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: bgBlack.withValues(alpha: 0.7),
        foregroundColor: accent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        shape: Border(
          bottom: BorderSide(color: accent.withValues(alpha: 0.6), width: 1),
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: accent,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: 3,
          shadows: glow,
        ),
        iconTheme: IconThemeData(color: accent),
      ),
      cardTheme: CardThemeData(
        color: panelBg.withValues(alpha: 0.72),
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: panelShape(),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panelBg,
        elevation: 0,
        shape: panelShape(cut: 14, color: accent),
        titleTextStyle: text.titleLarge?.copyWith(color: accent),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: Color.lerp(bgBlack, accent, 0.03),
        elevation: 0,
        shape: Border(right: BorderSide(color: panelBorder)),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: Color.lerp(bgBlack, accent, 0.03),
        indicatorColor: accent.withValues(alpha: 0.2),
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bgBlack.withValues(alpha: 0.7),
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: accent.withValues(alpha: 0.18),
        indicatorShape: HudCutBorder(
          cut: 6,
          side: BorderSide(color: accent.withValues(alpha: 0.7)),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (final states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? accent : label,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (final states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
            color: states.contains(WidgetState.selected) ? accent : label,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: label,
        selectedColor: accent,
        selectedTileColor: accent.withValues(alpha: 0.16),
        subtitleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          letterSpacing: 0.8,
          color: label,
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 15,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w600,
          color: textHighEmphasis,
        ),
        shape: const RoundedRectangleBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.black,
              shape: buttonShape,
              textStyle: buttonText,
            ).copyWith(
              overlayColor: WidgetStateProperty.resolveWith(
                (final s) => s.contains(WidgetState.pressed)
                    ? Colors.white.withValues(alpha: 0.3)
                    : s.contains(WidgetState.hovered)
                    ? Colors.white.withValues(alpha: 0.15)
                    : null,
              ),
              shadowColor: litShadow,
              elevation: litElevation,
            ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style:
            ElevatedButton.styleFrom(
              shape: buttonShape,
              textStyle: buttonText,
            ).copyWith(
              backgroundColor: litFill(0.15),
              foregroundColor: litText,
              iconColor: litText,
              overlayColor: noOverlay,
              shadowColor: litShadow,
              elevation: litElevation,
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              side: BorderSide(color: accent),
              shape: buttonShape,
              textStyle: buttonText,
            ).copyWith(
              backgroundColor: litFill(0),
              foregroundColor: litText,
              iconColor: litText,
              overlayColor: noOverlay,
              shadowColor: litShadow,
              elevation: litElevation,
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              shape: buttonShape.copyWith(side: BorderSide.none),
              textStyle: buttonText,
            ).copyWith(
              backgroundColor: litFill(0),
              foregroundColor: litText,
              iconColor: litText,
              overlayColor: noOverlay,
            ),
      ),
      chipTheme: ChipThemeData(
        shape: HudCutBorder(cut: 6, side: BorderSide(color: panelBorder)),
        side: BorderSide(color: panelBorder),
        backgroundColor: Colors.transparent,
        selectedColor: accent.withValues(alpha: 0.2),
        checkmarkColor: accent,
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          letterSpacing: 1,
          color: textHighEmphasis,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: panelBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: accent.withValues(alpha: 0.15),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : textMediumEmphasis,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? accent.withValues(alpha: 0.3)
              : Colors.white10,
        ),
        trackOutlineColor: WidgetStatePropertyAll(panelBorder),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: panelBg,
        shape: panelShape(color: accent),
        behavior: SnackBarBehavior.floating,
        contentTextStyle: TextStyle(fontFamily: fontFamily, color: accent),
      ),
      popupMenuTheme: PopupMenuThemeData(color: panelBg, shape: panelShape()),
      tooltipTheme: TooltipThemeData(
        decoration: ShapeDecoration(
          color: panelBg,
          shape: panelShape(cut: 6, color: accent),
        ),
        textStyle: TextStyle(fontFamily: fontFamily, color: accent),
      ),
      dividerTheme: DividerThemeData(color: panelBorder, thickness: 1),
      iconTheme: IconThemeData(color: label),
    );
  }

  /// Wraps the whole app in the backdrop of the cockpit.
  static Widget backdrop(final Widget child) =>
      HudBackdrop(accent: orange, child: child);

  /// Creates a standard Elite Dangerous panel container.
  static Widget buildPanel({
    required List<Widget> children,
    EdgeInsetsGeometry? margin,
  }) {
    return Container(
      margin: margin ?? const EdgeInsets.only(bottom: 16),
      decoration: ShapeDecoration(
        color: panelBg.withValues(alpha: 0.72),
        shape: panelShape(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  /// Creates a standard HUD section header: a lit band fading to the right,
  /// a glowing bar at its start.
  static Widget buildHeader(String title, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            orange.withValues(alpha: 0.28),
            orange.withValues(alpha: 0.04),
          ],
        ),
        border: Border(bottom: BorderSide(color: panelBorder, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 20,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: orange,
              boxShadow: HudFx.bloom(orange),
            ),
          ),
          Icon(icon, color: orange, size: 20, shadows: HudFx.textBloom(orange)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: fontFamily,
                color: orange,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                shadows: HudFx.textBloom(orange, strength: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
