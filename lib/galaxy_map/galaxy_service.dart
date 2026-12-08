import 'dart:async';

import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/status/session_storage.dart';

/// Keeps `SessionStorage.galaxyMap` current on the instance which reads the
/// journal: where the player is and has been - from the journal and from the
/// store of visited systems - and what is around the current system, from EDSM.
///
/// Clients do not run this; they take the map over from their server.
class GalaxyService {
  GalaxyService({EdsmApi? api, VisitedSystems? visited})
    : _api = api ?? EdsmApi(),
      _visited = visited ?? VisitedSystems();

  static final GalaxyService instance = GalaxyService();

  /// How many recent jumps the route shows.
  static const int trailLength = 300;

  final EdsmApi _api;
  final VisitedSystems _visited;
  SessionStorage? _session;
  String? _nearbyOf;
  List<GalaxySystem> _nearby = const [];
  int _recorded = 0;
  bool _busy = false;
  bool _again = false;

  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    _session!.jumpLogChanges.addListener(_update);
    _update();
  }

  void stop() {
    _session?.jumpLogChanges.removeListener(_update);
    _session = null;
    _nearbyOf = null;
    _nearby = const [];
    _recorded = 0;
  }

  /// Updates the map; changes arriving meanwhile cause one more round.
  void _update() {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    unawaited(
      _run().whenComplete(() {
        _busy = false;
        if (_again) {
          _again = false;
          _update();
        }
      }),
    );
  }

  Future<void> _run() async {
    final session = _session;
    if (session == null) return;
    final jumps = session.jumpLog.jumps;
    final current = session.jumpLog.current;
    if (current == null) {
      session.setGalaxyMap(null);
      return;
    }
    // The journal is replayed on every start; jumps are only recorded once
    // per run of the log.
    if (jumps.length > _recorded) {
      final fresh = jumps.sublist(_recorded);
      _recorded = jumps.length;
      await _visited.record(fresh);
    }
    // Not for every system the start replays of the journal passes.
    if (_nearbyOf != current.name && !session.isLoading) {
      _nearbyOf = current.name;
      _nearby = const [];
      // Show what is known right away; EDSM follows.
      session.setGalaxyMap(_map(jumps, current, await _visited.all()));
      final name = current.name;
      final found = await _api.nearby(name);
      if (_session == null || _nearbyOf != name) return;
      _nearby = found;
    }
    session.setGalaxyMap(_map(jumps, current, await _visited.all()));
  }

  GalaxyMap _map(
    final List<Jump> jumps,
    final GalaxySystem current,
    final List<GalaxySystem> visited,
  ) => GalaxyMap(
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
  );
}
