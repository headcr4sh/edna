import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/orrery_scene.dart' show systemMapBackground;
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a focused map body keeps its background clear', (tester) async {
    const box = ValueKey('map');
    const marker = ValueKey('marker');
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Center(
          child: RepaintBoundary(
            key: box,
            child: Material(
              color: systemMapBackground,
              child: BodyDetails(
                body: const SystemBody(
                  id: 1,
                  name: 'Test B',
                  kind: BodyKind.star,
                  subType: 'Neutron Star',
                ),
                name: 'Test B',
                highlight: (color) => Positioned(
                  top: 0,
                  left: 0,
                  child: ColoredBox(
                    key: marker,
                    color: color,
                    child: const SizedBox.square(dimension: 6),
                  ),
                ),
                child: const SizedBox(width: 230, height: 254),
              ),
            ),
          ),
        ),
      ),
    );
    Future<int?> sample() => tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(box))
          .toImage();
      final data = (await image.toByteData())!;
      image.dispose();
      return data.getUint32((230 * 50 + 50) * 4);
    });
    final before = await sample();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final after = await sample();
    expect(before, isNotNull);
    expect(after, before);
    expect(tester.widget<ColoredBox>(find.byKey(marker)).color, Colors.white);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byKey(marker), findsNothing);
    expect(await sample(), before);
  });
}
