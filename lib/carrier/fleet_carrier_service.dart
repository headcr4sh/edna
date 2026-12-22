import 'dart:async' show Timer;

import 'package:edna/frontier/capi.dart';
import 'package:edna/frontier/capi_model.dart' show CapiCarrier;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart' show SessionStorage;

enum FleetCarrierRefresh { updated, unavailable, wait, journalChanged }

/// Publishes committed carrier state and replaces the Frontier baseline
/// through the same writer queue as the journal importer.
final class FleetCarrierService {
  FleetCarrierService({VisitedSystems? store})
    : _store = store ?? VisitedSystems.instance;

  static final instance = FleetCarrierService();
  final VisitedSystems _store;
  int _publication = 0;
  Timer? _decommission;

  Future<void> publish(
    SessionStorage session,
    String fid, {
    VisitedSystems? store,
  }) async {
    final request = ++_publication;
    final snapshot = await (store ?? _store).fleetCarrier(fid);
    if (request == _publication && session.cmdr?.fid == fid) {
      session.setFleetCarrier(snapshot);
      _decommission?.cancel();
      final expires = snapshot?.carrier.decommission;
      if (expires != null) {
        _decommission = Timer(expires.difference(DateTime.now()), () async {
          if (session.cmdr?.fid != fid) return;
          final writer = store ?? _store;
          final directory = PlayerJournal.localJournalPath();
          if (directory != null) {
            await writer.importJournals(
              directory,
              activeFile: session.activeJournalFile,
            );
          }
          if (session.cmdr?.fid != fid) return;
          await publish(session, fid, store: writer);
          await publishFleet(session, fid, writer);
        });
      }
    }
  }

  /// Hands the ships of the journals to [session], which combines them with
  /// those of Frontier, and tells it where on the map they are.
  static Future<void> publishFleet(
    final SessionStorage session,
    final String fid,
    final VisitedSystems store,
  ) async {
    final manifest = await store.fleetManifest(fid);
    if (session.cmdr?.fid != fid) return;
    session.setFleetManifest(manifest);
    final locations = await store.fleetLocations(
      fid,
      ships: session.fleet.ships,
    );
    if (session.cmdr?.fid == fid) session.setFleetLocations(locations);
  }

  Future<FleetCarrierRefresh> refresh(
    SessionStorage session,
    String fid,
    CompanionApi api, {
    required bool Function() stillActive,
  }) async {
    const endpoint = CapiEndpoint.fleetCarrier;
    final last = api.askedAt(endpoint);
    if (last != null && DateTime.now().difference(last) < api.minGap) {
      return FleetCarrierRefresh.wait;
    }
    final directory = PlayerJournal.localJournalPath();
    if (directory != null) {
      await _store.importJournals(
        directory,
        activeFile: session.activeJournalFile,
      );
    }
    final revision = await _store.fleetCarrierRevision(fid);
    if (revision == null || !stillActive()) {
      return FleetCarrierRefresh.unavailable;
    }

    final startedAt = DateTime.now();
    final answer = await api.get(endpoint, networkOnly: true);
    final raw = answer.json;
    if (answer.outcome != CapiOutcome.ok ||
        raw is! Map<String, Object?> ||
        !stillActive()) {
      return FleetCarrierRefresh.unavailable;
    }
    final carrier = CapiCarrier.fromCapi(raw, at: answer.at);
    if (carrier == null || carrier.cargoAt == null) {
      return FleetCarrierRefresh.unavailable;
    }
    if (directory != null) {
      await _store.importJournals(
        directory,
        activeFile: session.activeJournalFile,
      );
    }
    if (!stillActive()) return FleetCarrierRefresh.unavailable;
    final saved = await _store.storeFrontierCarrier(
      fid,
      revision,
      carrier,
      raw,
      startedAt,
    );
    if (!saved) return FleetCarrierRefresh.journalChanged;
    await publish(session, fid);
    return FleetCarrierRefresh.updated;
  }
}
