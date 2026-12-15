import 'package:edna/app_settings.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/layer_panel.dart';
import 'package:edna/galaxy_map/view/map_options.dart';
import 'package:edna/galaxy_map/view/options_panel.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:edna/preferences.dart' show forgetPreferences;
import 'package:edna/status/galaxy_map_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

void main() {
  test('each centred slider round-trips both halves of its range', () {
    for (final option in MapOption.values) {
      expect(option.valueAt(0), option.initial);
      for (final step in [-1.0, -.5, 0.0, .5, 1.0]) {
        expect(option.positionOf(option.valueAt(step)), closeTo(step, 1e-10));
      }
      if (option == MapOption.fieldOfView) {
        expect(option.valueAt(1), lessThan(180));
      } else if (option == MapOption.starOpacityFalloff) {
        expect(option.valueAt(-1), -10);
        expect(option.valueAt(1), 10);
      } else {
        expect(option.valueAt(-1), closeTo(option.initial / 10, 1e-10));
        expect(option.valueAt(1), option.initial * 10);
      }
    }
  });

  test('clipping, picking and zoom limits follow the lens', () {
    const size = Size(1280, 720);
    final camera = OrbitCamera();
    addTearDown(camera.dispose);
    final original = camera.view(size);
    expect(original.frustum.contains(0, 0, 0), isTrue);
    for (final position in [-1.0, 1.0]) {
      final options = const GalaxyMapOptions()
          .withValue(MapOption.starNear, 2)
          .withValue(MapOption.starFar, 10)
          .withValue(
            MapOption.fieldOfView,
            MapOption.fieldOfView.valueAt(position),
          );
      camera.applyOptions(options, size);
      final view = camera.view(size);
      expect(view.frustum.near, 2);
      expect(view.frustum.far, 10);
      expect(view.frustum.contains(0, 0, 0), isFalse);
      expect(
        view.focalLength / original.focalLength,
        closeTo(position == 1 ? .1 : 10, 1e-8),
      );
      const cursor = Offset(680, 380);
      final grid = camera.gridPoint(cursor, size)!;
      expect((view.project(grid)! - cursor).distance, lessThan(.001));
    }
    expect(original.frustum.far, 50);
    camera.applyOptions(const GalaxyMapOptions(), size);
    camera.topView(size, animate: false);
    final distance = camera.distance;
    camera.applyOptions(
      camera.options.withValue(
        MapOption.fieldOfView,
        MapOption.fieldOfView.valueAt(1),
      ),
      size,
    );
    expect(camera.distance, closeTo(distance / 10, .001));
  });

  testWidgets(
    'map options preview, persist and reset independently of layers',
    (tester) async {
      mockPreferences({
        'galaxy.layers': ['route'],
      });
      final settings = await EdnaAppSettings().initialize();
      final queries = <Object?>[];
      final catalogue = GalaxyStars(
        data: RemoteData(
          persist: false,
          direct: (_, params) async {
            queries.add(params['cells']);
            return {'rows': []};
          },
        ),
      );
      late GalaxyFrame currentFrame;
      Future<void> show() => tester.pumpWidget(
        MaterialApp(
          home: GalaxyMapView(
            catalogue: catalogue,
            surface: ({required frame, required onError}) {
              currentFrame = frame;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      Future<void> tap(String tooltip) async {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pump();
      }

      await show();
      await tap('Map layers');
      expect(find.byType(GalaxyLayerPanel), findsOneWidget);
      await tap('Map options');
      expect(find.byType(GalaxyLayerPanel), findsNothing);
      expect(find.byType(Slider), findsNWidgets(12));
      expect(
        tester
            .widgetList<Slider>(find.byType(Slider))
            .every((s) => s.value == 0),
        isTrue,
      );
      expect(
        tester.getRect(find.byType(GalaxyOptionsPanel)).right,
        lessThan(tester.getRect(find.byTooltip('Map options')).left),
      );
      final initialQueries = queries.length;
      final scale = find.byKey(const ValueKey(MapOption.starScale));
      final drag = await tester.startGesture(tester.getCenter(scale));
      await drag.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(currentFrame.view.options.starScale, greaterThan(10));
      expect(settings.galaxyMapOptions.isDefault, isTrue);
      await drag.up();
      await tester.pump();
      final chosen = currentFrame.view.options.starScale;
      expect(settings.galaxyMapOptions.starScale, chosen);
      expect(queries, hasLength(initialQueries));

      await tester.pumpWidget(const SizedBox.shrink());
      forgetPreferences();
      await settings.initialize();
      await show();
      expect(currentFrame.view.options.starScale, chosen);
      await tap('Map options');
      final far = find.byKey(const ValueKey(MapOption.starFar));
      await tester.drag(far, const Offset(95, 0));
      await tester.pump();
      expect(currentFrame.view.frustum.far, greaterThan(50));
      expect(queries.length, greaterThan(initialQueries));
      await tap('Reset to defaults');
      expect(currentFrame.view.options.isDefault, isTrue);
      expect(settings.galaxyMapOptions.isDefault, isTrue);
      expect(settings.galaxyLayers, {'route'});
      await tap('Map layers');
      expect(find.byType(GalaxyOptionsPanel), findsNothing);
      await tap('Map layers');
      expect(find.byType(GalaxyLayerPanel), findsNothing);
    },
  );
}
