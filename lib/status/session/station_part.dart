import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/station/station_services.dart';
import 'package:edna/status/session/session_part.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// What the docked station sells: from the journal, see
/// [StationServicesTracker], completed by what Frontier lists; from the server
/// on clients.
class StationPart extends SessionPart {
  StationPart(super.host, {required this._journal});

  /// What the journals say of it.
  final StationServicesTracker Function() _journal;
  StationServices? _frontier;

  StationServices get services => _block.value;
  @visibleForTesting
  set services(final StationServices value) => _block.value = value;
  final _block = SharedBlock<StationServices>(
    'station',
    const StationServices(),
    (v) => v.toJson(),
    (json) => StationServices.tryFromJson(json) ?? const StationServices(),
    isEmpty: (v) => v.isEmpty,
  );

  @override
  late final sections = [_block.section];

  @override
  void clear() {
    _frontier = null;
    _block.clear();
  }

  /// Shows what is known now.
  void show() => host.publish(
    this,
    () => _block.update(_journal().state.withFrontier(_frontier)),
  );

  /// Takes what Frontier lists for the outfitting and the shipyard of the
  /// station the player docked at, see `CapiService` and
  /// [StationServices.withFrontier].
  void useFrontierShipyard({
    required final String station,
    final String? system,
    required final List<OutfittingItem> modules,
    required final List<ShipyardItem> ships,
  }) {
    _frontier = StationServices(
      station: station,
      system: system,
      modules: modules,
      ships: ships,
    );
    show();
    host.notifyListeners();
  }

  /// Forgets what Frontier listed once the player leaves.
  bool apply(final Map<String, dynamic> json) {
    final frontier = _frontier;
    if (frontier == null ||
        !StationServicesTracker.leaves(json, frontier.station)) {
      return false;
    }
    _frontier = null;
    show();
    return true;
  }
}
