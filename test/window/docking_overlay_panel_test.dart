import 'package:edna/station/landing_pad.dart';
import 'package:edna/window/docking_overlay_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders the assigned pad from the bundled carrier deck', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(
            child: DockingOverlayPanel(
              layout: DockingGuideLayout.fleetCarrier,
              pad: 13,
            ),
          ),
        ),
      ),
    );
    final number = find.text('13');
    // Let the asset read finish outside the widget test's simulated clock.
    for (
      var attempt = 0;
      attempt < 20 && number.evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    expect(number, findsOneWidget);
  });
}
