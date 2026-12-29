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
    final classify = manageColony || editClassification;
    var type = facilityType(s?.resolvedType ?? d?.plan.type);
    var subtype = s?.subtype ?? d?.plan.subtype;
    var layout = s?.layout ?? d?.plan.layout;
    var primary = s?.primaryPort ?? false;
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
          final variants = classify ? facilityLayouts[type] : null;
          final subtypes = variants != null && !variants.containsKey('')
              ? variants.keys
              : null;
          if (subtypes?.length == 1) subtype = subtypes!.single;
          final layouts = variants?[subtype ?? ''];
          if (layouts?.length == 1) layout = layouts!.single;
          final tie = manageColony
              ? s?.linkTie(stations, parent, primary: primary)
              : null;
          return AlertDialog(
            title: Text(s?.name ?? d?.siteName ?? tr('Construction site')),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (manageColony && d != null)
                      select(
                        'Station type',
                        type,
                        {
                          for (final t in facilityLayouts.keys)
                            if (!d.primaryPort || canBePrimary(t))
                              t: facilityLabel(t),
                        },
                        (v) {
                          type = v;
                          subtype = null;
                          layout = null;
                        },
                      ),
                    if (subtypes != null)
                      select(
                        'Subtype',
                        subtype,
                        {for (final key in subtypes) key: facilityLabel(key)},
                        subtypes.length == 1
                            ? null
                            : (v) {
                                subtype = v;
                                layout = null;
                              },
                      ),
                    if (layouts != null)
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
                    if (manageColony && s != null && s.port)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('Primary port')),
                        value: primary,
                        onChanged: (v) => update(() => primary = v ?? false),
                      ),
                    if (tie != null && !tie.automatic)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('Link receiver')),
                        value: receiver ?? tie.receiver == s,
                        onChanged: (v) => update(() => receiver = v),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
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
              if (classify) ...{'subtype': subtype, 'layout': layout},
              if (manageColony) ...{
                'primary': primary,
                if (!primary) 'linkReceiver': ?receiver,
              },
            },
    );
  }
}
