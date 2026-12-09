import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('without effects a page replaces the other at once', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        theme: EdnaTheme.darkTheme,
        home: const Text('below'),
      ),
    );
    key.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('above')),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('above'), findsOneWidget);
    expect(find.text('below'), findsNothing);
    key.currentState!.pop();
    await tester.pump();
    await tester.pump();
    expect(find.text('above'), findsNothing);
    expect(find.text('below'), findsOneWidget);
  });

  testWidgets('with less motion asked for, the pages are not drawn over '
      'each other', (tester) async {
    HudFx.still = false;
    addTearDown(() => HudFx.still = true);
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          navigatorKey: key,
          theme: EdnaTheme.darkTheme,
          home: const Text('below'),
        ),
      ),
    );
    key.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('above')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('above'), findsOneWidget);
    expect(find.text('below'), findsNothing);
    await tester.pumpAndSettle();
  });
}
