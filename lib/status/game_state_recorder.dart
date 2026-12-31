import 'dart:async' show Timer, unawaited;

import 'package:edna/data/reported_blocks.dart';
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart' show SessionStorage;

/// Saves the state of the game to `galaxy.db` whenever it changes - what the
/// journal says as well as `Status.json` -, on the instance which reads the
/// journal. Changes which come together are written together.
///
/// After a start it gives the session what was saved last, for as long as the
/// journal does not tell of any commander.
class GameStateRecorder {
  GameStateRecorder({
    final SessionStorage? session,
    final Status? Function()? status,
    final VisitedSystems? store,
    final void Function(Status status)? onStatus,
  }) : _session = session ?? SessionStorage(),
       _readStatus = status ?? _localStatus,
       _store = store ?? VisitedSystems.instance,
       _restoreStatus = onStatus ?? PlayerJournal().restoreStatus;

  static final GameStateRecorder instance = GameStateRecorder();

  static Status? _localStatus() {
    final journal = PlayerJournal();
    return journal.hasLocalStatus ? journal.status : null;
  }

  /// `Status.json` changes every second in flight, often more than once.
  static const Duration delay = Duration(seconds: 1);

  final SessionStorage _session;
  final Status? Function() _readStatus;
  final VisitedSystems _store;
  final void Function(Status status) _restoreStatus;

  final _status = StateBlock<Status?>(null, (v) => v?.toJson());
  late final _reported = ReportedBlocks()..watch('status', _status);
  Timer? _timer;
  bool _running = false;
  bool _restored = false;
  Future<void>? _writing;

  void start() {
    stop();
    _running = true;
    _restored = false;
    _session.addListener(_schedule);
    PlayerJournal().addListener(_schedule);
    _schedule();
  }

  void stop() {
    _running = false;
    _session.removeListener(_schedule);
    PlayerJournal().removeListener(_schedule);
    _timer?.cancel();
    _timer = null;
    // The next journal may be the one of another commander.
    _reported.reset();
  }

  void _schedule() {
    if (!_running) return;
    if (_session.isLoading) {
      // Another journal: looked at anew once it is read.
      _restored = false;
    } else if (!_restored) {
      unawaited(_restore());
    }
    _timer ??= Timer(delay, () => unawaited(save()));
  }

  /// Reads what was saved last, once the journal is read.
  Future<void> _restore() async {
    _restored = true;
    if (_session.cmdr != null) return;
    try {
      final saved = await _store.gameState();
      if (!_running || _session.cmdr != null) return;
      _session.restore(saved);
      if (saved['status'] case (
        :final Map<Object?, Object?> json,
        :final at,
        revision: _,
      )) {
        _restoreStatus(
          Status.fromJson({
            ...json.cast<String, dynamic>(),
            'timestamp': at.toIso8601String(),
            'event': 'Status',
          }),
        );
      }
    } on Object catch (error, stack) {
      app.log(
        'The last state of the game cannot be read',
        name: 'GameState',
        level: 900,
        error: error,
        stackTrace: stack,
      );
    }
  }

  /// Saves what changed; again a little later if that fails.
  Future<void> save() async {
    _timer?.cancel();
    _timer = null;
    // One after the other: a later state must not be overtaken by an earlier.
    while (_writing != null) {
      await _writing;
    }
    if (!_running) return;
    await (_writing = _save().whenComplete(() => _writing = null));
  }

  Future<void> _save() async {
    final fid = _session.cmdr?.fid;
    if (_session.isLoading || fid == null || fid.isEmpty) return;
    final status = _readStatus();
    // One which says nothing is no news about the commander.
    if (status != null && status.isKnown) {
      _status.update(status);
    }
    final journal = _session.reported.changes;
    final telemetry = _reported.changes;
    final at = _session.reportedAt;
    if (journal.isEmpty && telemetry.isEmpty) return;
    try {
      await _store.saveGameState(fid, [
        if (at != null) (at: at, blocks: journal),
        if (_status.value case final status?)
          (at: status.timestamp, blocks: telemetry),
      ]);
    } on Object catch (error, stack) {
      app.log(
        'The state of the game cannot be saved',
        name: 'GameState',
        level: 900,
        error: error,
        stackTrace: stack,
      );
      return;
    }
    if (at != null) journal.forEach(_session.reported.saved);
    telemetry.forEach(_reported.saved);
  }
}
