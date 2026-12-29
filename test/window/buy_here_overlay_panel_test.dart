import 'package:edna/window/buy_here_overlay_panel.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the panel grows with the widest name and quantity', (
    tester,
  ) async {
    const longName = 'Methanol Monohydrate Crystals';
    Future<void> show(String name) => tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.centerRight,
          child: BuyHereOverlayPanel(
            items: [(name: name, need: 1), (name: 'Steel', need: 12345)],
          ),
        ),
      ),
    );

    await show('Water');
    final shortWidth = tester.getSize(find.byType(BuyHereOverlayPanel)).width;
    await show(longName);
    final panel = find.byType(BuyHereOverlayPanel);
    expect(tester.getSize(panel).width, greaterThan(shortWidth));
    final name = tester.renderObject<RenderParagraph>(find.text(longName));
    expect(
      name.size.width,
      greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity)),
    );
    expect(name.size.height, tester.getSize(find.text('Steel')).height);
    expect(
      tester.getTopRight(find.text('1')).dx,
      tester.getTopRight(find.text('12,345')).dx,
    );
    expect(tester.takeException(), isNull);
  });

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
