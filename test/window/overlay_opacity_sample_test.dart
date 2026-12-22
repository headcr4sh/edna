import 'package:edna/window/game_overlay.dart' show OverlayOpacitySample;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a change of the opacity is shown where no panel is', (
    tester,
  ) async {
    Future<void> pump(final int percent, {final Widget? panel}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Align(
              alignment: Alignment.topCenter,
              child: OverlayOpacitySample(percent: percent, panel: panel),
            ),
          ),
        );
    final sample = find.byKey(const ValueKey('opacity-sample'));

    await pump(75);
    expect(sample, findsNothing);
    await pump(70);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('70%'), findsOneWidget);
    // Another change: two seconds from then on.
    await pump(65);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('65%'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(sample, findsNothing);

    // A panel shows it by itself.
    await pump(60, panel: const Text('Docking'));
    await tester.pumpAndSettle();
    expect(find.text('Docking'), findsOneWidget);
    expect(sample, findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });
}
