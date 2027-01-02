import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/widgets.dart';

/// The camera and selection stay with this device's navigation, separate
/// from the game state shared by all clients.
typedef SavedGalaxyView = ({
  GalaxyCameraPose pose,
  GalaxySystem? selected,
  bool following,
});

/// Counts the selections made by [selectOnGalaxyMap], for the page title.
final galaxySelections = ValueNotifier<int>(0);

/// What the galaxy map is centred on, for the page title: the sector or a
/// part of it, see `boxelNameAt`, and whole light years relative to Sol.
/// `null` until the map was shown.
final galaxyMapCenter =
    ValueNotifier<
      ({({String name, String? procedural}) boxel, int x, int y, int z})?
    >(null);

const galaxyViewKey = #galaxyCameraPose;

SavedGalaxyView? savedGalaxyView(BuildContext context) {
  final saved = PageStorage.maybeOf(
    context,
  )?.readState(context, identifier: galaxyViewKey);
  return saved is SavedGalaxyView ? saved : null;
}

/// Selects [star] as the galaxy map does, `null` for the commander's system.
void selectOnGalaxyMap(BuildContext context, GalaxySystem? star) {
  final saved = savedGalaxyView(context);
  if (star == null && saved == null) return;
  final pose = saved?.pose ?? OrbitCamera().pose;
  PageStorage.maybeOf(context)?.writeState(context, (
    pose: star == null
        ? pose
        : (
            focus: systemFocus(star.position),
            azimuth: pose.azimuth,
            elevation: pose.elevation,
            distance: pose.distance,
          ),
    selected: star,
    following: star == null && saved!.following,
  ), identifier: galaxyViewKey);
  galaxySelections.value++;
}

/// A selection at the commander's location still uses the live journal map.
/// Only fall back to names when one source has no system address.
GalaxySystem? selectedOtherSystem(BuildContext context, SystemMap? current) {
  final selected = savedGalaxyView(context)?.selected;
  if (selected == null || current == null) return selected;
  final same = selected.addressKey != null && current.addressKey != null
      ? selected.addressKey == current.addressKey
      : selected.name.toLowerCase() == current.name.toLowerCase();
  return same ? null : selected;
}
