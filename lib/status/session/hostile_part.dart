import 'package:edna/hostile/commander_db.dart' show CommanderDb;
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/hostile/hostile_tracker.dart' show HostileTracker;
import 'package:edna/network/protocol.dart' show HostileRequestMessage;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/status/session/session_part.dart';

/// Other commanders the player met, and which of them are hostile, see
/// [HostileTracker]: from the journal and `galaxy.db`, and from the server on
/// clients.
class HostilePart extends SessionPart {
  HostilePart(super.host);

  final _tracker = HostileTracker();
  Future<void>? _opening;

  /// Opens what `galaxy.db` keeps of them, see `VisitedSystems.commanders`;
  /// `null` remembers nothing between runs.
  Future<CommanderDb?> Function()? openCommanders;

  HostileReport get report => _block.value;
  final _block = SharedBlock<HostileReport>(
    'hostiles',
    const HostileReport(),
    (v) => v.toJson(),
    (json) => HostileReport.tryFromJson(json) ?? const HostileReport(),
    isEmpty: (v) => v.isEmpty,
  );

  @override
  late final sections = [_block.section];

  /// Those met in the session before are not forgotten.
  @override
  void clear() {
    _tracker.resetSession();
    _block.update(_tracker.report);
  }

  @override
  Object? toCheckpoint() => _tracker.toJson();

  @override
  void resume(final Object? json) {
    _tracker.restore(json);
    _block.update(_tracker.report);
  }

  bool apply(final Map<String, dynamic> json) {
    if (!_tracker.apply(json)) return false;
    host.publish(this, () => _block.update(_tracker.report));
    return true;
  }

  void _show() {
    _block.update(_tracker.report);
    host.notifyListeners();
  }

  /// Takes the `Friends` events of journals the import read anew, see
  /// `VisitedSystems.importAtStartup` and [HostileTracker.takeOldFriends]:
  /// once the commander database is open, so that it does not bring back
  /// a friend these events say was lost.
  Future<void> takeOldFriends(final List<Map<String, dynamic>> events) async {
    await open();
    if (_tracker.takeOldFriends(events)) _show();
  }

  /// Reads the commanders once, for the instance reading the journal.
  Future<void> open() => _opening ??= () async {
    final db = await openCommanders?.call();
    if (db != null && await _tracker.attach(db)) _show();
  }();

  /// Clears hostile commanders, as the player (or a client) asks.
  void handle(final HostileRequestMessage request) {
    final now = DateTime.now().toUtc();
    final changed = switch (request.op) {
      HostileOp.clear => _tracker.clear('${request.params['name']}', now),
      HostileOp.clearAll => _tracker.clearAll(now),
    };
    if (changed) _show();
  }
}
