import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/facility_preview.dart';
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:material_ui/material_ui.dart';

String facilityLabel(String value) => switch (value) {
  'AsteroidBase' => tr('Asteroid base'),
  'CraterPort' => tr('Planetary port'),
  'CraterOutpost' => tr('Planetary outpost'),
  'OnFootSettlement' => tr('Settlement'),
  'StationBernalSphere' => 'Ocellus / Bernal',
  _ => value.split(' • ').map((part) => tr(part)).join(' • '),
};

/// The journal encodes a starport's subtype in StationType itself.
final starportTypes = facilityLayouts.keys
    .where((type) => canBePrimary(type) && type != 'Outpost')
    .toList(growable: false);

String? facilityCategory(String? type) {
  final key = facilityType(type);
  return starportTypes.contains(key) ? 'Starport' : key;
}

String? displaySubtype(String? type, String? subtype) =>
    switch (facilityCategory(type)) {
      'Starport' => facilityType(type),
      'CraterPort' => 'Large',
      _ => subtype,
    };

Iterable<String> facilitySubtypes(String? category) => switch (category) {
  'Starport' => starportTypes,
  'CraterPort' => const ['Large'],
  _ => facilityLayouts[category]?.keys ?? const [],
};

bool hasDistinctLayout(String? type) =>
    type != 'Ocellus' && type != 'AsteroidBase';

List<(String, String)> facilityFacts(
  String? type,
  String? subtype,
  String? layout, {
  required String fallback,
  required bool manageColony,
}) {
  final category = facilityCategory(type);
  final variant = displaySubtype(type, subtype);
  return [
    (
      tr('Type'),
      facilityLayouts.containsKey(facilityType(type))
          ? facilityLabel(category!)
          : fallback,
    ),
    if (variant != null &&
        (manageColony || category == 'Starport' || category == 'CraterPort'))
      (tr('Subtype'), facilityLabel(variant)),
    if (manageColony && layout != null && hasDistinctLayout(facilityType(type)))
      (tr('Layout'), facilityLabel(layout)),
  ];
}

String parentBodyLabel(String name, String? system) {
  if (system == null || system.isEmpty) return name;
  final prefix = '$system ';
  return name.toLowerCase().startsWith(prefix.toLowerCase())
      ? name.substring(prefix.length)
      : name;
}

bool canParentFacility(SystemBody body) =>
    body.countsForDiscovery && (body.id ?? -1) >= 0 && body.name.isNotEmpty;

Widget facilitySelector(
  String label,
  String? value,
  Map<String, String> items,
  ValueChanged<String?>? change, {
  bool allowUnknown = true,
}) => Padding(
  padding: const EdgeInsets.only(top: 14),
  child: DropdownButtonFormField<String>(
    key: ValueKey((label, value)),
    initialValue: items.containsKey(value) ? value : '',
    isExpanded: true,
    decoration: InputDecoration(labelText: tr(label)),
    items: [
      if (allowUnknown) DropdownMenuItem(value: '', child: Text(tr('Unknown'))),
      for (final entry in items.entries)
        DropdownMenuItem(
          value: entry.key,
          child: Text(entry.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: change == null ? null : (v) => change(v == '' ? null : v),
  ),
);

/// A station accepts a partial edit. A construction site stores the whole plan.
Future<void> saveFacility(
  BuildContext context, {
  required int marketId,
  required bool site,
  required Map<String, Object?> fields,
}) async {
  try {
    if (site) {
      await ColonisationCommands.instance.run(ColonisationOp.edit, {
        'marketId': marketId,
        ...fields,
      });
      return;
    }
    if (await RemoteData.instance.get(DataKind.editStation, {
          'marketId': marketId,
          'facility': fields,
        }) ==
        true) {
      return;
    }
  } on Object {
    // Both edits use the same error presentation as rename and delete.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Could not update the station catalogue.'))),
    );
  }
}

class FacilityEditButton extends StatelessWidget {
  const FacilityEditButton({
    super.key,
    required this.bodies,
    required this.manageColony,
    this.editClassification = false,
    this.station,
    this.stations = const [],
    this.site,
  }) : assert((station == null) != (site == null));

  final List<SystemBody> bodies;
  final bool manageColony;
  final bool editClassification;
  final SystemStation? station;
  final List<SystemStation> stations;
  final ConstructionDepot? site;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => edit(context),
    icon: const Icon(Icons.tune),
    label: Text(tr('Edit')),
  );

  Future<void> edit(BuildContext context) async {
    final s = station;
    final d = site;
    final projection = ColonyPlanner.of(context)?.projection;
    final demolition = projection?.demolitions.contains(s?.marketId) == true;
    var type = facilityType(s?.resolvedType ?? d?.plan.type);
    var category = facilityCategory(type);
    var subtype = s?.subtype ?? d?.plan.subtype;
    var layout = s?.layout ?? d?.plan.layout;
    var primary = s?.primaryPort ?? d!.primaryPort;
    var parent = s?.parentId ?? d?.parentId;
    bool? receiver;
    final parents = {
      for (final b in bodies)
        if (canParentFacility(b)) b.id!.toString(): b.name,
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          Widget select(
            String label,
            String? value,
            Map<String, String> items,
            ValueChanged<String?>? change,
          ) => facilitySelector(
            label,
            value,
            items,
            change == null ? null : (v) => update(() => change(v)),
          );
          final subtypes = facilitySubtypes(category);
          final starport = category == 'Starport';
          final variants = facilityLayouts[type];
          final layouts = variants?[subtype ?? ''];
          if (layouts?.length == 1) layout = layouts!.single;
          final draft = SystemStation.fromJson({
            'pads_small': s?.small,
            'pads_medium': s?.medium,
            'pads_large': s?.large,
            'market_id': s?.marketId ?? d!.marketId,
            'name': s?.name ?? d?.siteName ?? '',
            'station_type': type,
            'subtype': subtype,
            'layout': layout,
            'parent_body_id': parent,
            'primary_port': primary ? 1 : 0,
            'link_receiver':
                (receiver ??
                    (s?.linkReceiver == true &&
                        s?.parentId == parent &&
                        facilityType(s?.resolvedType) == type))
                ? 1
                : 0,
          }, projected: d != null);
          final tie = manageColony && s != null
              ? draft.linkTie(stations, parent)
              : null;
          return facilityDialog(
            context,
            title: s?.name ?? d?.siteName ?? tr('Construction site'),
            preview: manageColony || editClassification
                ? FacilityPreview(
                    projection: projection,
                    fallback: SystemMap(
                      name: '',
                      bodies: bodies,
                      stations: stations,
                    ),
                    draft: draft,
                  )
                : null,
            fields: [
              select(
                d == null ? 'Type' : 'Station type',
                category,
                {
                  for (final t in facilityLayouts.keys)
                    if (d?.primaryPort != true || canBePrimary(t))
                      facilityCategory(t)!: facilityLabel(facilityCategory(t)!),
                },
                (v) {
                  if (v == category) return;
                  category = v;
                  type = v == 'Starport' ? null : v;
                  subtype = null;
                  layout = null;
                  receiver = null;
                  if (s != null && v != 'Starport' && !canBePrimary(v)) {
                    primary = false;
                  }
                },
              ),
              if (subtypes.isNotEmpty)
                select(
                  'Subtype',
                  displaySubtype(type, subtype),
                  {for (final key in subtypes) key: facilityLabel(key)},
                  subtypes.length == 1
                      ? null
                      : (v) {
                          if (v == displaySubtype(type, subtype)) return;
                          if (starport) {
                            receiver = null;
                            type = v;
                          } else {
                            subtype = v;
                          }
                          layout = null;
                        },
                ),
              if (layouts != null && hasDistinctLayout(type))
                select('Layout', layout, {
                  for (final l in layouts) l: facilityLabel(l),
                }, layouts.length == 1 ? null : (v) => layout = v),
              select(
                'Parent body',
                parent?.toString(),
                {
                  ...parents,
                  if (s?.parentId != null &&
                      !parents.containsKey(s!.parentId.toString()) &&
                      s.parentName != null)
                    s.parentId.toString(): s.parentName!,
                },
                (v) {
                  parent = int.tryParse(v ?? '');
                  receiver = null;
                },
              ),
              if (manageColony && s != null && draft.port)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Primary port')),
                  value: primary,
                  onChanged: demolition
                      ? null
                      : (v) => update(() => primary = v ?? false),
                ),
              if (tie != null && !tie.automatic)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Link receiver')),
                  value: receiver ?? tie.receiver == draft,
                  onChanged: (v) => update(() => receiver = v),
                ),
            ],
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('Cancel')),
              ),
              FilledButton(
                onPressed: starport && type == null
                    ? null
                    : () => Navigator.pop(context, true),
                child: Text(tr('Save')),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await saveFacility(
      context,
      marketId: d?.marketId ?? s!.marketId,
      site: d != null,
      fields: d != null
          ? FacilityData(
              type: type,
              subtype: subtype,
              layout: layout,
              parentId: parent,
            ).toJson()
          : {
              'parentId': parent,
              if (type != facilityType(s!.resolvedType)) 'type': type,
              'subtype': subtype,
              'layout': layout,
              if (manageColony) ...{
                'primary': primary,
                if (!primary) 'linkReceiver': ?receiver,
              },
            },
    );
  }
}
