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

  testWidgets('a page fades into view, and the one below goes at once', (
    tester,
  ) async {
    HudFx.still = false;
    addTearDown(() => HudFx.still = true);
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        theme: EdnaTheme.darkTheme,
        home: const Text('below'),
      ),
    );
    double opacityOf(final String text) => tester
        .widget<Opacity>(
          find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
        )
        .opacity;
    Future<void> fadesIn(final String shown, final String gone) async {
      final seen = <double>[];
      for (var ms = 0; ms < 320; ms += 40) {
        await tester.pump(const Duration(milliseconds: 40));
        expect(find.text(gone), findsNothing);
        seen.add(opacityOf(shown));
      }
      // Ever brighter, never dimmer again.
      expect(seen.first, lessThan(0.5));
      expect(seen, orderedEquals([...seen]..sort()));
      expect(seen.toSet(), hasLength(seen.length));
      await tester.pumpAndSettle();
      expect(opacityOf(shown), 1);
      expect(find.text(gone), findsNothing);
    }

    key.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('above')),
    );
    await tester.pump();
    await fadesIn('above', 'below');
    key.currentState!.pop();
    await tester.pump();
    await fadesIn('below', 'above');
  });
}
