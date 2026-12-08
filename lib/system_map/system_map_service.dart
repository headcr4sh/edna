import 'dart:async';

import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Keeps `SessionStorage.systemMap` current on the instance which reads the
/// journal: what the journal says about the system the player is in, plus what
/// EDSM knows - asked once per system, see [EdsmApi].
///
/// Clients do not run this; they take the map over from their server.
class SystemMapService {
  SystemMapService({EdsmApi? api}) : _api = api ?? EdsmApi();

  static final SystemMapService _instance = SystemMapService();
  static SystemMapService get instance => _instance;

  final EdsmApi _api;
  SessionStorage? _session;
  String? _requestedSystem;
  EdsmBodies? _edsm;
  String? _edsmSystem;

  /// Starts following [session].
  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    _session!.trackerChanges.addListener(_update);
    _update();
  }

  void stop() {
    _session?.trackerChanges.removeListener(_update);
    _session = null;
    _requestedSystem = null;
    _edsm = null;
    _edsmSystem = null;
  }

  void _update() {
    final session = _session;
    if (session == null) return;
    final tracked = session.tracker.toMap();
    if (tracked == null) {
      session.setSystemMap(null);
      return;
    }
    // EDSM is asked once for every system the player enters - not for
    // those the start replays of the journal passes on the way.
    if (_requestedSystem != tracked.name && !session.isLoading) {
      _requestedSystem = tracked.name;
      _edsm = null;
      _edsmSystem = null;
      unawaited(_fetch(tracked.name));
    }
    final edsm = _edsmSystem == tracked.name ? _edsm : null;
    session.setSystemMap(
      SystemMap(
        name: tracked.name,
        address: tracked.address,
        bodyCount: tracked.bodyCount ?? edsm?.bodyCount,
        allBodiesFound: tracked.allBodiesFound,
        bodies: SystemMap.mergeBodies(edsm?.bodies ?? const [], tracked.bodies),
        edsm: edsm?.status ?? EdsmStatus.unknown,
      ),
    );
  }

  Future<void> _fetch(final String system) async {
    final answer = await _api.bodies(system);
    if (_requestedSystem != system || _session == null) return;
    debugPrint(
      'E.D.N.A. EDSM: $system: ${answer.status.name}, '
      '${answer.bodies.length} bodies',
    );
    _edsm = answer;
    _edsmSystem = system;
    _update();
  }
}
