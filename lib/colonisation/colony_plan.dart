import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart' show DataKind;

/// A proposal has a local identity, never a market ID. Zero means unsaved.
final class PlannedFacility {
  const PlannedFacility({
    required this.id,
    required this.parentId,
    required this.name,
    required this.type,
    this.subtype,
    this.layout,
  });

  final int id, parentId;
  final String name, type;
  final String? subtype, layout;

  bool get surface => isSurfaceFacility(type);
  FacilityData get plan => FacilityData(
    type: type,
    subtype: subtype,
    layout: layout,
    parentId: parentId,
  );

  Map<String, Object?> toJson() => {'id': id, 'name': name, ...plan.toJson()};

  factory PlannedFacility.fromJson(Map<Object?, Object?> data) =>
      PlannedFacility(
        id: data['id'] as int,
        parentId: data['parentId'] as int,
        name: data['name'] as String,
        type: data['type'] as String,
        subtype: data['subtype'] as String?,
        layout: data['layout'] as String?,
      );
}

/// The active commander's plan for one claimed system. Slot counts are
/// totals. Occupancy is derived from the current station and site lists.
final class ColonyPlan {
  const ColonyPlan({
    this.slots = const {},
    this.facilities = const [],
    this.demolitions = const {},
  });

  static const maxSlots = 99;
  final Map<int, BuildSlots> slots;
  final List<PlannedFacility> facilities;

  /// Market IDs of existing stations and construction sites to remove in the plan.
  final Set<int> demolitions;

  static Map<String, int> _counts(int body, BuildSlots counts) => {
    'bodyId': body,
    'orbit': counts.orbit,
    'surface': counts.surface,
  };

  Map<String, Object?> toJson() => {
    'slots': [for (final e in slots.entries) _counts(e.key, e.value)],
    'facilities': [for (final p in facilities) p.toJson()],
    'demolitions': demolitions.toList(),
  };

  factory ColonyPlan.fromJson(Map<Object?, Object?> data) => ColonyPlan(
    slots: {
      for (final row
          in (data['slots'] as List<Object?>).cast<Map<Object?, Object?>>())
        row['bodyId'] as int: (
          orbit: row['orbit'] as int,
          surface: row['surface'] as int,
        ),
    },
    facilities: [
      for (final row
          in (data['facilities'] as List<Object?>)
              .cast<Map<Object?, Object?>>())
        PlannedFacility.fromJson(row),
    ],
    demolitions:
        (data['demolitions'] as List<Object?>?)?.cast<int>().toSet() ??
        const {},
  );

  static Future<ColonyPlan> _request(Map<String, Object?> params) async =>
      ColonyPlan.fromJson(
        await RemoteData.instance.get(DataKind.colonyPlan, params)
            as Map<Object?, Object?>,
      );

  /// Seeds only bodies without stored counts, including catalogue-only bodies.
  static Future<ColonyPlan> load(
    Object address, {
    Map<int, BuildSlots> predictions = const {},
  }) => _request({
    'address': address,
    if (predictions.isNotEmpty)
      'predictions': [
        for (final e in predictions.entries) _counts(e.key, e.value),
      ],
  });

  static Future<ColonyPlan> save(Object address, PlannedFacility facility) =>
      _request({'address': address, 'facility': facility.toJson()});

  static Future<ColonyPlan> delete(Object address, int id) =>
      _request({'address': address, 'delete': id});

  static Future<ColonyPlan> demolish(
    Object address,
    int marketId,
    bool planned,
  ) => _request({
    'address': address,
    'demolition': marketId,
    'planned': planned,
  });

  static Future<ColonyPlan> setSlots(
    Object address,
    int bodyId,
    BuildSlots slots,
  ) => _request({'address': address, 'slots': _counts(bodyId, slots)});
}
