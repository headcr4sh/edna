import 'package:edna/theme/hud_fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the pulse of the app bar stays within the bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            const SizedBox(width: 280, key: ValueKey('sidebar')),
            Expanded(
              child: Scaffold(
                appBar: HudAppBar(child: AppBar(title: const Text('Page'))),
              ),
            ),
          ],
        ),
      ),
    );
    final rule = find.byWidgetPredicate(
      (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_LitRule',
    );
    expect(rule, findsOneWidget);
    final clip = find.ancestor(of: rule, matching: find.byType(ClipRect));
    expect(clip, findsWidgets);
    // The clip starts where the bar starts, right of the sidebar.
    expect(tester.getTopLeft(clip.first).dx, 280);
  });
}
