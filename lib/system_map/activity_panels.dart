import 'package:edna/app_settings.dart';
import 'package:edna/intra/hunting_panels.dart';
import 'package:edna/mining/mining_panels.dart';
import 'package:edna/pilot_activity.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';

/// What an activity shows over the system map, whichever system it shows:
/// all of it is about where the player is and what they did.
final class ActivityPanels {
  const ActivityPanels({
    this.tools = const [],
    this.notice,
    this.left,
    this.upperRight,
    this.right,
  });

  /// Buttons in the toolbar of the map.
  final List<Widget> tools;
  final Widget? notice, left, upperRight, right;

  /// The panels of [activity]. Exploration and colonisation are part of the
  /// map itself, see `SurveyView`; the others have none.
  static ActivityPanels? of(final PilotActivity activity) {
    final session = SessionStorage();
    final here = session.currentGalaxySystem;
    switch (activity) {
      case PilotActivity.mining:
        final settings = EdnaAppSettings();
        final mining = session.mining;
        return ActivityPanels(
          tools: const [ResFilterButton()],
          notice: mining.isEmpty ? const NothingMined() : null,
          left: switch (mining.lastProspect) {
            final prospect? => ProspectorList(
              prospect: prospect,
              highlights: settings.miningHighlights,
              onToggleHighlight: (final material) {
                final set = {...settings.miningHighlights};
                if (!set.remove(material)) set.add(material);
                settings.miningHighlights = set;
              },
            ),
            null => null,
          },
          upperRight: mining.isEmpty ? null : RefinedList(mining: mining),
          right: ResNearbyList(here: here, sightings: session.resSightings),
        );
      case PilotActivity.hunting:
        return ActivityPanels(
          tools: const [HuntingFilterButton()],
          right: HuntingList(from: here),
        );
      case _:
        return null;
    }
  }
}
