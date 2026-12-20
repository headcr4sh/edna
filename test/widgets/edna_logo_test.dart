import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/edna_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() {
    HudFx.still = true;
    HudFx.ambient.value = true;
  });

  Widget logo() =>
      const Center(child: EdnaLogo(size: 64, color: Color(0xFFFE6400)));

  testWidgets('the planets keep still while the HUD does', (tester) async {
    HudFx.still = true;
    await tester.pumpWidget(logo());
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the planets go round with the running light', (tester) async {
    HudFx.still = false;
    await tester.pumpWidget(logo());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isTrue);

    // Without the running light they stop.
    HudFx.ambient.value = false;
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
