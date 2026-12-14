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

const galaxyViewKey = #galaxyCameraPose;

SavedGalaxyView? savedGalaxyView(BuildContext context) {
  final saved = PageStorage.maybeOf(
    context,
  )?.readState(context, identifier: galaxyViewKey);
  return saved is SavedGalaxyView ? saved : null;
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
