import 'package:edna/widgets/hud_toggle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(
    final WidgetTester tester,
    final bool value,
    final ValueChanged<bool>? onChanged,
  ) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: HudToggle(
            value: value,
            onChanged: onChanged,
            semanticLabel: 'Ship lights',
          ),
        ),
      ),
    ),
  );

  testWidgets('a tap asks for the other value', (tester) async {
    bool? asked;
    await pump(tester, false, (value) => asked = value);
    await tester.tap(find.byType(HudToggle));
    expect(asked, isTrue);
    await pump(tester, true, (value) => asked = value);
    await tester.tap(find.byType(HudToggle));
    expect(asked, isFalse);
  });

  testWidgets('tells screen readers its state', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, true, (_) {});
    expect(
      tester.getSemantics(find.byType(HudToggle)),
      matchesSemantics(
        label: 'Ship lights',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('without onChanged it is disabled', (tester) async {
    await pump(tester, true, null);
    await tester.tap(find.byType(HudToggle));
    expect(
      tester.getSize(find.byType(HudToggle)),
      const Size.square(kMinInteractiveDimension),
    );
  });

  test('the square is lit only when on', () {
    const off = HudTogglePainter(color: Color(0xFFFF8000), lit: 0);
    const on = HudTogglePainter(color: Color(0xFFFF8000), lit: 1);
    expect(on.shouldRepaint(off), isTrue);
    expect(on.shouldRepaint(on), isFalse);
  });
}
