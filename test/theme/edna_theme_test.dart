import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_colors.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => HudColors().matrix = null);

  test('the theme follows the cockpit colours of the player', () {
    final orange = EdnaTheme.darkTheme.colorScheme.primary;
    expect(orange, HudColorMatrix.defaultHud);
    // A blue HUD: red and blue swapped.
    HudColors().matrix = const HudColorMatrix([0, 0, 1], [0, 1, 0], [1, 0, 0]);
    final blue = EdnaTheme.darkTheme.colorScheme.primary;
    expect(blue, isNot(orange));
    expect(blue.b, greaterThan(blue.r));
    // Meaning carrying colours pass through the matrix too.
    expect(EdnaTheme.danger.b, greaterThan(EdnaTheme.danger.r));
    // Text in Sintony, headings in Aldrich, as in the game: see doc/fonts.md.
    final text = EdnaTheme.darkTheme.textTheme;
    expect(text.bodyMedium?.fontFamily, EdnaTheme.bodyFontFamily);
    expect(text.titleMedium?.fontFamily, EdnaTheme.fontFamily);
    expect(text.titleMedium?.fontWeight, FontWeight.w400);
    expect(text.bodyMedium?.fontFamilyFallback, EdnaTheme.fontFallback);
  });

  testWidgets('panels are square tiles, as in the game', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: Card(child: const SizedBox(width: 100, height: 100)),
        ),
      ),
    );
    final card = tester.widget<Card>(find.byType(Card));
    final shape = card.shape ?? EdnaTheme.darkTheme.cardTheme.shape;
    expect(shape, isA<HudBorder>());
    // No frame, like the tiles of the game's menus.
    expect((shape! as HudBorder).side, BorderSide.none);
    final path = const HudBorder().getOuterPath(
      const Rect.fromLTWH(0, 0, 100, 100),
    );
    for (final corner in const [
      Offset(0.5, 0.5),
      Offset(99.5, 0.5),
      Offset(0.5, 99.5),
      Offset(99.5, 99.5),
    ]) {
      expect(path.contains(corner), isTrue, reason: '$corner');
    }
  });
}
