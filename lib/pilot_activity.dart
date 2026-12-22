import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/icarus_icons.dart' show IcarusIcons;
import 'package:material_ui/material_ui.dart' show IconData, Icons;

/// What the pilot chose to do, see `EdnaAppSettings.pilotActivity`. Nothing
/// depends on it yet.
enum PilotActivity {
  exploration(IcarusIcons.scan),
  mining(Icons.diamond_outlined),
  hunting(Icons.gps_fixed);

  const PilotActivity(this.icon);

  /// As the page of the activity has it, see `navItems`.
  final IconData icon;

  String get label => switch (this) {
    exploration => tr('Exploration'),
    mining => tr('Mining'),
    hunting => tr('Hunting'),
  };
}
