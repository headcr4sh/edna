import 'dart:async';
import 'dart:math' as math;

import 'package:async/async.dart' show StreamGroup;
import 'package:edna/app_settings.dart';
import 'package:edna/colonisation/blueprint_menu.dart';
import 'package:edna/colonisation/construction_points.dart';
import 'package:edna/colonisation/build_slots.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/facility_editor.dart';
import 'package:edna/colonisation/plan_editor.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:material_ui/material_ui.dart';

const _empty = (orbit: 0, surface: 0);

/// Keep the journal catalogue, visible markers and simulated economy separate.
final class ColonyProjection {
  ColonyProjection(
    this.actual,
    List<ConstructionDepot> sites,
    ColonyPlan plan, {
    required this.simulateCompletion,
  }) {
    // Catalogue and private plan updates can arrive in either order.
    demolitions = plan.demolitions.isEmpty
        ? const {}
        : plan.demolitions.difference({
            for (final s in actual.stations)
              if (s.primaryPort) s.marketId,
            for (final s in sites)
              if (s.primaryPort) s.marketId,
          });
    final names = <String>{};
    final existing = <int, BuildSlots>{};
    void count(SystemStation station) {
      names.add(station.name.trim().toLowerCase());
      final id = station.parentId;
      if (id == null) return;
      void occupy(Map<int, BuildSlots> slots) {
        final used = slots[id] ?? _empty;
        slots[id] = station.surface
            ? (orbit: used.orbit, surface: used.surface + 1)
            : (orbit: used.orbit + 1, surface: used.surface);
      }

      // Real facilities prove their slots exist, even if the estimate was low.
      if (station.planId == null) occupy(existing);
      // Replacements can be planned before switching on the simulation.
      if (!demolitions.contains(station.marketId)) occupy(occupied);
    }

    actual.stations.forEach(count);
    final markets = actual.stations.map((s) => s.marketId).toSet();

    for (final site in sites) {
      if (site.failed || !markets.add(site.marketId)) continue;
      final name = site.siteName?.trim().toLowerCase();
      if (name != null && names.contains(name)) continue;
      final station = EconomyWeights.projectSite(site);
      count(station);
      pending.add(station);
    }

    for (final p in plan.facilities) {
      // A journal update and its plan invalidation can arrive in either order.
      if (names.contains(p.name.trim().toLowerCase())) continue;
      final station = SystemStation.fromJson(
        {
          'name': p.name,
          'station_type': p.type,
          'parent_body_id': p.parentId,
          'subtype': p.subtype,
          'layout': p.layout,
          'paused': p.paused,
          'primary_port': p.primary ? 1 : 0,
        },
        planId: p.id,
        projected: true,
      );
      count(station);
      proposals.add(station);
    }
    final built = retained(actual.stations);
    final construction = retained(pending);
    points = ConstructionPoints(built, construction, proposals, {
      for (final site in sites)
        if (site.complete) site.marketId,
    }, simulate: simulateCompletion);
    takenNames = names;
    display = proposals.isEmpty
        ? actual
        : actual.withStations([...actual.stations, ...proposals]);
    calculated = simulateCompletion
        ? actual.withStations([
            ...built,
            ...construction,
            ...proposals,
          ], simulated: true)
        : actual;
    for (final body in actual.bodies.where(canParentFacility)) {
      final id = body.id!;
      final used = occupied[id] ?? _empty;
      final known = existing[id] ?? _empty;
      final slots = plan.slots[id];
      final capacity = slots ?? predictBuildSlots(body);
      final orbit = math.max(known.orbit, capacity.orbit);
      final surface = math.max(known.surface, capacity.surface);
      if (slots == null) {
        missing[id] = (
          orbit: math.max(used.orbit, orbit),
          surface: math.max(used.surface, surface),
        );
        continue;
      }
      free[id] = (
        orbit: math.max(0, orbit - used.orbit),
        surface: body.landable == true
            ? math.max(0, surface - used.surface)
            : 0,
      );
    }
  }

  final bool simulateCompletion;
  late final Set<int> demolitions;

  bool excludes(int marketId) =>
      simulateCompletion && demolitions.contains(marketId);

  List<SystemStation> retained(List<SystemStation> facilities) =>
      simulateCompletion && demolitions.isNotEmpty
      ? facilities.where((s) => !excludes(s.marketId)).toList()
      : facilities;

  final pending = <SystemStation>[];
  final proposals = <SystemStation>[];
  final SystemMap actual;
  late final ConstructionPoints points;
  late final SystemMap display, calculated;
  late final Set<String> takenNames;
  final occupied = <int, BuildSlots>{};
  final missing = <int, BuildSlots>{};
  final free = <int, BuildSlots>{};
}

class ColonyPlanner extends StatefulWidget {
  const ColonyPlanner({
    super.key,
    required this.map,
    required this.fid,
    required this.sites,
    required this.builder,
  });

  final SystemMap? map;
  final String? fid;
  final List<ConstructionDepot> sites;
  final Widget Function(ColonyPlannerState?) builder;

  static ColonyPlannerState? of(BuildContext context) {
    final planner = context.findAncestorStateOfType<ColonyPlannerState>();
    return planner != null && planner._enabled ? planner : null;
  }

  @override
  ColonyPlannerState createState() => ColonyPlannerState();
}

class ColonyPlannerState extends State<ColonyPlanner> {
  late ColonyProjection projection;
  bool _simulate = EdnaAppSettings().simulateCompletion;
  ColonyPlan _plan = const ColonyPlan();
  StreamSubscription<Set<int>>? _changes;
  int _revision = 0;
  int _scope = 0;
  bool _failed = false;
  String? get _address => widget.map?.addressKey;
  bool get _enabled => _address != null && widget.fid?.isNotEmpty == true;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(ColonyPlanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fid != oldWidget.fid || _address != oldWidget.map?.addressKey) {
      _attach();
    } else if (_enabled &&
        !identical(widget.map?.bodies, oldWidget.map?.bodies)) {
      final missing = _project().missing;
      if (missing.isNotEmpty) unawaited(_load(missing));
    }
  }

  ColonyProjection _project() => ColonyProjection(
    widget.map!,
    widget.sites,
    _plan,
    simulateCompletion: _simulate,
  );

  void _attach() {
    _scope++;
    _revision++;
    _plan = const ColonyPlan();
    _failed = false;
    unawaited(_changes?.cancel());
    if (!_enabled) return;
    _changes =
        StreamGroup.mergeBroadcast([
          GalaxyCellChanges.local.scans,
          GalaxyCellChanges.remote.scans,
        ]).listen((addresses) {
          if (addresses.contains(widget.map?.address)) unawaited(_load());
        });
    unawaited(_load());
  }

  Future<void> _load([Map<int, BuildSlots>? missing]) => _request(
    ColonyPlan.load(_address!, predictions: missing ?? _project().missing),
  );

  Future<ColonyPlan?> _request(
    Future<ColonyPlan> request, {
    bool edit = false,
  }) async {
    final revision = ++_revision;
    final scope = _scope;
    try {
      final plan = await request;
      if (!mounted || scope != _scope) return null;
      if (revision != _revision) return plan;
      setState(() {
        _plan = plan;
        _failed = false;
      });
      return plan;
    } catch (error) {
      if (!mounted || scope != _scope) return null;
      debugPrint('E.D.N.A. colony plan: $error');
      if (revision == _revision) setState(() => _failed = true);
      if (edit) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Could not update the colony plan.'))),
        );
        unawaited(_load());
      }
      return null;
    }
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return widget.builder(null);
    projection = _project();
    return widget.builder(this);
  }

  Widget plansButton() {
    final scope = _scope;
    return BlueprintMenu(
      key: ValueKey(scope),
      bodies: widget.map!.bodies,
      plan: _plan,
      request: (params) async {
        if (!mounted || scope != _scope) return null;
        return _request(ColonyPlan.blueprint(_address!, params), edit: true);
      },
    );
  }

  Widget button() => IconButton(
    key: const ValueKey('colony-planning'),
    tooltip: _failed ? tr('Retry') : tr('Simulate completion'),
    icon: Icon(_failed ? Icons.refresh : Icons.science),
    color: _simulate ? Colors.white : null,
    isSelected: _simulate,
    onPressed: _failed
        ? () => _load()
        : () {
            setState(() => _simulate = !_simulate);
            EdnaAppSettings().simulateCompletion = _simulate;
          },
  );

  Iterable<(IconData, String, VoidCallback)> actions(SystemBody body) sync* {
    final slots = projection.free[body.id];
    if (slots == null || !canParentFacility(body)) return;
    if (slots.orbit > 0) {
      yield (
        Icons.add_circle_outline,
        tr('Plan orbital facility'),
        () => editPlan(body, false),
      );
    }
    if (slots.surface > 0) {
      yield (
        Icons.add_location_alt_outlined,
        tr('Plan surface facility'),
        () => editPlan(body, true),
      );
    }
    yield (Icons.tune, tr('Edit build slots'), () => editSlots(body));
  }

  Future<void> showSlotMenu(SystemBody body, Offset globalPosition) async {
    final scope = _scope;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final action = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(globalPosition) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final (icon, label, run) in actions(body))
          PopupMenuItem(
            value: run,
            child: Row(
              spacing: 12,
              children: [
                Icon(icon, size: 20),
                Flexible(child: Text(label)),
              ],
            ),
          ),
      ],
    );
    if (mounted && _scope == scope) action?.call();
  }

  Future<void> editSlots(SystemBody body) async {
    final scope = _scope;
    final address = _address;
    final id = body.id!;
    final counts = _plan.slots[id];
    if (address == null || counts == null) return;
    final slots = await editBuildSlots(
      context,
      body: body,
      counts: counts,
      occupied: projection.occupied[id] ?? _empty,
    );
    if (!mounted || slots == null || scope != _scope) return;
    await _request(ColonyPlan.setSlots(address, id, slots), edit: true);
  }

  Future<void> editPlan(
    SystemBody body,
    bool surface, {
    PlannedFacility? existing,
  }) async {
    final scope = _scope;
    final address = _address;
    if (address == null) return;
    final facility = await editPlannedFacility(
      context,
      body: body,
      surface: surface,
      takenNames: projection.takenNames,
      projection: projection,
      existing: existing,
    );
    if (!mounted || facility == null || scope != _scope) return;
    await _request(ColonyPlan.save(address, facility), edit: true);
  }

  void edit(SystemStation station) {
    final plan = _plan.facilities
        .where((p) => p.id == station.planId)
        .firstOrNull;
    final body = widget.map?.bodies
        .where((b) => b.id == station.parentId)
        .firstOrNull;
    if (body != null && plan != null) {
      unawaited(editPlan(body, plan.surface, existing: plan));
    }
  }

  Future<void> setDemolition(int marketId, bool planned) async {
    if (!_enabled) return;
    await _request(
      ColonyPlan.demolish(_address!, marketId, planned),
      edit: true,
    );
  }

  Future<void> togglePause(SystemStation station) async {
    if (!_enabled || station.planId == null) return;
    await _request(
      ColonyPlan.pause(_address!, station.planId!, !station.paused),
      edit: true,
    );
  }

  Future<void> delete(SystemStation station) async {
    final scope = _scope;
    final address = _address;
    if (address == null || station.planId == null) return;
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Remove {site}?', {'site': station.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Remove')),
          ),
        ],
      ),
    );
    if (mounted && remove == true && scope == _scope) {
      await _request(ColonyPlan.delete(address, station.planId!), edit: true);
    }
  }
}
