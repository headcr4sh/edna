import 'package:edna/carrier/carrier_tracker.dart'
    show CarrierState, CarrierTracker;
import 'package:edna/carrier/fleet_carrier_snapshot.dart'
    show FleetCarrierSnapshot;
import 'package:edna/network/state_sections.dart' show StateSection;
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/status/session/session_part.dart';
import 'package:flutter/foundation.dart';

typedef CarrierViewState = ({
  CarrierState carrier,
  FleetCarrierSnapshot? snapshot,
  bool loading,
});

/// The fleet carrier of the player: what `FleetCarrierService` makes of the
/// journals and Frontier, and from the server on clients.
class CarrierPart extends SessionPart {
  CarrierPart(super.host);

  /// Only filled where the journal is read.
  CarrierTracker get tracker => _tracker;
  CarrierTracker _tracker = CarrierTracker();

  CarrierState get carrier => _carrier.value;
  @visibleForTesting
  set carrier(final CarrierState value) => _carrier.value = value;
  final _carrier = StateBlock<CarrierState>(
    const CarrierState(),
    (v) => v.toJson(),
  );

  FleetCarrierSnapshot? snapshot;
  final _snapshot = StateBlock<Object?>(null, (v) => v);

  /// Carrier details and inventory together, after a session change.
  ValueListenable<CarrierViewState> get view => _view;
  final _view = ValueNotifier<CarrierViewState>((
    carrier: const CarrierState(),
    snapshot: null,
    loading: true,
  ));

  void updateView() => _view.value = (
    carrier: carrier,
    snapshot: snapshot,
    loading: host.isLoading && !carrier.isKnown,
  );

  @override
  late final sections = [
    StateSection(
      name: 'carrier',
      produce: () =>
          snapshot?.toJson() ?? (carrier.isKnown ? _carrier.json : null),
      apply: _apply,
    ),
  ];

  @override
  Object? toCheckpoint() => tracker.toCheckpoint();

  @override
  void resume(final Object? json) =>
      _tracker = CarrierTracker.fromCheckpoint(json);

  @override
  void clear() {
    _tracker = CarrierTracker();
    forget();
  }

  /// Shows no carrier, until it is known whose is next.
  void forget() => _apply(null);

  /// Takes an event of the journal. What it tells is [shown] unless the
  /// journal is kept in `galaxy.db`: then `FleetCarrierService` calls [set].
  bool apply(final Map<String, dynamic> json, {required final bool shown}) {
    if (!tracker.apply(json) || !shown) return false;
    host.publish(this, () => _carrier.update(tracker.state));
    return true;
  }

  void set(final FleetCarrierSnapshot? value) {
    if (_apply(value?.toJson())) host.notifyListeners();
  }

  bool _apply(final Object? json) {
    if (!_snapshot.update(json) && (json != null || !carrier.isKnown)) {
      return false;
    }
    snapshot = FleetCarrierSnapshot.tryFromJson(json);
    _carrier.update(
      snapshot?.carrier ??
          CarrierState.tryFromJson(json) ??
          const CarrierState(),
    );
    return true;
  }

  @override
  void dispose() => _view.dispose();
}
