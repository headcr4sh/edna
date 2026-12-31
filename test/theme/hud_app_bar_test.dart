import 'package:edna/theme/hud_fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the rules of the app bar are lit, but no light runs along '
      'them', (tester) async {
    HudFx.still = false;
    addTearDown(() => HudFx.still = true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: HudAppBar(
            child: AppBar(
              title: const Text('Page'),
              actions: const [HudVerticalRule()],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    for (final painter in ['_LitRule', '_UprightRule']) {
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && '${w.painter.runtimeType}' == painter,
        ),
        findsOneWidget,
      );
    }
    expect(tester.hasRunningAnimations, isFalse);
  });
}
