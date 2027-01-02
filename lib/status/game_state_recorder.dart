import 'dart:async' show Timer, unawaited;
import 'dart:io' show File;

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

/// Saves what the journal and `Status.json` say to `galaxy.db` whenever it
/// changes, on the instance which reads the journal. Nothing else has the
/// journal imported while the app runs: the session reads it, and hands over
/// what it read, see [VisitedSystems.importJournals]. What comes together is
/// written together, along with how far the journal is read; the session shows
/// it after that.
///
/// While nobody is playing, restore the last status of the displayed commander.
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

  /// The revision of [_status] which is saved, and whose it is.
  (String?, int) _saved = (null, 0);

  /// Whose the status read last is, and when the game wrote it.
  (String, DateTime)? _sample;
  Timer? _timer;
  Timer? _commitTimer;
  bool _running = false;
  (String, DateTime?)? _restoring;
  Future<void>? _writing;

  void start() {
    stop();
    _running = true;
    _restoring = null;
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
  }

  void _onJournal() {
    _commitTimer ??= Timer(
      // The session waits for what is saved.
      _session.isLoading ? Duration.zero : commitDelay,
      () => unawaited(commit()),
    );
  }

  /// Saves what the session read since the last time, right now. [all] is for
  /// the exit: the position goes on even if nothing else is to be saved, and
  /// the next start has nothing to read again.
  Future<void> commit({
    final void Function(JournalImport progress)? progress,
    final bool all = false,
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
        all: all,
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

  (String, DateTime?)? get _offlineOwner {
    final fid = _session.cmdr?.fid;
    if (_session.isLoading || _session.hasActiveCommander || fid == null) {
      return null;
    }
    final journal = _session.journalState;
    if (journal?.fid != null && journal!.fid != fid) return null;
    return (fid, journal?.since);
  }

  void _schedule() {
    if (!_running) return;
    final owner = _offlineOwner;
    if (owner != _restoring) {
      _restoring = owner;
      if (owner != null) unawaited(_restore(owner));
    }
    _timer ??= Timer(delay, () => unawaited(save()));
  }

  /// A login, reset or switch of journals can happen during the database read.
  Future<void> _restore((String, DateTime?) owner) async {
    try {
      final status = await _store.lastStatus(owner.$1);
      if (!_running ||
          _restoring != owner ||
          _offlineOwner != owner ||
          status == null) {
        return;
      }
      _restoreStatus(status);
    } on Object catch (error, stack) {
      app.log(
        'The last status of the game cannot be read',
        name: 'GameState',
        level: 900,
        error: error,
        stackTrace: stack,
      );
    }
  }

  /// Saves the status if it changed; with the next one if that fails.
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
    final journal = _session.journalState;
    final fid = journal?.fid;
    if (_session.isLoading || fid == null) return;
    final status = _readStatus();
    // One which says nothing is no news about the commander.
    if (status == null || !status.isKnown) return;
    // Written for the commander before: this one has none yet.
    if (_sample case (final owner, final at)?
        when owner != fid && at == status.timestamp) {
      return;
    }
    if (journal?.since case final since?
        when status.timestamp.isBefore(since)) {
      return;
    }
    _sample = (fid, status.timestamp);
    _status.update(status);
    final saving = (fid, _status.revision);
    if (saving == _saved) return;
    try {
      await _store.saveStatus(fid, status);
      _saved = saving;
    } on Object catch (error, stack) {
      app.log(
        'The status of the game cannot be saved',
        name: 'GameState',
        level: 900,
        error: error,
        stackTrace: stack,
      );
    }
  }
}
