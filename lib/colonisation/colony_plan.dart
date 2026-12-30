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
    this.paused = false,
    this.primary = false,
  });

  final int id, parentId;
  final String name, type;
  final String? subtype, layout;
  final bool paused, primary;

  bool get surface => isSurfaceFacility(type);
  FacilityData get plan => FacilityData(
    type: type,
    subtype: subtype,
    layout: layout,
    parentId: parentId,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    ...plan.toJson(),
    if (paused) 'paused': true,
    if (primary) 'primary': true,
  };

  factory PlannedFacility.fromJson(Map<Object?, Object?> data) =>
      PlannedFacility(
        id: data['id'] as int,
        parentId: data['parentId'] as int,
        name: data['name'] as String,
        type: data['type'] as String,
        subtype: data['subtype'] as String?,
        layout: data['layout'] as String?,
        paused: data['paused'] == true || data['paused'] == 1,
        primary: data['primary'] == true || data['primary_port'] == 1,
      );
}

/// Only the list and the preview travel to the client. The server keeps
/// the saved target and compares it with its current catalogue.
final class SavedPlan {
  const SavedPlan({
    required this.id,
    required this.name,
    required this.updated,
  });

  final int id;
  final String name;
  final DateTime updated;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'updated': updated.toIso8601String(),
  };

  factory SavedPlan.fromJson(Map<Object?, Object?> row) => SavedPlan(
    id: row['id'] as int,
    name: row['name'] as String,
    updated: DateTime.parse(row['updated'] as String),
  );
}

final class PlanConflict {
  const PlanConflict({
    required this.name,
    required this.reason,
    this.parentId,
    this.replacement,
  });

  final String name, reason;
  final int? parentId;
  final String? replacement;

  Map<String, Object?> toJson() => {
    'name': name,
    'reason': reason,
    'parentId': ?parentId,
    'replacement': ?replacement,
  };

  factory PlanConflict.fromJson(Map<Object?, Object?> row) => PlanConflict(
    name: row['name'] as String,
    reason: row['reason'] as String,
    parentId: row['parentId'] as int?,
    replacement: row['replacement'] as String?,
  );
}

final class LoadPreview {
  const LoadPreview({
    required this.stations,
    required this.sites,
    required this.builds,
    required this.demolitions,
    required this.conflicts,
    required this.token,
  });

  final int stations, sites, builds, demolitions;
  final List<PlanConflict> conflicts;
  final String token;

  Map<String, Object?> toJson() => {
    'stations': stations,
    'sites': sites,
    'builds': builds,
    'demolitions': demolitions,
    'token': token,
    'conflicts': [for (final c in conflicts) c.toJson()],
  };

  factory LoadPreview.fromJson(Map<Object?, Object?> data) => LoadPreview(
    stations: data['stations'] as int,
    sites: data['sites'] as int,
    builds: data['builds'] as int,
    demolitions: data['demolitions'] as int,
    token: data['token'] as String,
    conflicts: [
      for (final c in data['conflicts'] as List<Object?>)
        PlanConflict.fromJson(c as Map<Object?, Object?>),
    ],
  );
}

/// The active commander's plan for one claimed system. Slot counts are
/// totals. Occupancy is derived from the current station and site lists.
final class ColonyPlan {
  const ColonyPlan({
    this.slots = const {},
    this.facilities = const [],
    this.demolitions = const {},
    this.savedPlans = const [],
    this.activeId,
    this.dirty = false,
    this.revision = '',
    this.preview,
  });

  static const maxSlots = 99;
  final Map<int, BuildSlots> slots;
  final List<PlannedFacility> facilities;

  /// Market IDs of existing stations and construction sites to remove in the plan.
  final Set<int> demolitions;
  final List<SavedPlan> savedPlans;
  final int? activeId;
  final bool dirty;
  final String revision;
  final LoadPreview? preview;

  static Map<String, int> _counts(int body, BuildSlots counts) => {
    'bodyId': body,
    'orbit': counts.orbit,
    'surface': counts.surface,
  };

  Map<String, Object?> toJson() => {
    'slots': [for (final e in slots.entries) _counts(e.key, e.value)],
    'facilities': [for (final p in facilities) p.toJson()],
    'demolitions': demolitions.toList(),
    'savedPlans': [for (final plan in savedPlans) plan.toJson()],
    'activeId': ?activeId,
    'dirty': dirty,
    'revision': revision,
    'preview': ?preview?.toJson(),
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
    savedPlans: [
      for (final row in data['savedPlans'] as List<Object?>? ?? const [])
        SavedPlan.fromJson(row as Map<Object?, Object?>),
    ],
    activeId: data['activeId'] as int?,
    dirty: data['dirty'] == true,
    revision: data['revision'] as String? ?? '',
    preview: data['preview'] is Map
        ? LoadPreview.fromJson(data['preview'] as Map<Object?, Object?>)
        : null,
  );

  static Future<ColonyPlan> blueprint(
    Object address,
    Map<String, Object?> params,
  ) => _request({...params, 'address': address});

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

  static Future<ColonyPlan> pause(Object address, int id, bool paused) =>
      _request({'address': address, 'pause': id, 'paused': paused});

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
