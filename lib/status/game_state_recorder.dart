import 'dart:async' show Timer, unawaited;
import 'dart:io' show File;

import 'package:edna/data/reported_blocks.dart';
import 'package:edna/data/state_block.dart' show StateBlock;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/visited_systems.dart'
    show JournalImport, VisitedSystems;
import 'package:edna/player_journal/journal_log_file.dart' show endOfLastLine;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/player_journal_event_record_source.dart'
    show LocalPlayerJournalEventRecordSource;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart' show SessionStorage;

/// Saves the state of the game to `galaxy.db` whenever it changes - what the
/// journal says as well as `Status.json` -, on the instance which reads the
/// journal. Nothing else has the journal imported while the app runs: the
/// session reads it, and hands over what it read, see
/// [VisitedSystems.importJournals]. What comes together is written together,
/// along with how far the journal is read; the session shows it after that.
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

  /// The game writes what belongs together in one go: it is saved so soon
  /// after its first event.
  static const Duration commitDelay = Duration(milliseconds: 100);

  final SessionStorage _session;
  final Status? Function() _readStatus;
  final VisitedSystems _store;
  final void Function(Status status) _restoreStatus;

  final _status = StateBlock<Status?>(null, (v) => v?.toJson());
  late final _reported = ReportedBlocks()..watch('status', _status);
  Timer? _timer;
  Timer? _commitTimer;
  bool _running = false;
  bool _restored = false;
  Future<void>? _writing;

  void start() {
    stop();
    _running = true;
    _restored = false;
    _session.keptInDatabase = true;
    _store.onPlayer = _session.showPlayer;
    _session.journalChanges.addListener(_onJournal);
    _session.addListener(_schedule);
    PlayerJournal().addListener(_schedule);
    _schedule();
  }

  void stop() {
    _running = false;
    _store.onPlayer = null;
    _session.keptInDatabase = false;
    _session.journalChanges.removeListener(_onJournal);
    _commitTimer?.cancel();
    _commitTimer = null;
    _session.removeListener(_schedule);
    PlayerJournal().removeListener(_schedule);
    _timer?.cancel();
    _timer = null;
    // The next journal may be the one of another commander.
    _reported.reset();
  }

  void _onJournal() {
    _commitTimer ??= Timer(
      // The session waits for what is saved.
      _session.isLoading ? Duration.zero : commitDelay,
      () => unawaited(commit()),
    );
  }

  /// Saves what the session read since the last time, right now.
  Future<void> commit({
    final void Function(JournalImport progress)? progress,
  }) async {
    _commitTimer?.cancel();
    _commitTimer = null;
    final source = _session.journalSource;
    if (!_running || source is! LocalPlayerJournalEventRecordSource) return;
    final journal = _session.journalState;
    if (journal == null) return;
    if (journal.position == null) {
      await _store.showPlayer();
    } else {
      await _store.importJournals(
        source.directory,
        live: () => _running && _session.journalSource == source
            ? _session.journalState
            : null,
        progress: progress,
      );
    }
    if (_running && _session.journalSource == source) _session.stateLoaded();
  }

  /// Waits a moment until the session has read all the game has written by
  /// now, and saves it.
  Future<void> catchUp() async {
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (_running && DateTime.now().isBefore(deadline)) {
      final file = _session.journalSource?.activeFile;
      if (file == null) break;
      final position = _session.journalState?.position;
      if (position?.path == file &&
          position!.end >= await endOfLastLine(File(file))) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await commit();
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
    final journal = _session.journalState;
    final telemetry = _reported.changes;
    if (journal == null) return;
    final position = journal.position;
    try {
      final changes = [
        if (position == null && !journal.isSaved)
          (at: journal.at!, blocks: journal.changes),
        if (_status.value case final status? when telemetry.isNotEmpty)
          (at: status.timestamp, blocks: telemetry),
      ];
      if (changes.isNotEmpty) await _store.saveGameState(fid, changes);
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
    telemetry.forEach(_reported.saved);
    if (position == null) {
      if (!journal.isSaved) journal.changes.forEach(_session.reported.saved);
    } else if (!journal.isSaved) {
      await commit();
    }
  }
}
