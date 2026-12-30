import 'dart:convert';

import 'package:edna/colonisation/facility_data.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart' show rootBundle;

/// One recipe per distinct cargo manifest. Layouts share their subtype's
/// requirements. Totals alone cannot distinguish e.g. a relay from a satellite.
final class ConstructionMaterials {
  static ConstructionMaterials current = ConstructionMaterials._();

  ConstructionMaterials._();

  final _byFacility = <(String, String?, bool), Map<String, int>>{};
  final _byTotal =
      <(int, bool), List<({Map<String, int> cargo, FacilityData common})>>{};

  static Future<void> load() async {
    final json =
        jsonDecode(
              await rootBundle.loadString('assets/construction-materials.json'),
            )
            as Map<String, dynamic>;
    final catalog = ConstructionMaterials._();
    for (final row
        in (json['templates'] as List).cast<Map<String, dynamic>>()) {
      final primary = row['primary'] == true;
      final cargo = Map<String, int>.unmodifiable(row['commodities'] as Map);
      final facilities = (row['facilities'] as List).cast<String>();
      final types = <String>{};
      for (final key in facilities) {
        final parts = key.split(':');
        final type = parts.first;
        final subtype = parts.length == 1 ? null : parts.last;
        types.add(type);
        catalog._byFacility[(type, subtype, primary)] = cargo;
      }
      if (types.length != 1) continue;
      final type = types.single;
      final subtype = facilities.length == 1
          ? facilities.single.split(':').elementAtOrNull(1)
          : null;
      final layouts = facilityLayouts[type]?[subtype ?? ''];
      final common = FacilityData(
        type: type,
        subtype: subtype,
        layout: layouts?.singleOrNull,
      );
      final total = cargo.values.fold(0, (a, b) => a + b);
      (catalog._byTotal[(total, primary)] ??= []).add((
        cargo: cargo,
        common: common,
      ));
    }
    current = catalog;
  }

  Map<String, int> requirements(
    String? type,
    String? subtype, {
    bool primary = false,
  }) => _byFacility[(facilityType(type), subtype, primary)] ?? const {};

  /// Complete missing fields only when every required quantity matches.
  FacilityData identify(
    FacilityData plan,
    Map<String, int> required, {
    required bool primary,
  }) {
    if (required.isEmpty || plan.subtype != null) return plan;
    final total = required.values.fold(0, (a, b) => a + b);
    final matches = _byTotal[(total, primary)];
    if (matches == null) return plan;
    for (final recipe in matches) {
      if (!mapEquals(recipe.cargo, required)) continue;
      final common = recipe.common;
      if (plan.type != null && facilityType(plan.type) != common.type) {
        return plan;
      }
      return FacilityData(
        type: plan.type ?? common.type,
        subtype: common.subtype,
        layout: plan.layout ?? common.layout,
        parentId: plan.parentId,
      );
    }
    return plan;
  }
}
