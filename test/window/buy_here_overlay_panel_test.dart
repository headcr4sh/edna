import 'package:edna/window/buy_here_overlay_panel.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('fits unitless shopping quantities in the overlay', (
    tester,
  ) async {
    const viewport = ValueKey('viewport');
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            key: viewport,
            width: 300,
            height: 160,
            child: BuyHereOverlayPanel(
              width: 300,
              items: [
                (name: 'Steel', need: 3600),
                for (var i = 1; i <= 20; i++) (name: 'Supply $i', need: i),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('BUY HERE'), findsOneWidget);
    expect(find.text('For all enabled construction sites'), findsOneWidget);
    expect(find.text('Steel'), findsOneWidget);
    final title = tester.renderObject<RenderParagraph>(find.text('BUY HERE'));
    final body = tester.renderObject<RenderParagraph>(find.text('Steel'));
    expect(title.text.style?.fontSize, 22.5);
    expect(body.text.style?.fontSize, 17.5);
    expect(find.text('3,600'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(
      tester.getBottomRight(find.text('20')).dy,
      lessThan(tester.getBottomRight(find.byKey(viewport)).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
