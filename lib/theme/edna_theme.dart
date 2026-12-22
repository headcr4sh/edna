import 'package:edna/theme/hud_colors.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/focus_visible.dart';
import 'package:material_ui/material_ui.dart';

/// The look of the menus and panels of Elite Dangerous for E.D.N.A.:
/// near-black glass, square tiles lit in the colour of the HUD, capital
/// headings, and what is selected filled with that colour, its lettering
/// dark.
///
/// Pages take their styles from here - the sizes of [fontTiny] to
/// [fontDisplay], the headings of [sectionHeading] to [subHeading] (drawn by
/// `EdnaHeading`), [line] and [panelShape] - and do not make up their own:
/// blocks are set apart by space and by their tiles, not by rules, and every
/// corner is square.
///
/// Every colour derives from the HUD colour the player chose - orange unless
/// they recoloured the cockpit, see [HudColors] - and the colours which carry
/// meaning (good, warning, danger) go through the same colour matrix the game
/// applies, so that they match the cockpit of the player.
abstract final class EdnaTheme {
  /// The lettering of headings, tabs, buttons and labels: Aldrich (SIL OFL),
  /// standing in for the game's Euro Caps, which may not be shipped. See
  /// doc/fonts.md.
  static const String fontFamily = 'Aldrich';

  /// The lettering of text - descriptions, messages, articles: Sintony (SIL
  /// OFL), as in the game.
  static const String bodyFontFamily = 'Sintony';

  /// The lettering of numeric readouts: Share Tech Mono (SIL OFL), standing
  /// in for the game's Telegrama, which may not be shipped.
  static const String numberFontFamily = 'ShareTechMono';

  /// What Aldrich lacks (`≈`, `≥`) is drawn in Sintony.
  static const List<String> fontFallback = [bodyFontFamily];

  /// A numeric readout: Share Tech Mono, its figures all of one width.
  static TextStyle numbers({
    final double? fontSize,
    final Color? color,
    final FontWeight? fontWeight,
  }) => TextStyle(
    fontFamily: numberFontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: fontSize,
    color: color,
    fontWeight: fontWeight,
    letterSpacing: 0,
  );

  // The type scale: every text of the app is one of these sizes.

  /// The smallest lettering: the axes of charts, marks on a scale.
  static const double fontTiny = 10;

  /// Descriptions, captions, the names of fields, and the text of chips.
  static const double fontSmall = 12;

  /// Text and values: the size of the body of a page.
  static const double fontBody = 14;

  /// Section headings, and readouts that stand out from the text.
  static const double fontLarge = 16;

  /// The titles of pages and dialogs.
  static const double fontTitle = 20;

  /// The one big readout of a view.
  static const double fontDisplay = 28;

  // Headings: in capitals, in the colour of the HUD, without rules. One of
  // three levels; `EdnaHeading` draws them.

  /// The heading of a section of a long page.
  static TextStyle get sectionHeading =>
      _heading(fontLarge, orange, letterSpacing: 1.2);

  /// The heading of a panel, a group of preferences, a card.
  static TextStyle get panelHeading => _heading(fontBody, orange);

  /// The heading of a part of a panel.
  static TextStyle get subHeading => _heading(fontSmall, label);

  static TextStyle _heading(
    final double size,
    final Color color, {
    final double letterSpacing = 1,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: size,
    fontWeight: FontWeight.w400,
    letterSpacing: letterSpacing,
    color: color,
  );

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

  // Lines: the HUD draws thin. Every frame is [line] wide; only what must
  // stand out - selected, active, urgent, focused - is framed [strongLine]
  // wide. Corners are square. Blocks are set apart by [blockGap], not by
  // rules: a [Divider] is for where a line carries meaning.

  /// The width of every frame and rule.
  static const double line = 1;

  /// The width of the frame of what is selected, active or urgent, and of
  /// the field that has the focus.
  static const double strongLine = 2;

  /// The width of the bar along the edge of a row that marks its kind.
  static const double stripe = 3;

  /// The space between two blocks of a panel or a page.
  static const double ruleSpace = 16;

  /// What sets two blocks of a panel apart: space, not a rule.
  static const Widget blockGap = SizedBox(height: ruleSpace, width: ruleSpace);

  /// What sets the rows of a list apart.
  static const Widget rowGap = SizedBox(height: 4);

  /// The colour of the rare rules, where a line carries meaning: fainter
  /// than a frame.
  static Color get rule => Color.lerp(bgBlack, orange, 0.32)!;

  /// The colour of lit frames: what is chosen, the mission statement.
  static Color get headingRule => orange.withValues(alpha: 0.7);

  /// A frame line: [panelBorder] unless [color] says otherwise.
  static BorderSide frameSide({
    final Color? color,
    final double width = line,
  }) => BorderSide(color: color ?? panelBorder, width: width);

  /// The frame of a box: [panelBorder] unless [color] says otherwise.
  static Border frame({final Color? color, final double width = line}) =>
      Border.fromBorderSide(frameSide(color: color, width: width));

  /// The shape of a panel: a square tile, lit in the HUD colour unless
  /// [holo] is off. Like the tiles of the game it has no frame, unless one
  /// is asked for in [color] - for what floats over others, a dialog.
  static HudBorder panelShape({
    final Color? color,
    final double width = line,
    final bool holo = true,
  }) => HudBorder(
    side: color == null
        ? BorderSide.none
        : frameSide(color: color, width: width),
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
    // Text in Sintony; headings, titles and labels in Aldrich, which has one
    // weight only: drawn as it is, not made bold.
    TextStyle? heading(final TextStyle? style, final double size) =>
        style?.copyWith(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w400,
          fontSize: size,
        );
    final base = baseDark.textTheme.apply(
      fontFamily: bodyFontFamily,
      fontFamilyFallback: fontFallback,
      bodyColor: textHighEmphasis,
    );
    // On the scale of [fontTiny] to [fontDisplay]: the titles are the
    // headings of [sectionHeading] and [panelHeading].
    final text = base.copyWith(
      displayLarge: heading(base.displayLarge, fontDisplay),
      displayMedium: heading(base.displayMedium, fontDisplay),
      displaySmall: heading(base.displaySmall, fontDisplay),
      headlineLarge: heading(base.headlineLarge, fontDisplay),
      headlineMedium: heading(base.headlineMedium, fontDisplay),
      headlineSmall: heading(base.headlineSmall, fontTitle),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: fontLarge),
      bodyMedium: base.bodyMedium?.copyWith(fontSize: fontBody),
      bodySmall: base.bodySmall?.copyWith(
        fontSize: fontSmall,
        color: label,
        letterSpacing: 0.2,
      ),
      labelSmall: heading(
        base.labelSmall,
        fontTiny,
      )?.copyWith(color: label, letterSpacing: 0.6),
      labelMedium: heading(base.labelMedium, fontSmall),
      titleLarge: heading(
        base.titleLarge,
        fontTitle,
      )?.copyWith(letterSpacing: 1, color: accent),
      titleMedium: base.titleMedium?.merge(sectionHeading),
      titleSmall: base.titleSmall?.merge(panelHeading),
      labelLarge: heading(
        base.labelLarge,
        fontBody,
      )?.copyWith(letterSpacing: 0.8),
    );
    final buttonShape = HudBorder(side: frameSide(color: accent));
    final buttonText = TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w400,
    );
    // The buttons of the cockpit light up when pointed at: the HUD colour
    // fills them and the lettering goes dark. No ripples.
    WidgetStateProperty<Color?> litFill(final double rest) =>
        WidgetStateProperty.resolveWith((final s) {
          if (s.contains(WidgetState.disabled)) return Colors.transparent;
          if (s.contains(WidgetState.pressed)) {
            return Color.lerp(accent, Colors.white, 0.25);
          }
          if (s.contains(WidgetState.hovered) || FocusVisible.of(s)) {
            return accent;
          }
          return accent.withValues(alpha: rest);
        });
    final litText = WidgetStateProperty.resolveWith<Color?>((final s) {
      if (s.contains(WidgetState.disabled)) return textDisabled;
      if (s.contains(WidgetState.hovered) ||
          FocusVisible.of(s) ||
          s.contains(WidgetState.pressed)) {
        return Colors.black;
      }
      return accent;
    });
    final litShadow = WidgetStateProperty.resolveWith<Color?>(
      (final s) => s.contains(WidgetState.hovered) || FocusVisible.of(s)
          ? accent.withValues(alpha: 0.8)
          : Colors.transparent,
    );
    final litElevation = WidgetStateProperty.resolveWith<double?>(
      (final s) =>
          s.contains(WidgetState.hovered) || FocusVisible.of(s) ? 6 : 0,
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
          shape: WidgetStatePropertyAll(HudBorder(side: BorderSide.none)),
          overlayColor: WidgetStateProperty.resolveWith(
            (final s) => s.contains(WidgetState.pressed)
                ? accent.withValues(alpha: 0.35)
                : s.contains(WidgetState.hovered) || FocusVisible.of(s)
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
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: accent,
          fontSize: fontTitle,
          fontWeight: FontWeight.w400,
          letterSpacing: 1,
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
        shape: panelShape(color: accent),
        titleTextStyle: text.titleLarge?.copyWith(color: accent),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: Color.lerp(bgBlack, accent, 0.03),
        elevation: 0,
        shape: Border(right: frameSide()),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: Color.lerp(bgBlack, accent, 0.03),
        indicatorColor: accent.withValues(alpha: 0.2),
        indicatorShape: const HudBorder(),
        elevation: 0,
      ),
      // Square, as every box; and without the rules Material draws around
      // an open tile and under the tabs.
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
      ),
      tabBarTheme: const TabBarThemeData(dividerColor: Colors.transparent),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(HudBorder(side: frameSide())),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          shape: WidgetStatePropertyAll(panelShape(color: panelBorder)),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          shape: WidgetStatePropertyAll(panelShape(color: panelBorder)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panelBg,
        shape: Border(top: frameSide(color: accent)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bgBlack.withValues(alpha: 0.7),
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: accent.withValues(alpha: 0.18),
        indicatorShape: HudBorder(side: frameSide(color: headingRule)),
        iconTheme: WidgetStateProperty.resolveWith(
          (final states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? accent : label,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (final states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: fontSmall,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w400,
            color: states.contains(WidgetState.selected) ? accent : label,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: label,
        selectedColor: accent,
        selectedTileColor: accent.withValues(alpha: 0.16),
        subtitleTextStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: fontSmall,
          letterSpacing: 0.3,
          color: label,
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: fontBody,
          letterSpacing: 0.4,
          fontWeight: FontWeight.w400,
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
              side: frameSide(color: accent),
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
        shape: HudBorder(side: frameSide()),
        side: frameSide(),
        backgroundColor: Colors.transparent,
        selectedColor: accent.withValues(alpha: 0.2),
        checkmarkColor: accent,
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          letterSpacing: 0.5,
          color: textHighEmphasis,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: frameSide(),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: frameSide(),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: frameSide(color: accent, width: strongLine),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: accent.withValues(alpha: 0.15),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: panelBg,
        shape: panelShape(color: accent),
        behavior: SnackBarBehavior.floating,
        contentTextStyle: TextStyle(fontFamily: bodyFontFamily, color: accent),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panelBg,
        shape: panelShape(color: panelBorder),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: ShapeDecoration(
          color: panelBg,
          shape: panelShape(color: accent),
        ),
        textStyle: TextStyle(fontFamily: bodyFontFamily, color: accent),
      ),
      dividerTheme: DividerThemeData(
        color: rule,
        thickness: line,
        space: ruleSpace,
      ),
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

  /// The heading of a panel of [buildPanel]: [title] with its [icon], and
  /// [trailing] at the end of the line.
  static Widget buildHeader(
    final String title,
    final IconData icon, {
    final Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
    child: EdnaHeading(title, icon: icon, trailing: trailing),
  );
}
