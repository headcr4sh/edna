import 'package:edna/input/game_action.dart';
import 'package:edna/status/camera_suite_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'camera suite page offers its controls, disabled without a game',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CameraSuitePage()));
      for (final action in [
        GameAction.cameraSuite,
        GameAction.freeCamera,
        GameAction.cameraRollRight,
      ]) {
        final button = find.byKey(ValueKey('camera-${action.bindingName}'));
        await tester.scrollUntilVisible(button, 200);
        expect(button, findsOneWidget);
        expect(tester.widget<ButtonStyleButton>(button).onPressed, isNull);
      }
    },
  );

  test('camera actions use the names of the bindings file', () {
    expect(
      GameAction.byBindingName('PhotoCameraToggle'),
      GameAction.cameraSuite,
    );
    expect(
      GameAction.byBindingName('MoveFreeCamBackwards'),
      GameAction.cameraBackward,
    );
  });
}
