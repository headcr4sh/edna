import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() => HudFx.still = false);
  tearDown(() {
    HudFx.still = true;
    HudFx.enabled.value = true;
  });

  final canvas = find.descendant(
    of: find.byType(EliteLoader),
    matching: find.byType(CustomPaint),
  );

  testWidgets('moves without the HUD effects, but does not glow', (
    tester,
  ) async {
    await tester.pumpWidget(const Center(child: EliteLoader()));
    // Every triangle and its glow.
    expect(canvas, paintsExactlyCountTimes(#drawPath, 48));

    HudFx.enabled.value = false;
    await tester.pump();
    expect(canvas, paintsExactlyCountTimes(#drawPath, 24));
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('stands still if the system asks for less motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Center(child: EliteLoader()),
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
    expect(canvas, paintsExactlyCountTimes(#drawPath, 48));
  });
}
