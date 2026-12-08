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
    expect(
      EdnaTheme.darkTheme.textTheme.bodyMedium?.fontFamily,
      EdnaTheme.fontFamily,
    );
  });

  testWidgets('panels have two cut corners', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: Card(child: const SizedBox(width: 100, height: 100)),
        ),
      ),
    );
    final card = tester.widget<Card>(find.byType(Card));
    expect(
      (card.shape ?? EdnaTheme.darkTheme.cardTheme.shape),
      isA<HudCutBorder>(),
    );
    final path = const HudCutBorder(
      cut: 10,
    ).getOuterPath(const Rect.fromLTWH(0, 0, 100, 100));
    expect(path.contains(const Offset(1, 1)), isFalse); // top left is cut
    expect(path.contains(const Offset(99, 1)), isTrue);
    expect(path.contains(const Offset(99, 99)), isFalse); // bottom right
    expect(path.contains(const Offset(1, 99)), isTrue);
  });
}
