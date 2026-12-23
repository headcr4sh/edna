import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/edna_icons.dart';
import 'package:edna/theme/icarus_icons.dart' show IcarusIcons;
import 'package:material_ui/material_ui.dart' show IconData, Icons;

/// What the pilot chose to do, see `EdnaAppSettings.pilotActivity`. How
/// well the ship suits it is estimated by `activityFit`.
enum PilotActivity {
  /// Nothing in particular: the default.
  cruising(EdnaIcons.cobra),
  trading(IcarusIcons.cargo),
  exploration(IcarusIcons.scan),
  colonisation(Icons.construction),
  mining(Icons.diamond_outlined),
  hunting(Icons.gps_fixed),
  powerplay(IcarusIcons.power);

  const PilotActivity(this.icon);

  /// As the page of the activity has it, if there is one, see `navItems`.
  final IconData icon;

  String get label => switch (this) {
    cruising => tr('Cruising'),
    trading => tr('Trading'),
    exploration => tr('Exploration'),
    colonisation => tr('Colonisation'),
    mining => tr('Mining'),
    hunting => tr('Hunting'),
    powerplay => tr('Powerplay'),
  };
}
