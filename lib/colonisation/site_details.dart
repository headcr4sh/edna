import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/construction_points.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/facility_editor.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:material_ui/material_ui.dart';

Future<bool?> confirmSiteRemoval(BuildContext context, ConstructionDepot d) {
  final name = d.siteName ?? tr('Construction site');
  return showDialog<bool>(
    context: context,
    builder: (final context) => AlertDialog(
      title: Text(tr('Remove {site}?', {'site': name})),
      content: d.complete
          ? null
          : Text(
              d.active
                  ? tr(
                      'The site is still being built. It comes back the next '
                      'time you open its depot.',
                    )
                  : tr('It comes back the next time you open its depot.'),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          key: const ValueKey('colonisation-remove-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Remove')),
        ),
      ],
    ),
  );
}

List<(String, String)> facilityLocationFacts(
  String? parent,
  num? latitude,
  num? longitude,
  num? distanceLs,
) => [
  if (parent != null) (tr('Parent body'), parent),
  if (latitude != null)
    (tr('Latitude'), '${formatDecimal(latitude.toDouble(), digits: 6)}°'),
  if (longitude != null)
    (tr('Longitude'), '${formatDecimal(longitude.toDouble(), digits: 6)}°'),
  if (distanceLs != null)
    (
      tr('Distance from arrival'),
      tr('{ls} ls', {'ls': formatNumber(distanceLs.round())}),
    ),
];

List<Widget> materialRows(List<ConstructionResource> missing) => [
  if (missing.isNotEmpty) ...[
    DetailHeading(tr('Commodity'), trailing: tr('Missing')),
    for (final item in missing)
      DetailRow(tr(item.name), formatNumber(item.remaining), wideLabel: true),
  ],
];

class SiteDetails extends StatelessWidget {
  const SiteDetails(
    this.site, {
    super.key,
    required this.bodies,
    required this.manageColony,
    this.additionalDetails = const [],
  });
  final List<SystemBody> bodies;
  final bool manageColony;
  final List<Widget> additionalDetails;
  final ConstructionDepot site;

  static Future<void> remove(
    BuildContext context,
    ConstructionDepot site,
  ) async {
    if (await confirmSiteRemoval(context, site) != true || !context.mounted) {
      return;
    }
    try {
      await ColonisationCommands.instance.run(ColonisationOp.remove, {
        'marketId': site.marketId,
      });
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final missing = site.missing;
    final projection = ColonyPlanner.of(context)?.projection;
    final position = site.hasCoordinates ? site.position : null;
    final parent = bodies
        .where(
          (b) => b.id != null && b.id == site.parentId && b.name.isNotEmpty,
        )
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailFacts(
          facts: [
            ...facilityFacts(
              site.plan.type,
              site.plan.subtype,
              site.plan.layout,
              fallback: tr(site.siteType),
              manageColony: manageColony,
            ),
          ],
        ),
        if (manageColony)
          ...facilityPointRows(
            projection?.points.facilities[site.marketId],
            fallbackTier: facilityTier(site.plan.type, site.plan.subtype),
            excluded: projection?.excludes(site.marketId) == true,
          ),
        DetailFacts(
          facts: [
            if (manageColony && site.primaryPort)
              (tr('Primary port'), tr('Yes')),
            ...facilityLocationFacts(
              parent == null ? null : parentBodyLabel(parent.name, site.system),
              position?.latitude,
              position?.longitude,
              site.distanceLs,
            ),
            (
              tr('Status'),
              site.complete
                  ? tr('Complete')
                  : '${formatDecimal(site.progress * 100, digits: 1)}%',
            ),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: site.progress.clamp(0, 1),
          color: EdnaTheme.orange,
        ),
        if (site.active) ...materialRows(missing),
        ...additionalDetails,
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 8,
            children: [
              FacilityEditButton(
                bodies: bodies,
                site: site,
                manageColony: manageColony,
              ),
              TextButton.icon(
                onPressed: () => remove(context, site),
                icon: const Icon(Icons.delete_outline),
                label: Text(tr('Delete')),
                style: TextButton.styleFrom(foregroundColor: EdnaTheme.danger),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
