import 'package:flutter_test/flutter_test.dart';

import 'package:edna/input/game_action.dart';

void main() {
  group('GameAction', () {
    test('names the elements of the key bindings file', () {
      expect(GameAction.landingGear.bindingName, 'LandingGearToggle');
      expect(GameAction.flightAssist.bindingName, 'ToggleFlightAssist');
      expect(GameAction.cargoScoop.bindingName, 'ToggleCargoScoop');
      expect(GameAction.hardpoints.bindingName, 'DeployHardpointToggle');
      expect(GameAction.shipLights.bindingName, 'ShipSpotLightToggle');
      expect(GameAction.nightVision.bindingName, 'NightVisionToggle');
      expect(GameAction.supercruise.bindingName, 'Supercruise');
    });

    test('binding names are unique', () {
      final names = GameAction.values.map((action) => action.bindingName);
      expect(names.toSet(), hasLength(GameAction.values.length));
    });

    test('is found by binding name', () {
      for (final action in GameAction.values) {
        expect(GameAction.byBindingName(action.bindingName), action);
      }
      expect(GameAction.byBindingName('Hyperspace'), isNull);
      expect(GameAction.byBindingName(''), isNull);
    });

    test('is named after the game action, not the key', () {
      // The names are used on the wire between E.D.N.A. instances, where the
      // key of an action would be wrong: only the server knows its player's
      // key bindings.
      expect(GameAction.supercruise.name, isNot(contains('Key')));
      expect(
        GameAction.values.map((action) => action.label),
        everyElement(isNotEmpty),
      );
    });
  });
}
