import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/edna_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => HudFx.still = true);

  Widget lessMotion(final bool less, final Widget child) => MediaQuery(
    data: MediaQueryData(disableAnimations: less),
    child: child,
  );

  testWidgets('the backdrop requests no idle frames with less motion', (
    tester,
  ) async {
    HudFx.still = false;
    const backdrop = Directionality(
      textDirection: TextDirection.ltr,
      child: HudBackdrop(accent: Colors.orange, child: SizedBox.expand()),
    );
    await tester.pumpWidget(lessMotion(true, backdrop));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(lessMotion(false, backdrop));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(lessMotion(true, backdrop));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  Widget logo() =>
      const Center(child: EdnaLogo(size: 64, color: Color(0xFFFE6400)));

  testWidgets('the planets keep still while the HUD does', (tester) async {
    HudFx.still = true;
    await tester.pumpWidget(logo());
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the planets go round unless less motion is asked for', (
    tester,
  ) async {
    HudFx.still = false;
    await tester.pumpWidget(lessMotion(false, logo()));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(lessMotion(true, logo()));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
