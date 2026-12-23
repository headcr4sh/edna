import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/construction_supplies.dart';
import 'package:edna/colonisation/facility_editor.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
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

class SiteDetails extends StatelessWidget {
  const SiteDetails(
    this.site, {
    super.key,
    required this.bodies,
    required this.manageColony,
  });
  final List<SystemBody> bodies;
  final bool manageColony;
  final ConstructionDepot site;

  Future<void> _remove(BuildContext context) async {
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
    final session = SessionStorage();
    final stock = session.constructionSupplies.allocate(
      session.colonisation.depots,
    )[site.marketId];
    final header = Theme.of(
      context,
    ).textTheme.labelMedium?.copyWith(color: EdnaTheme.orange);
    final missing = site.missing;
    final parent = bodies
        .where(
          (b) => b.id != null && b.id == site.parentId && b.name.isNotEmpty,
        )
        .firstOrNull;
    Widget number(String text, {TextStyle? style}) => Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 4),
      child: Text(text, style: style, textAlign: TextAlign.end),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                site.plan.type == null
                    ? tr(site.siteType)
                    : facilityLabel(site.plan.type!),
              ),
            ),
            if (site.complete)
              Text(tr('Complete'))
            else
              Text('${(site.progress * 100).toStringAsFixed(1)} %'),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: site.progress.clamp(0, 1),
          color: EdnaTheme.orange,
        ),
        for (final (label, value) in [
          if (manageColony) ...[
            if (site.plan.subtype case final v?)
              (tr('Subtype'), facilityLabel(v)),
            if (site.plan.layout case final v?)
              (tr('Layout'), facilityLabel(v)),
          ],
          if (parent != null) (tr('Parent body'), parent.name),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(child: Text(label)),
                Flexible(child: Text(value, textAlign: TextAlign.end)),
              ],
            ),
          ),
        if (site.active && missing.isNotEmpty) ...[
          const SizedBox(height: 14),
          Table(
            columnWidths: const {
              1: IntrinsicColumnWidth(),
              2: IntrinsicColumnWidth(),
            },
            children: [
              TableRow(
                children: [
                  Text(tr('Commodity'), style: header),
                  number(tr('Missing'), style: header),
                  if (stock != null) number(tr('To buy'), style: header),
                ],
              ),
              for (final item in missing)
                TableRow(
                  children: [
                    Text(item.name),
                    number(formatNumber(item.remaining)),
                    if (stock != null)
                      number(
                        formatNumber(
                          constructionAmountToBuy(
                            item,
                            stock[item.symbol] ?? emptyConstructionCargo,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ],
        const Divider(),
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
                onPressed: () => _remove(context),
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
