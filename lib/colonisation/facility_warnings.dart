import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_station.dart';

/// The variants within a subtype share their colonisation effects. A direct
/// layout (empty key) needs no subtype, even when several layouts exist.
String? _classificationWarning(String? type, String? subtype) {
  final variants = facilityLayouts[facilityType(type)];
  if (variants == null) return tr('Station type unknown.');
  if (!variants.containsKey('') && !variants.containsKey(subtype)) {
    return tr('Subtype unknown. Choose Edit to set it.');
  }
  return null;
}

String _parentWarning() => tr('Parent body unknown. Edit or drag on body.');

List<String> stationWarnings(
  SystemStation station,
  List<SystemStation> stations, {
  required bool manageColony,
}) {
  final warnings = [if (station.parentId == null) _parentWarning()];
  if (!manageColony) return warnings;
  final classification = _classificationWarning(
    station.resolvedType,
    station.subtype,
  );
  if (classification != null) warnings.add(classification);
  if (station.port && !stations.any((s) => s.port && s.primaryPort)) {
    warnings.add(
      tr(
        'No primary port selected. Mark the first port built as Primary port.',
      ),
    );
  }
  final tie = station.linkTie(stations, station.parentId);
  if (tie != null && tie.receiver == null) {
    warnings.add(
      tr(
        'Several ports have equal priority. Choose Edit on the first one built '
        'and select Link receiver.',
      ),
    );
  }
  return warnings;
}

List<String> siteWarnings(
  ConstructionDepot site, {
  required bool manageColony,
}) => [
  if (site.complete)
    site.primaryPort
        ? tr(
            'Construction complete. Leave the construction site and dock at the primary port, or delete this entry.',
          )
        : tr(
            'Construction complete. Leave the construction site and visit the new facility, or delete this entry.',
          ),
  if (manageColony) ...[
    if (site.parentId == null) _parentWarning(),
    ?_classificationWarning(site.plan.type, site.plan.subtype),
  ],
];
