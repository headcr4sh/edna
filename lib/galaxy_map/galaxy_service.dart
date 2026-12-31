import 'dart:async';

import 'dart:io' show Directory, File;

import 'package:edna/carrier/fleet_carrier_service.dart';
import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/player_journal/companion_file.dart';
import 'package:edna/player_journal/json_file.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart';
import 'package:path/path.dart' as path;

/// Keeps `SessionStorage.galaxyMap` current on the instance which reads the
/// journal: where the player is and has been - from the journal of this
/// session and from all of the journal, see [VisitedSystems] - and what is
/// around the current system: from the [StarCatalogue] if the player
/// downloaded it, else from EDSM.
///
/// Clients do not run this; they take the map over from their server.
class GalaxyService {
  GalaxyService({
    EdsmApi? api,
    VisitedSystems? visited,
    StarCatalogue? catalogue,
    Directory? Function()? journalDirectory,
  }) : _api = api ?? EdsmApi(),
       _visited = visited ?? VisitedSystems.instance,
       _catalogue = catalogue ?? StarCatalogue.instance,
       _journalDirectory = journalDirectory ?? PlayerJournal.localJournalPath;

  static final GalaxyService instance = GalaxyService();

  /// How many recent jumps the route shows.
  static const int trailLength = 300;

  final EdsmApi _api;
  final VisitedSystems _visited;
  final StarCatalogue _catalogue;
  final Directory? Function() _journalDirectory;
  SessionStorage? _session;
  Object? _nearbyOf;
  List<GalaxySystem> _nearby = const [];

  JsonFile<List<RouteStop>>? _navRoute;
  final Map<int, GalaxySystem> _routeSystems = {};
  bool _busy = false;
  bool? _pendingMapUpdate;

  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    _session!.colonyStore = _visited.colonisation;
    _session!.jumpLogChanges.addListener(_update);
    _session!.galaxyJournalChanges.addListener(_updateTargets);
    final directory = _journalDirectory();
    if (directory != null && directory.existsSync()) {
      _navRoute = JsonFile(
        file: File(path.join(directory.path, CompanionFile.navRoute.fileName)),
        decoder: (json) => [
          if (json['Route'] case final List<Object?> stops)
            for (final stop in stops) ?RouteStop.fromJournal(stop),
        ],
      )..addListener(_onNavRoute);
    }
    _catalogue.state.addListener(_onCatalogue);
    // A catalogue the player downloaded is kept up to date, see
    // `StarCatalogue.updateIfDue`: looked at now and every hour.
    unawaited(_catalogue.load().then((_) => _catalogue.updateIfDue()));
    _catalogueCheck = Timer.periodic(
      const Duration(hours: 1),
      (_) => unawaited(_catalogue.updateIfDue()),
    );
    _update();
  }

  void stop() {
    _session?.colonyStore = null;
    _session?.jumpLogChanges.removeListener(_update);
    _session?.galaxyJournalChanges.removeListener(_updateTargets);
    _navRoute?.close();
    _navRoute?.dispose();
    _navRoute = null;
    _routeSystems.clear();
    _catalogue.state.removeListener(_onCatalogue);
    _catalogueCheck?.cancel();
    _catalogueCheck = null;
    _journalTimer?.cancel();
    _journalTimer = null;
    _session = null;
    _nearbyOf = null;
    _nearby = const [];
  }

  Timer? _catalogueCheck;
  int? _catalogueSystems;

  void _onNavRoute() {
    final stops = _navRoute?.model ?? const [];
    // Both the route page and the map use this same published route.
    _session?.setNavRouteFile(stops);
    for (final stop in stops) {
      final address = stop.address;
      if (address != null && stop.hasPosition) {
        _routeSystems[address] = GalaxySystem(
          address: address,
          name: stop.system,
          x: stop.x!,
          y: stop.y!,
          z: stop.z!,
          starClass: stop.starClass,
        );
      }
    }
    if (_routeSystems.isNotEmpty) _updateTargets();
  }

  /// A catalogue which came, went or grew tells of other systems around.
  void _onCatalogue() {
    final systems = _catalogue.state.value.systems;
    if (systems == _catalogueSystems) return;
    _catalogueSystems = systems;
    refreshNearby();
  }

  /// The systems around the current one again: the catalogue changed.
  void refreshNearby() {
    _nearbyOf = null;
    _update();
  }

  /// Reads the journals now, as far as they are new to `galaxy.db`.
  void importNow() => _update();

  void _update() => _scheduleUpdate(refreshMap: true);

  Timer? _journalTimer;

  // Several journal records commonly describe the same scan. Drain the
  // file once per burst without delaying live telemetry or waiting for a jump.
  void _updateTargets() {
    _journalTimer ??= Timer(const Duration(milliseconds: 150), () {
      _journalTimer = null;
      _scheduleUpdate(refreshMap: false);
    });
  }

  /// Target, scan and fleet events drain the journal. Arrival changes also
  /// refresh the map. Changes during a run are coalesced into the next one.
  void _scheduleUpdate({required final bool refreshMap}) {
    if (_busy) {
      _pendingMapUpdate = refreshMap || (_pendingMapUpdate ?? false);
      return;
    }
    _busy = true;
    unawaited(
      _run(refreshMap: refreshMap).whenComplete(() {
        _busy = false;
        if (_pendingMapUpdate case final pending?) {
          _pendingMapUpdate = null;
          _scheduleUpdate(refreshMap: pending);
        }
      }),
    );
  }

  Future<void> _run({required final bool refreshMap}) async {
    final session = _session;
    if (session == null) return;
    final before = session.jumpLog.current;
    // What the journal got since it was last read - all of it, the first
    // time - goes into the store of visited systems.
    final directory = _journalDirectory();
    if (directory != null) {
      var shown = 0;
      await _visited.importJournals(
        directory,
        live: () => _session == session ? session.journalState : null,
        progress: (final p) {
          // Told now and then while many files are read, not for each.
          if (p.files < 20 || p.done - shown < 25 || p.done == p.files) return;
          shown = p.done;
          if (!refreshMap || _session != session || before == null) return;
          session.setGalaxyMap(
            _map(
              session.jumpLog.jumps,
              before,
              session.galaxyMap?.visited ?? const [],
              p,
            ),
          );
        },
      );
    }
    if (_session != session) return;
    if (!session.isLoading) {
      unawaited(session.resolveCarrierNames(_visited.carrierNames));
    }
    // DockingGranted itself can provide the first market ID for an FSS signal.
    if (!session.isLoading && session.dockingTracker.granted != null) {
      unawaited(session.resolveDockingStation(_visited.stationType));
    }
    if (_routeSystems.isNotEmpty) {
      final systems = _routeSystems.values.toList();
      _routeSystems.clear();
      await _visited.upsertSystems(systems);
      if (_session != session) return;
    }
    final fid = session.cmdr?.fid;
    if (fid != null && directory != null) {
      final colonies = await _visited.colonisation(fid);
      if (_session != session || session.cmdr?.fid != fid) return;
      if (colonies != null) session.publishColonisation(colonies);
      await FleetCarrierService.instance.publish(session, fid, store: _visited);
      if (_session != session || session.cmdr?.fid != fid) return;
      await FleetCarrierService.publishFleet(session, fid, _visited);
      if (_session != session) return;
    }
    if (!refreshMap) return;
    // The first import takes minutes: the replay of the journal may have
    // ended meanwhile, and the system it was passing then is long left.
    final jumps = session.jumpLog.jumps;
    final current = session.jumpLog.current;
    if (current == null) {
      session.setGalaxyMap(null);
      return;
    }
    final commander = session.commander?.rawJson['FID'] as String?;
    final visited = await _visited.all(commander: commander);
    if (_session != session) return;
    // Not for every system the start replays of the journal passes.
    final currentKey = current.address ?? current.name;
    if (_nearbyOf != currentKey && !session.isLoading) {
      _nearbyOf = currentKey;
      _nearby = const [];
      // Show what is known right away; the systems around follow.
      session.setGalaxyMap(_map(jumps, current, visited));
      final local = await _catalogue.around(current, radius: nearbyRadius);
      final found = local ?? await _api.nearby(current.name);
      if (_session != session) return;
      if (local == null) await _visited.insertExternalSystems(found);
      if (_session != session || _nearbyOf != currentKey) return;
      _nearby = found;
    }
    session.setGalaxyMap(_map(jumps, current, visited));
  }

  /// How far around the player the systems are shown, in ly.
  static const double nearbyRadius = 100;

  GalaxyMap _map(
    final List<Jump> jumps,
    final GalaxySystem current,
    final List<GalaxySystem> visited, [
    final JournalImport? importing,
  ]) {
    return GalaxyMap(
      current: current,
      trail: [
        for (final j
            in jumps.length > trailLength
                ? jumps.sublist(jumps.length - trailLength)
                : jumps)
          j.system,
      ],
      visited: visited,
      nearby: _nearby,
      importing: importing,
    );
  }
}
