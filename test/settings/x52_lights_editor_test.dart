import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/x52_display.dart'
    show X52Colour, X52Light, x52MaxBacklightTimeout, x52MaxBrightness;
import 'package:edna/settings/x52_lights_editor.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

void main() {
  Future<void> pump(final WidgetTester tester, {double width = 1100}) async {
    mockPreferences({});
    await EdnaAppSettings().initialize();
    await tester.binding.setSurfaceSize(Size(width, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: X52LightsEditor())),
      ),
    );
  }

  Finder callout(final String id) => find.byKey(ValueKey('x52-callout-$id'));

  /// Whether the callout of [id] is lit, by its border.
  bool lit(final WidgetTester tester, final String id) {
    final box = tester.widget<AnimatedContainer>(callout(id));
    final border = (box.decoration! as BoxDecoration).border! as Border;
    return border.top.width == 2;
  }

  test('every control has a callout on the card, none on another', () {
    final card = Offset.zero & x52Card;
    final rects = x52Callouts.values.toList();
    expect(
      x52Callouts.keys.toSet(),
      x52Controls.map((final c) => c.id).toSet(),
    );
    for (var i = 0; i < rects.length; i++) {
      expect(card.intersect(rects[i]), rects[i]);
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse);
      }
    }
    // Every light can be chosen; besides, only the display and the
    // ministick have callouts: nothing else can be set.
    expect(
      x52Controls.map((final c) => c.light).nonNulls.toSet(),
      X52Light.values.toSet(),
    );
    expect(
      x52Controls.where((final c) => c.light == null).map((final c) => c.id),
      unorderedEquals(['mfd', 'ministick']),
    );
  });

  testWidgets('pointing at a callout lights it; its colours are chosen', (
    tester,
  ) async {
    await pump(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    await mouse.moveTo(tester.getCenter(callout('e')));
    await tester.pumpAndSettle();
    expect(lit(tester, 'e'), isTrue);
    expect(find.byKey(const ValueKey('x52-colour-a-red')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('x52-colour-fire-red')),
      findsNothing,
      reason: 'the fire button is on or off',
    );

    final amber = find.byKey(const ValueKey('x52-colour-a-amber'));
    await mouse.moveTo(tester.getCenter(amber));
    await tester.pumpAndSettle();
    expect(lit(tester, 'e'), isFalse);
    expect(lit(tester, 'a'), isTrue);
    await tester.tap(amber);
    await tester.pumpAndSettle();
    expect(EdnaAppSettings().x52Colours, {X52Light.a: X52Colour.amber});

    await tester.tap(find.byKey(const ValueKey('x52-colour-fire-off')));
    await tester.pumpAndSettle();
    // Back to the colour after power-on: forgotten.
    await tester.tap(find.byKey(const ValueKey('x52-colour-a-green')));
    await tester.pumpAndSettle();
    expect(EdnaAppSettings().x52Colours, {X52Light.fire: X52Colour.off});
  });

  testWidgets('a tap lights a callout, too; narrow, the card scrolls', (
    tester,
  ) async {
    await pump(tester, width: 500);
    await tester.tap(callout('d'));
    await tester.pumpAndSettle();
    expect(lit(tester, 'd'), isTrue);
    expect(find.byType(SingleChildScrollView), findsNWidgets(2));
  });

  testWidgets('the display is as bright as chosen; the ministick a mouse', (
    tester,
  ) async {
    await pump(tester);
    expect(EdnaAppSettings().x52Brightness, x52MaxBrightness);
    final slider = find.byKey(const ValueKey('x52-brightness'));
    await tester.drag(slider, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(EdnaAppSettings().x52Brightness, 0);
    expect(lit(tester, 'mfd'), isTrue);

    expect(EdnaAppSettings().x52Mouse, isFalse);
    await tester.tap(find.byKey(const ValueKey('x52-mouse')));
    await tester.pumpAndSettle();
    expect(EdnaAppSettings().x52Mouse, isTrue);
    expect(lit(tester, 'ministick'), isTrue);
  });

  testWidgets('the backlight timer counts seconds or stays on', (tester) async {
    await pump(tester, width: 320);
    final settings = EdnaAppSettings();
    final timer = find.byKey(const ValueKey('x52-backlight-timeout'));
    expect(tester.widget<Slider>(timer).divisions, x52MaxBacklightTimeout);
    expect(settings.x52BacklightTimeout, 0);
    expect(find.text('Backlight always on'), findsOneWidget);

    await tester.tap(timer);
    await tester.pumpAndSettle();
    expect(lit(tester, 'mfd'), isTrue);
    expect(settings.x52BacklightTimeout, 60);
    expect(find.text('Backlight off after 60 s'), findsOneWidget);

    await tester.drag(timer, const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(settings.x52BacklightTimeout, x52MaxBacklightTimeout);
    await tester.drag(timer, const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(settings.x52BacklightTimeout, 0);
    expect(find.text('Backlight always on'), findsOneWidget);
    expect(settings.x52Brightness, x52MaxBrightness);
  });

  test('keeps only colours a light can have', () async {
    mockPreferences({
      'input.x52Colours':
          '{"a": "on", "fire": "red", "b": "red", "gone": "green", "d": 1}',
    });
    await EdnaAppSettings().initialize();
    expect(EdnaAppSettings().x52Colours, {X52Light.b: X52Colour.red});
    mockPreferences({'input.x52Colours': '{'});
    await EdnaAppSettings().initialize();
    expect(EdnaAppSettings().x52Colours, isEmpty);
  });
}
