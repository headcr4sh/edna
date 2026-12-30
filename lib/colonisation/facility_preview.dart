import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/construction_points.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/site_details.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:material_ui/material_ui.dart';

Widget facilityDialog(
  BuildContext context, {
  required String title,
  required List<Widget> fields,
  required List<Widget> actions,
  required FacilityPreview? preview,
}) {
  final wide = preview != null && MediaQuery.sizeOf(context).width >= 780;
  final dialog = AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
    title: Text(title),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...fields,
            if (!wide && preview != null) ...[
              const Divider(height: 32),
              preview,
            ],
          ],
        ),
      ),
    ),
    actions: actions,
  );
  if (!wide) return dialog;
  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      SizedBox(
        width: (MediaQuery.sizeOf(context).width - 490).clamp(290, 360),
        child: Padding(
          padding: EdgeInsets.only(
            top: 20,
            bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Material(
            color: EdnaTheme.panelBg,
            shape: const HudBorder(),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: preview,
            ),
          ),
        ),
      ),
      SizedBox(width: 468, child: dialog),
    ],
  );
}

/// Replace the edited facility in build order without changing the saved plan.
class FacilityPreview extends StatelessWidget {
  const FacilityPreview({
    super.key,
    required this.projection,
    required this.fallback,
    required this.draft,
  });
  final ColonyProjection? projection;
  final SystemMap fallback;
  final SystemStation draft;

  @override
  Widget build(BuildContext context) {
    final map = projection?.actual ?? fallback;
    final excluded = projection?.excludes(draft.marketId) == true;
    List<SystemStation> replace(List<SystemStation> group, bool belongs) {
      final retained = projection?.retained(group) ?? group;
      if (!belongs || excluded) return retained;
      final result = [...retained];
      final index = result.indexWhere((s) => s.marketId == draft.marketId);
      if (index < 0) {
        result.add(draft);
      } else {
        result[index] = draft;
      }
      return result;
    }

    final stations = replace(map.stations, !draft.projected);
    final sites = replace(
      projection?.pending ?? const [],
      draft.projected && draft.planId == null,
    );
    final plans = replace(
      projection?.proposals ?? const [],
      draft.planId != null,
    );
    final points = ConstructionPoints(
      stations,
      sites,
      plans,
      const {},
      simulate: true,
    ).facilities[draft.marketId];
    final network = map.withStations([
      for (final s in stations.followedBy(sites).followedBy(plans))
        if (s == draft ||
            !s.projected ||
            projection?.simulateCompletion == true)
          if (s != draft &&
              ((draft.primaryPort && s.primaryPort) ||
                  (draft.linkReceiver &&
                      s.linkReceiver &&
                      s.parentId == draft.parentId &&
                      s.surface == draft.surface)))
            SystemStation.fromJson(
              {
                ...s.toJson(),
                if (draft.primaryPort) 'primary_port': 0,
                if (draft.linkReceiver) 'link_receiver': 0,
              },
              projected: s.projected,
              planId: s.planId,
            )
          else
            s,
    ], simulated: draft.projected || projection?.simulateCompletion == true);
    final weights = excluded ? null : EconomyWeights(network, draft);
    final pad = (draft.large ?? 0) > 0
        ? 'L'
        : (draft.medium ?? 0) > 0
        ? 'M'
        : (draft.small ?? 0) > 0
        ? 'S'
        : null;
    String economy(String key) => tr(
      key == 'hightech' ? 'High Tech' : key[0].toUpperCase() + key.substring(1),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...facilityPointRows(
          points,
          fallbackTier: facilityTier(draft.resolvedType, draft.subtype),
          excluded: excluded,
        ),
        if (pad != null) DetailRow(tr('Landing pads'), pad),
        if (weights?.primaryEconomy case final key?)
          DetailRow(tr('Economy'), economy(key)),
        if (weights != null) ...[
          StationContributions(draft),
          ...stationLinkRows(weights.outgoing),
          ...stationLinkRows(weights.incoming, incoming: true),
          if (weights.incoming.isEmpty && weights.outgoing.isEmpty)
            DetailRow(
              tr('Trade links'),
              tr(draft.parentId == null || points == null ? 'Unknown' : 'None'),
            ),
        ],
        if (draft.planId != null)
          ...materialRows(
            ConstructionResource.planned(
              draft.resolvedType,
              draft.subtype,
              primary: draft.primaryPort,
            ),
          ),
      ],
    );
  }
}
