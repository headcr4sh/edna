import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart' show FacilityData;
import 'package:edna/galaxy_map/system_address.dart' show parseSystemAddress;
import 'package:edna/network/protocol.dart' show ColonisationRequestMessage;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/status/session/session_part.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// The construction sites and claims of the commander: kept by the [store]
/// where the journal is read, from the server on clients.
class ColonisationPart extends SessionPart {
  ColonisationPart(super.host, {required this._fid});

  /// Whose they are.
  final String? Function() _fid;

  /// Keeps them, see `VisitedSystems.colonisation`. Without it - the journal
  /// does not come from files - the session does it itself.
  Future<ColonisationState?> Function(
    String, {
    bool Function(ColonisationTracker)? edit,
    ColonyClaimChange? claim,
  })?
  store;
  final _tracker = ColonisationTracker();

  ColonisationState get state => _block.value;
  @visibleForTesting
  set state(final ColonisationState value) => _block.value = value;
  final _block = SharedBlock<ColonisationState>(
    'colonisation',
    const ColonisationState(),
    (v) => v.toJson(),
    ColonisationState.tryFromJson,
    isEmpty: (v) => v.isEmpty,
  );

  @override
  late final sections = [_block.section];

  @override
  void clear() {
    _tracker.clear();
    forget();
  }

  /// Shows no sites, until it is known whose are next.
  void forget() => _block.clear();

  void show(final ColonisationState value) {
    if (_block.update(value)) host.notifyListeners();
  }

  /// Takes an event of the journal, where no [store] does.
  bool apply(final Map<String, dynamic> json) {
    if (!_tracker.apply(json)) return false;
    host.publish(this, () => _block.update(_tracker.state));
    return true;
  }

  /// Does what a request about the colonisation state asks, see
  /// `ColonisationCommands`.
  Future<void> handle(final ColonisationRequestMessage request) async {
    final fid = _fid();
    final store = this.store;
    if (request.op == ColonisationOp.setClaim) {
      final address = parseSystemAddress(request.params['address']);
      final claimed = request.params['claimed'];
      if (address == null ||
          address <= 0 ||
          claimed is! bool ||
          fid == null ||
          fid.isEmpty ||
          store == null) {
        return;
      }
      final result = await store(
        fid,
        claim: (address: address, claimed: claimed),
      );
      if (result == null) throw StateError('Colony store unavailable');
      if (_fid() == fid) show(result);
      return;
    }
    final marketId = request.params['marketId'];
    if (marketId is! num) return;
    final id = marketId.toInt();
    bool edit(ColonisationTracker tracker) => switch (request.op) {
      ColonisationOp.setClaim => false,
      ColonisationOp.edit => tracker.edit(
        id,
        FacilityData.fromJson(request.params),
      ),
      ColonisationOp.remove => tracker.remove(id),
      ColonisationOp.move => switch (request.params['beforeMarketId']) {
        final int? before => tracker.move(id, before),
        _ => false,
      },
      ColonisationOp.setEnabled => switch (request.params['enabled']) {
        final bool enabled => tracker.setEnabled(id, enabled),
        _ => false,
      },
    };
    if (store != null && fid != null) {
      final result = await store(fid, edit: edit);
      if (result != null && _fid() == fid) show(result);
    } else if (edit(_tracker)) {
      show(_tracker.state);
    }
  }
}
