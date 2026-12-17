import 'package:edna/widgets/hud_row.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(
    final WidgetTester tester, {
    required final bool on,
    required final ValueChanged<bool>? onChanged,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: HudRow(
          onTap: onChanged == null ? null : () => onChanged(!on),
          child: Row(
            children: [
              const Expanded(child: Text('Ship lights')),
              HudToggle(value: on, onChanged: onChanged),
            ],
          ),
        ),
      ),
    ),
  );

  HudTogglePainter painter(final WidgetTester tester) =>
      tester
              .widget<CustomPaint>(
                find.descendant(
                  of: find.byType(HudToggle),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!
          as HudTogglePainter;

  testWidgets('a tap anywhere on the row flips the toggle', (tester) async {
    bool? asked;
    await pump(tester, on: false, onChanged: (value) => asked = value);
    await tester.tap(find.text('Ship lights'));
    expect(asked, isTrue);
  });

  testWidgets('under the pointer the row lights and the toggle turns black', (
    tester,
  ) async {
    await pump(tester, on: true, onChanged: (_) {});
    expect(painter(tester).color, isNot(HudRow.onLit));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(
      location: tester.getCenter(find.text('Ship lights')),
    );
    await tester.pumpAndSettle();
    expect(painter(tester).color, HudRow.onLit);
    final text = tester.widget<DefaultTextStyle>(
      find
          .ancestor(
            of: find.text('Ship lights'),
            matching: find.byType(DefaultTextStyle),
          )
          .first,
    );
    expect(text.style.color, HudRow.onLit);
  });

  testWidgets('a clicked row goes dark once the pointer leaves it', (
    tester,
  ) async {
    await pump(tester, on: true, onChanged: (_) {});
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(
      location: tester.getCenter(find.text('Ship lights')),
    );
    await mouse.down(tester.getCenter(find.text('Ship lights')));
    await mouse.up();
    // The focus stays on the row after the click.
    Focus.of(tester.element(find.text('Ship lights'))).requestFocus();
    await mouse.moveTo(const Offset(400, 590));
    await tester.pumpAndSettle();
    expect(painter(tester).color, isNot(HudRow.onLit));
    // Moving with the keys shows the focus again.
    await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(painter(tester).color, HudRow.onLit);
  });

  testWidgets('a row with nothing to do stays dark', (tester) async {
    await pump(tester, on: true, onChanged: null);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(
      location: tester.getCenter(find.text('Ship lights')),
    );
    await tester.pumpAndSettle();
    expect(painter(tester).color, isNot(HudRow.onLit));
  });

  testWidgets('the keys stop at the row, not again at its toggle', (
    tester,
  ) async {
    await pump(tester, on: true, onChanged: (_) {});
    final inkResponses = tester.widgetList<InkResponse>(
      find.descendant(
        of: find.byType(HudToggle),
        matching: find.byType(InkResponse),
      ),
    );
    expect(inkResponses.single.canRequestFocus, isFalse);
  });

  testWidgets('a control on the row still opens when tapped itself', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HudRow(
            onTap: () {},
            child: DropdownButton<int>(
              key: const ValueKey('dropdown'),
              value: 1,
              onChanged: (_) {},
              items: const [
                DropdownMenuItem(value: 1, child: Text('One')),
                DropdownMenuItem(value: 2, child: Text('Two')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('dropdown')));
    await tester.pumpAndSettle();
    expect(find.text('Two').hitTestable(), findsOneWidget);
  });
}
