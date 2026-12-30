import 'dart:math' as math;

import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/facility_preview.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/colonisation/facility_editor.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

Widget _dialog(
  BuildContext context,
  String title,
  SystemBody body,
  List<Widget> fields,
  VoidCallback? save, {
  FacilityPreview? preview,
}) => facilityDialog(
  context,
  title: title,
  preview: preview,
  fields: [Text(body.name), ...fields],
  actions: [
    TextButton(
      onPressed: () => Navigator.pop(context),
      child: Text(tr('Cancel')),
    ),
    FilledButton(onPressed: save, child: Text(tr('Save'))),
  ],
);

Future<BuildSlots?> editBuildSlots(
  BuildContext context, {
  required SystemBody body,
  required BuildSlots counts,
  required BuildSlots occupied,
}) {
  final landable = body.landable == true;
  var orbit = math.max(counts.orbit, occupied.orbit);
  var surface = landable ? math.max(counts.surface, occupied.surface) : 0;
  const max = ColonyPlan.maxSlots;
  return showDialog<BuildSlots>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        Widget field(String label, int value, int min, ValueChanged<int> set) =>
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextFormField(
                initialValue: '$value',
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: label,
                  helperText: min == 0
                      ? null
                      : tr('{count} occupied', {'count': min}),
                  errorText: value < min || value > max
                      ? tr('Enter a number from {min} to {max}', {
                          'min': min,
                          'max': max,
                        })
                      : null,
                ),
                onChanged: (v) => update(() => set(int.tryParse(v) ?? -1)),
              ),
            );
        final valid =
            orbit >= occupied.orbit &&
            orbit <= max &&
            (!landable || (surface >= occupied.surface && surface <= max));
        return _dialog(
          context,
          tr('Edit build slots'),
          body,
          [
            field(tr('Orbital slots'), orbit, occupied.orbit, (v) => orbit = v),
            if (landable)
              field(
                tr('Surface slots'),
                surface,
                occupied.surface,
                (v) => surface = v,
              ),
          ],
          valid
              ? () => Navigator.pop(context, (orbit: orbit, surface: surface))
              : null,
        );
      },
    ),
  );
}

Future<PlannedFacility?> editPlannedFacility(
  BuildContext context, {
  required SystemBody body,
  required bool surface,
  required Iterable<String> takenNames,
  PlannedFacility? existing,
  ColonyProjection? projection,
}) async {
  if (!canParentFacility(body) || (surface && body.landable != true)) {
    return null;
  }
  final used = {for (final n in takenNames) n.trim().toLowerCase()};
  if (existing != null) used.remove(existing.name.trim().toLowerCase());
  final types = facilityLayouts.keys.where(
    (t) => isSurfaceFacility(t) == surface,
  );
  var type = types.contains(existing?.type) ? existing!.type : types.first;
  var subtype = existing?.subtype;
  var layout = existing?.layout;
  var primary = existing?.primary ?? false;
  final primaryAvailable =
      projection == null ||
      !projection.actual.stations
          .followedBy(projection.pending)
          .followedBy(projection.proposals)
          .any(
            (s) =>
                s.primaryPort && (s.planId == null || s.planId != existing?.id),
          );
  var name = existing?.name ?? '';
  var custom = existing != null;
  var revision = 0;

  void suggest() {
    name = _suggestName(type, subtype, used, name);
    revision++;
    custom = false;
  }

  void classify() {
    if (!canBePrimary(type) || !primaryAvailable) primary = false;
    final options = facilityLayouts[type]!;
    if (!options.containsKey(subtype)) subtype = options.keys.first;
    if (subtype == '') subtype = null;
    final layouts = options[subtype ?? '']!;
    if (!layouts.contains(layout)) layout = layouts.first;
    if (!custom) suggest();
  }

  classify();
  return showDialog<PlannedFacility>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        Widget select(
          String label,
          String? value,
          Iterable<String> choices,
          ValueChanged<String> set,
        ) => facilitySelector(
          label,
          value,
          {for (final c in choices) c: facilityLabel(c)},
          choices.length == 1
              ? null
              : (v) {
                  if (v != null && v != value) update(() => set(v));
                },
          allowUnknown: false,
        );
        final category = facilityCategory(type)!;
        final subtypes = facilitySubtypes(category);
        final options = facilityLayouts[type]!;
        final duplicate = used.contains(name.toLowerCase());
        final valid = name.isNotEmpty && !duplicate;
        void save() {
          if (!valid) return;
          Navigator.pop(
            context,
            PlannedFacility(
              id: existing?.id ?? 0,
              parentId: body.id!,
              type: type,
              subtype: subtype,
              layout: layout,
              name: name,
              paused: existing?.paused ?? false,
              primary: primary,
            ),
          );
        }

        return _dialog(
          context,
          existing != null
              ? tr('Edit planned facility')
              : surface
              ? tr('Plan surface facility')
              : tr('Plan orbital facility'),
          body,
          [
            select(
              'Station type',
              category,
              types.map((t) => facilityCategory(t)!).toSet(),
              (v) {
                type = v == 'Starport' ? starportTypes.first : v;
                subtype = null;
                layout = null;
                classify();
              },
            ),
            select('Subtype', displaySubtype(type, subtype), subtypes, (v) {
              if (category == 'Starport') {
                type = v;
              } else {
                subtype = v;
              }
              layout = null;
              classify();
            }),
            if (hasDistinctLayout(type))
              select(
                'Layout',
                layout,
                options[subtype ?? '']!,
                (v) => layout = v,
              ),
            if (canBePrimary(type) && primaryAvailable)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Primary port')),
                value: primary,
                onChanged: (v) => update(() => primary = v ?? false),
              ),
            const SizedBox(height: 14),
            TextFormField(
              key: ValueKey(revision),
              initialValue: name,
              decoration: InputDecoration(
                labelText: tr('Name'),
                errorText: duplicate
                    ? tr('This name is already in use in this system.')
                    : null,
                errorMaxLines: 2,
                suffixIcon: IconButton(
                  tooltip: tr('Suggest another name'),
                  icon: const Icon(Icons.casino_outlined),
                  onPressed: () => update(suggest),
                ),
              ),
              onChanged: (v) => update(() {
                name = v.trim();
                custom = true;
              }),
              onFieldSubmitted: (_) => save(),
            ),
          ],
          valid ? save : null,
          preview: FacilityPreview(
            projection: projection,
            fallback: SystemMap(name: '', bodies: [body]),
            draft: SystemStation.fromJson(
              {
                'name': name,
                'station_type': type,
                'subtype': subtype,
                'layout': layout,
                'primary_port': primary ? 1 : 0,
                'parent_body_id': body.id,
              },
              planId: existing?.id ?? 0,
              projected: true,
            ),
          ),
        );
      },
    ),
  );
}

// Local suggestions for the planner, independent of Frontier's random names.
String _suggestName(
  String type,
  String? subtype,
  Set<String> used,
  String previous,
) {
  const scientists = [
    'Anning',
    'Bell',
    'Bose',
    'Brahe',
    'Carson',
    'Chandra',
    'Curie',
    'Darwin',
    'Faraday',
    'Herschel',
    'Hopper',
    'Kepler',
    'Lovelace',
    'Meitner',
    'Newton',
    'Noether',
    'Okazaki',
    'Pasteur',
    'Raman',
    'Rubin',
    'Sagan',
    'Turing',
    'Vega',
    'Wu',
    'Yang',
  ];
  final endings = switch (type) {
    'Installation' => switch (subtype) {
      'Communication' ||
      'Satellite' ||
      'Relay' => ['Beacon', 'Relay', 'Signal'],
      'Space Bar' || 'Tourist' => ['Rest', 'Retreat', 'Haven'],
      'Space Farm' => ['Gardens', 'Orchard', 'Farms'],
      'Medical' || 'Research' => ['Institute', 'Laboratory', 'Centre'],
      _ => ['Complex', 'Watch', 'Facility'],
    },
    'OnFootSettlement' => switch (subtype?.split(' • ').first) {
      'Mining' => ['Mine', 'Quarry', 'Extraction Site'],
      'Agriculture' => ['Farm', 'Fields', 'Ranch'],
      'Bio' => ['Laboratory', 'Research Base', 'Institute'],
      'Military' => ['Post', 'Barracks', 'Garrison'],
      'Tourist' => ['Resort', 'Retreat', 'Vista'],
      _ => ['Works', 'Enterprise', 'Foundry'],
    },
    'CraterPort' ||
    'CraterOutpost' => ['Landing', 'Base', 'Port', 'Enterprise'],
    'Hub' => ['Hub', 'Complex', 'Centre'],
    'Outpost' => ['Depot', 'Hub', 'Terminal', 'Prospect'],
    _ => ['Station', 'Orbital', 'Gateway', 'Dock', 'Vision', 'Port'],
  };
  final choices = [
    for (final s in scientists)
      for (final e in endings) '$s $e',
  ]..shuffle();
  bool available(String n) => n != previous && !used.contains(n.toLowerCase());
  for (final name in choices) {
    if (available(name)) return name;
  }
  for (var index = 2; ; index++) {
    final name = '${choices.first} $index';
    if (available(name)) return name;
  }
}
