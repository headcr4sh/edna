import 'dart:convert';
import 'dart:math' as math;

import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/system_map/system_station.dart';

/// One place in the desired colony. A market is a tie-breaker, not an
/// identity: the depot and the station built there have different IDs.
final class BlueprintFacility {
  const BlueprintFacility(
    this.name,
    this.plan, {
    this.marketId,
    this.primary = false,
    this.paused = false,
    this.receiver = false,
    this.site = false,
    this.completed = false,
    this.surface = false,
  });

  final String name;
  final FacilityData plan;
  final int? marketId;
  final bool primary, paused, receiver, site, completed, surface;

  bool get known =>
      plan.parentId != null &&
      (facilityLayouts[facilityType(plan.type)]?.containsKey(
            plan.subtype ?? '',
          ) ??
          false);

  bool matches(BlueprintFacility other) {
    if (!known || !other.known) {
      // An incomplete observation is only evidence for the same market.
      return marketId != null && marketId == other.marketId;
    }
    return plan.parentId == other.plan.parentId &&
        facilityType(plan.type) == facilityType(other.plan.type) &&
        plan.subtype == other.plan.subtype;
  }

  Map<String, Object?> toJson() => {
    'name': name,
    ...plan.toJson(),
    'marketId': ?marketId,
    if (primary) 'primary': true,
    if (paused) 'paused': true,
    if (receiver) 'receiver': true,
    if (site) 'site': true,
    if (completed) 'completed': true,
    if (surface) 'surface': true,
  };

  factory BlueprintFacility.fromJson(Map<String, dynamic> row) =>
      BlueprintFacility(
        row['name'] as String,
        FacilityData.fromJson(row),
        marketId: row['marketId'] as int?,
        primary: row['primary'] == true,
        paused: row['paused'] == true,
        receiver: row['receiver'] == true,
        site: row['site'] == true,
        completed: row['completed'] == true,
        surface: row['surface'] == true,
      );
}

/// Saved plans contain the desired end state, independent of which parts
/// happened to be real, under construction or only proposed at save time.
abstract final class ColonyBlueprint {
  static List<BlueprintFacility> inventory(
    List<SystemStation> stations,
    Iterable<ConstructionDepot> sites,
  ) {
    final markets = stations.map((s) => s.marketId).toSet();
    final names = stations.map((s) => s.name.trim().toLowerCase()).toSet();
    final real = [
      for (final s in stations)
        BlueprintFacility(
          s.name,
          FacilityData(
            type: facilityType(s.resolvedType),
            subtype: s.subtype,
            layout: s.layout,
            parentId: s.parentId,
          ),
          marketId: s.marketId,
          primary: s.primaryPort,
          receiver: s.linkReceiver,
          surface: s.surface,
        ),
    ];
    for (final s in sites) {
      if (s.failed || !markets.add(s.marketId)) continue;
      final name = s.siteName;
      if (name != null && !names.add(name.toLowerCase())) continue;
      real.add(
        BlueprintFacility(
          name ?? '',
          s.plan,
          marketId: s.marketId,
          primary: s.primaryPort,
          site: true,
          completed: s.complete,
          surface: s.surface,
        ),
      );
    }
    return real..sort((a, b) => a.marketId!.compareTo(b.marketId!));
  }

  static String save(List<BlueprintFacility> real, ColonyPlan work) =>
      jsonEncode({
        'version': 1,
        'facilities': [
          for (final f in real)
            if (f.primary || !work.demolitions.contains(f.marketId)) f.toJson(),
          for (final f in work.facilities)
            BlueprintFacility(
              f.name,
              f.plan,
              surface: f.surface,
              paused: f.paused,
              primary: f.primary,
            ).toJson(),
        ],
      });

  static List<BlueprintFacility> read(String data) {
    final json = jsonDecode(data) as Map<String, dynamic>;
    if (json['version'] != 1) throw StateError('Unknown colony plan version');
    return [
      for (final row in json['facilities'] as List)
        BlueprintFacility.fromJson(row as Map<String, dynamic>),
    ];
  }
}

/// One-to-one reconciliation. No observed station, site or capacity is edited.
final class PlanReconciliation {
  final builds = <PlannedFacility>[];
  final demolitions = <int>{};
  final conflicts = <PlanConflict>[];
  int _stations = 0, _sites = 0;

  LoadPreview preview(String token) => LoadPreview(
    stations: _stations,
    sites: _sites,
    builds: builds.length,
    demolitions: demolitions.length,
    conflicts: conflicts,
    token: token,
  );

  void _report(BlueprintFacility f, String reason, [String? replacement]) {
    conflicts.add(
      PlanConflict(
        name: f.name,
        parentId: f.plan.parentId,
        reason: reason,
        replacement: replacement,
      ),
    );
  }

  PlanReconciliation(
    List<BlueprintFacility> target,
    List<BlueprintFacility> real,
    Map<int, BuildSlots> slots,
  ) {
    final wanted = target.toList();
    final available = real.toList()
      ..sort((a, b) {
        if (a.primary != b.primary) return a.primary ? -1 : 1;
        if (a.site != b.site) return a.site ? 1 : -1;
        return a.marketId!.compareTo(b.marketId!);
      });
    // Reserve exact markets across the whole list before allocating
    // interchangeable siblings. A primary must always survive a tie.
    void assign(bool Function(BlueprintFacility, BlueprintFacility) accept) {
      for (final f in available.toList()) {
        final index = wanted.indexWhere((w) => w.matches(f) && accept(f, w));
        if (index < 0) continue;
        final w = wanted.removeAt(index);
        available.remove(f);
        if (f.site) {
          _sites++;
        } else {
          _stations++;
        }
        if (w.primary != f.primary) _report(f, 'primary');
        if (w.receiver != f.receiver) _report(f, 'receiver');
      }
    }

    final markets = real.map((f) => f.marketId!).toSet();
    assign((f, w) => f.primary && (w.primary || w.marketId == f.marketId));
    assign((f, w) => f.primary && !markets.contains(w.marketId));
    assign((f, w) => f.primary);
    assign((f, w) => f.marketId == w.marketId);
    assign((f, w) => true);

    for (final f in available) {
      if (f.primary) {
        _report(f, 'primary');
      } else if (f.completed) {
        _report(f, 'completed');
      } else if (!f.known) {
        _report(f, 'unknown');
      } else {
        demolitions.add(f.marketId!);
      }
    }

    // Existing facilities prove their slots, even if the prediction was low.
    final existing = <(int, bool), int>{};
    final occupied = <(int, bool), int>{};
    final names = <String>{};
    for (final f in real) {
      names.add(f.name.trim().toLowerCase());
      final body = f.plan.parentId;
      if (body == null) continue;
      final key = (body, f.surface);
      existing[key] = (existing[key] ?? 0) + 1;
      if (!demolitions.contains(f.marketId)) {
        occupied[key] = (occupied[key] ?? 0) + 1;
      }
    }
    for (final w in wanted) {
      if (!w.known || w.name.isEmpty) {
        _report(w, 'unknown');
        continue;
      }
      final body = w.plan.parentId!;
      final type = facilityType(w.plan.type)!;
      final key = (body, isSurfaceFacility(type));
      final counts = slots[body];
      final total = key.$2 ? counts?.surface : counts?.orbit;
      final used = occupied[key] ?? 0;
      if (used >= math.max(existing[key] ?? 0, total ?? 0)) {
        _report(w, total == null ? 'location' : 'slots');
        continue;
      }
      occupied[key] = used + 1;
      final primary =
          w.primary && !real.any((f) => f.primary) && canBePrimary(type);
      if (w.primary && !primary) _report(w, 'primary');
      if (w.receiver) _report(w, 'receiver');
      var name = w.name;
      for (var n = 2; !names.add(name.toLowerCase()); n++) {
        name = '${w.name} ($n)';
      }
      if (name != w.name) _report(w, 'renamed', name);
      builds.add(
        PlannedFacility(
          id: 0,
          name: name,
          parentId: body,
          type: type,
          subtype: w.plan.subtype,
          layout: w.plan.layout,
          paused: w.paused,
          primary: primary,
        ),
      );
    }
  }
}
