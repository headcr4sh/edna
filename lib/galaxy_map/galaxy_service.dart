import 'dart:async';

import 'dart:io' show Directory;

import 'package:edna/edsm/edsm_api.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart';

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
       _visited = visited ?? VisitedSystems(),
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
  String? _nearbyOf;
  List<GalaxySystem> _nearby = const [];
  bool _busy = false;
  bool _again = false;

  void start([final SessionStorage? session]) {
    stop();
    _session = session ?? SessionStorage();
    _session!.jumpLogChanges.addListener(_update);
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
    _session?.jumpLogChanges.removeListener(_update);
    _catalogue.state.removeListener(_onCatalogue);
    _catalogueCheck?.cancel();
    _catalogueCheck = null;
    _session = null;
    _nearbyOf = null;
    _nearby = const [];
  }

  Timer? _catalogueCheck;
  int? _catalogueSystems;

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
    final before = session.jumpLog.current;
    if (before == null) {
      session.setGalaxyMap(null);
      return;
    }
    // What the journal got since it was last read - all of it, the first
    // time - goes into the store of visited systems.
    final directory = _journalDirectory();
    if (directory != null) {
      var shown = 0;
      await _visited.importJournals(
        directory,
        progress: (final p) {
          // Told now and then while many files are read, not for each.
          if (p.files < 20 || p.done - shown < 25 || p.done == p.files) return;
          shown = p.done;
          if (_session != session) return;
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
    // The first import takes minutes: the replay of the journal may have
    // ended meanwhile, and the system it was passing then is long left.
    final jumps = session.jumpLog.jumps;
    final current = session.jumpLog.current;
    if (current == null) return;
    final commander = session.commander?.rawJson['FID'] as String?;
    Future<List<GalaxySystem>> visited() => _visited.all(commander: commander);
    // Not for every system the start replays of the journal passes.
    if (_nearbyOf != current.name && !session.isLoading) {
      _nearbyOf = current.name;
      _nearby = const [];
      // Show what is known right away; the systems around follow.
      session.setGalaxyMap(_map(jumps, current, await visited()));
      final name = current.name;
      final found =
          await _catalogue.around(current, radius: nearbyRadius) ??
          await _api.nearby(name);
      if (_session == null || _nearbyOf != name) return;
      _nearby = found;
    }
    session.setGalaxyMap(_map(jumps, current, await visited()));
  }

  /// How far around the player the systems are shown, in ly.
  static const double nearbyRadius = 100;

  GalaxyMap _map(
    final List<Jump> jumps,
    final GalaxySystem current,
    final List<GalaxySystem> visited, [
    final JournalImport? importing,
  ]) => GalaxyMap(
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
