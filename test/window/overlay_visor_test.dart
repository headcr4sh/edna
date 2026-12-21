import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:edna/window/overlay_visor.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'the visor curves outward and preserves orientation, alpha and corners',
    (tester) async {
      final boundary = GlobalKey();
      var horizontal = 0;
      var vertical = 0;
      late StateSetter setStrength;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 240,
                height: 160,
                child: StatefulBuilder(
                  builder: (_, update) {
                    setStrength = update;
                    return OverlayVisor(
                      horizontalStrength: horizontal,
                      verticalStrength: vertical,
                      child: const Stack(
                        children: [
                          Positioned(
                            left: 14,
                            right: 14,
                            top: 14,
                            height: 32,
                            child: ColoredBox(color: Color(0xffff0000)),
                          ),
                          Positioned(
                            left: 14,
                            right: 14,
                            bottom: 14,
                            height: 32,
                            child: ColoredBox(color: Color(0xff00ff00)),
                          ),
                          Positioned(
                            left: 2,
                            top: 2,
                            width: 8,
                            height: 8,
                            child: ColoredBox(color: Color(0xff00ffff)),
                          ),
                          Positioned(
                            right: 2,
                            bottom: 2,
                            width: 8,
                            height: 8,
                            child: ColoredBox(color: Color(0xff00ffff)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      bool filterEnabled() =>
          tester.widget<ImageFiltered>(find.byType(ImageFiltered)).enabled;
      expect(filterEnabled(), isFalse);
      setStrength(() {
        horizontal = 25;
        vertical = 25;
      });
      await tester.pump();
      final hasFilter = ui.ImageFilter.isShaderFilterSupported;
      if (hasFilter) {
        for (var i = 0; i < 20 && !filterEnabled(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
      }
      expect(filterEnabled(), hasFilter);
      final surface = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundary),
      );
      Future<ByteData> readPixels() async => (await tester.runAsync(() async {
        final image = await surface.toImage();
        try {
          return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
      }))!;
      var pixels = await readPixels();
      int channel(final int x, final int y, final int channel) =>
          pixels.getUint8((y * 240 + x) * 4 + channel);
      expect(channel(40, 30, 0), 255);
      expect(channel(40, 130, 1), 255);
      expect(channel(120, 80, 3), 0);
      expect(channel(14, 25, 3), hasFilter ? 0 : 255);
      expect(channel(20, 25, 3), 255);

      setStrength(() {
        horizontal = 100;
        vertical = 100;
      });
      await tester.pump();
      pixels = await readPixels();
      expect(channel(20, 25, 3), hasFilter ? 0 : 255);
      expect(channel(40, 30, 0), 255);
      expect(channel(40, 130, 1), 255);
      expect(channel(5, 5, 3), 255);
      expect(channel(234, 154, 3), 255);
      // The top edge of the red strip sits closer to the top at the sides.
      expect(channel(24, 20, 3), 255);
      expect(channel(120, 20, 3), hasFilter ? 0 : 255);

      setStrength(() => vertical = 0);
      await tester.pump();
      pixels = await readPixels();
      expect(channel(20, 25, 3), hasFilter ? 0 : 255);
      expect(channel(120, 20, 3), 255);

      setStrength(() {
        horizontal = 0;
        vertical = 100;
      });
      await tester.pump();
      pixels = await readPixels();
      expect(channel(20, 25, 3), 255);
      expect(channel(120, 20, 3), hasFilter ? 0 : 255);

      setStrength(() => vertical = 0);
      await tester.pump();
      expect(filterEnabled(), isFalse);
      pixels = await readPixels();
      expect(channel(14, 25, 3), 255);
    },
  );
}
