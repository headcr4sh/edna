import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/l10n/tr.dart';

/// Why the ship does not react to [action] in the state [status] says, `null`
/// if it does - or if E.D.N.A. does not know any reason.
///
/// In a spaceport the ship is locked to its pad: the frameshift drive, the
/// gear, the scoop, the hardpoints, flight assist and night vision do nothing,
/// only the lights work. On a planet's surface the ship cannot enter
/// supercruise. Controls with such a reason are disabled on the clients rather
/// than sending key presses which the game ignores.
String? shipControlBlockedReason(final GameAction action, final Status status) {
  if (status.docked) {
    return switch (action) {
      GameAction.supercruise ||
      GameAction.landingGear ||
      GameAction.cargoScoop ||
      GameAction.hardpoints ||
      GameAction.flightAssist ||
      GameAction.nightVision => tr('Not available while docked.'),
      _ => null,
    };
  }
  if (status.landed && action == GameAction.supercruise) {
    return tr('Not available while landed.');
  }
  return null;
}
