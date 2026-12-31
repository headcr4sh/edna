import 'dart:async';

import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/edsm/edsm_client.dart' show redactError;
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/foundation.dart' show debugPrint;

typedef _SystemKey = ({String name, int? address, String? fid});

/// Independent of the departure system's live tracker. The arrival map can
/// reuse this request even when the ship arrives before EDSM responds.
final class _Destination {
  _Destination(this.leg, this.fid, this.request);

  final HyperspaceLeg leg;
  final String? fid;
  Future<EdsmBodies> request;
  EdsmBodies? edsm;
  SystemSurvey? survey;
  double? distanceLy;
  DateTime? lastVisit;
  bool frontierVisit = false;
  bool historyUnavailable = false;
  int read = 0;
}

/// Publishes the current journal, local observations and EDSM preview together.
/// Clients receive the result in their game state.
class SystemMapService {
  SystemMapService({EdsmApi? api, this._visited}) : _api = api ?? EdsmApi();

  static final instance = SystemMapService(visited: VisitedSystems.instance);

  final EdsmApi _api;
  final _inFlight = <String, Future<EdsmBodies>>{};
  final VisitedSystems? _visited;
  SessionStorage? _session;
  StreamSubscription<Set<int>>? _changes;
  StreamSubscription<String>? _edsmChanges;
  int _previewRead = 0;
  _SystemKey? _current;
  _Destination? _destination;
  EdsmBodies? _edsm;
  SystemMap? _stored;
  bool _loadingScans = false;
  int _read = 0;

  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    _session!.trackerChanges.addListener(_update);
    _edsmChanges = GalaxyCellChanges.local.edsmChanges.listen((name) {
      final current = _current;
      if (current != null && current.name.toLowerCase() == name) {
        unawaited(_fetch(current, _api.cachedBodies(name)));
      }
      final target = _destination;
      if (target != null && target.leg.destination.toLowerCase() == name) {
        target.request = _api.cachedBodies(name);
        unawaited(_fetchDestination(target));
      }
    });
    _changes = _visited?.scanChanges.listen((addresses) {
      final current = _current;
      if (current != null && addresses.contains(current.address)) {
        unawaited(_load(current));
      }
      final destination = _destination;
      if (destination != null &&
          addresses.contains(destination.leg.destinationAddress)) {
        unawaited(_readDestination(destination));
      }
    });
    _update();
  }

  void stop() {
    _session?.trackerChanges.removeListener(_update);
    unawaited(_changes?.cancel());
    _changes = null;
    unawaited(_edsmChanges?.cancel());
    _edsmChanges = null;
    _session = null;
    _destination = null;
    _reset();
  }

  void _reset() {
    _current = null;
    _loadingScans = false;
    _edsm = null;
    _stored = null;
    _read++;
  }

  void _update() {
    final session = _session;
    if (session == null) return;
    final tracker = session.tracker;
    final name = tracker.systemName;
    final previous = _destination;
    final leg = session.isLoading ? null : session.hyperspaceJump;
    final fid = session.cmdr?.fid;
    if (leg == null) {
      _destination = null;
    } else if (leg != previous?.leg || fid != previous?.fid) {
      final next = _Destination(leg, fid, _bodies(leg.destination));
      _destination = next;
      unawaited(_readDestination(next));
      unawaited(_fetchDestination(next));
    }
    if (name == null || session.isLoading) {
      _reset();
      session.setSystemMap(null);
      return;
    }
    final key = (
      name: name,
      address: tracker.systemAddress,
      fid: session.cmdr?.fid,
    );
    if (_current != key) {
      _reset();
      _current = key;
      _loadingScans = key.address != null && _visited != null;
      unawaited(_load(key));
      final arriving =
          previous != null &&
          previous.leg.destination.toLowerCase() == name.toLowerCase() &&
          (previous.leg.destinationAddress == null ||
              key.address == null ||
              previous.leg.destinationAddress == key.address);
      unawaited(_fetch(key, arriving ? previous.request : _bodies(name)));
    }
    _publish();
  }

  void _publish({bool restored = false}) {
    final session = _session!;
    final edsm = _edsm;
    session.setSystemMap(
      session.tracker.toMap(
        stored: _stored,
        loadingScans: _loadingScans,
        edsmBodyCount: edsm?.bodyCount,
        edsmBodies: edsm?.bodies ?? const [],
        edsm: edsm?.status ?? EdsmStatus.unknown,
      ),
      restored: restored ? session.surveyPart.tracker.survey : null,
    );
  }

  Future<void> _load(_SystemKey key) async {
    final (:name, :address, :fid) = key;
    final db = _visited;
    if (address == null || db == null) return;
    final request = ++_read;
    try {
      final rows = await db.scans(address, fid);
      if (request != _read || key != _current) return;
      if (rows.isEmpty && !_loadingScans && _stored == null) return;
      _stored = rows.isEmpty
          ? null
          : _session!.surveyPart.tracker.restore(name, address, rows);
      _loadingScans = false;
      _publish(restored: !rows.isEmpty);
    } on Object catch (error, stack) {
      if (request == _read && key == _current && _loadingScans) {
        _loadingScans = false;
        _publish();
      }
      debugPrint('E.D.N.A. reading scans of $name: $error\n$stack');
    }
  }

  // Status.json can clear the jump just before FSDJump arrives. Share any
  // outstanding lookup across that gap and across a restarted countdown.
  Future<EdsmBodies> _bodies(String name) {
    final key = name.toLowerCase();
    return _inFlight.putIfAbsent(key, () async {
      try {
        return await _api.bodies(name);
      } on Object catch (error) {
        debugPrint('E.D.N.A. EDSM bodies of $name: ${redactError(error)}');
        return const EdsmBodies(EdsmStatus.unavailable);
      } finally {
        _inFlight.remove(key);
      }
    });
  }

  static EdsmBodies _checked(EdsmBodies answer, int? address) {
    // The EDSM endpoint uses a name. Do not mix up namesakes.
    return answer.address != null &&
            address != null &&
            answer.address != address
        ? const EdsmBodies(EdsmStatus.unavailable)
        : answer;
  }

  Future<void> _fetch(_SystemKey key, Future<EdsmBodies> request) async {
    final read = ++_previewRead;
    final answer = await request;
    if (_current != key || read != _previewRead) return;
    _edsm = _checked(answer, key.address);
    _publish();
  }

  Future<void> _fetchDestination(_Destination target) async {
    final request = target.request;
    final answer = await request;
    if (_destination != target || request != target.request) return;
    target.edsm = _checked(answer, target.leg.destinationAddress);
    _publishDestination(target);
  }

  Future<void> _readDestination(_Destination target) async {
    final db = _visited;
    final address = target.leg.destinationAddress;
    final fid = target.fid;
    if (db == null || address == null) {
      target.historyUnavailable = true;
      _publishDestination(target);
      return;
    }
    final read = ++target.read;
    try {
      final origin = _session?.currentGalaxySystem;
      if (target.leg.carrier != null &&
          target.leg.distanceLy == null &&
          origin != null) {
        final destination = await db.position(address);
        if (target != _destination || read != target.read) return;
        if (destination != null) {
          target.distanceLy = origin.distanceTo(destination);
        }
      }
      if (fid == null || fid.isEmpty) {
        target.historyUnavailable = true;
        _publishDestination(target);
        return;
      }
      final (rows, visit) = await (
        db.scans(address, fid),
        db.visitHistory(address, fid),
      ).wait;
      if (target != _destination || read != target.read) return;
      final tracker = SurveyTracker(predictSpecies: false);
      tracker.restore(target.leg.destination, address, rows);
      target.survey = tracker.survey;
      target.lastVisit = visit.lastVisit;
      target.frontierVisit = visit.frontierVisit;
    } on Object catch (error, stack) {
      if (target != _destination || read != target.read) return;
      debugPrint('E.D.N.A. reading jump destination: $error\n$stack');
      target.historyUnavailable = true;
    }
    _publishDestination(target);
  }

  void _publishDestination(_Destination target) {
    final data = target.edsm;
    final leg = target.leg;
    _session!.setJumpExploration(
      leg,
      JumpExploration.summarize(
        SystemMap(
          name: leg.destination,
          address: leg.destinationAddress,
          bodies: data?.bodies ?? const [],
          bodyCount: data?.bodyCount,
          edsm: data?.status ?? EdsmStatus.unknown,
        ),
        local: target.survey,
        catalogueDistanceLy: target.distanceLy,
        lastVisit: target.lastVisit,
        frontierVisit: target.frontierVisit,
        historyUnavailable: target.historyUnavailable,
      ),
    );
  }
}
